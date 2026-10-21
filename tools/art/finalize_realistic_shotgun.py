#!/usr/bin/env python3
"""Blender 4.5 LTS finishing pass for the generated shotgun modules.

Run with:
  blender -b --factory-startup --python tools/art/finalize_realistic_shotgun.py -- REPO DELIVERY

The direct Python builder remains the deterministic source of proportions and
semantic nodes. This pass adds game-ready bevel geometry, smooth/weighted
surface normals, exports embedded runtime glTF, and saves an editable source
.blend outside the repository delivery path.
"""

from __future__ import annotations

import json
import math
import sys
import base64
from pathlib import Path

import bpy
import bmesh


MODULES = ("core", "foreend", "furniture", "sights", "shell")


def args() -> tuple[Path, Path]:
    tail = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    if len(tail) != 2:
        raise SystemExit("expected REPO and DELIVERY arguments")
    return Path(tail[0]).resolve(), Path(tail[1]).resolve()


def reset_scene() -> None:
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for datablocks in (bpy.data.meshes, bpy.data.curves, bpy.data.materials, bpy.data.images):
        for item in list(datablocks):
            if item.users == 0:
                datablocks.remove(item)


def bevel_width(name: str) -> float:
    low = name.lower()
    if any(key in low for key in ("barrel", "tube", "pin", "shell", "bead", "safety")):
        return 0.00045
    if any(key in low for key in ("railtooth", "trigger", "sight")):
        return 0.00055
    if any(key in low for key in ("stock", "gripneck", "foreend")):
        return 0.0026
    if "buttpad" in low:
        return 0.0018
    return 0.00135


def finish_mesh(obj: bpy.types.Object) -> None:
    if obj.type != "MESH" or len(obj.data.polygons) == 0:
        return
    # The direct builder duplicates face vertices to guarantee hard normals and
    # simple UVs. Weld coincident positions before beveling so the modifier sees
    # real manifold edges; glTF export will split them again where UVs/normals
    # require it.
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1.0e-7)
    bm.normal_update()
    bm.to_mesh(obj.data)
    bm.free()
    # Mark all surfaces smooth; bevel-generated corner normals are then
    # stabilized by the weighted-normal modifier.
    for poly in obj.data.polygons:
        poly.use_smooth = True
    bevel = obj.modifiers.new("GameBevel", "BEVEL")
    bevel.width = bevel_width(obj.name)
    bevel.segments = 2
    bevel.limit_method = "ANGLE"
    bevel.angle_limit = math.radians(32.0)
    bevel.miter_outer = "MITER_ARC"
    bevel.use_clamp_overlap = True
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=bevel.name)
    obj.select_set(False)
    # Blender 4.5 stores custom normals during glTF export. Smooth-by-angle
    # prevents broad receiver faces from looking inflated.
    obj.data.set_sharp_from_angle(angle=math.radians(48.0))
    obj["cqb_finish"] = "bevel2_weighted_surface"


def export_module(source: Path, destination: Path) -> dict:
    reset_scene()
    bpy.ops.import_scene.gltf(filepath=str(source))
    mesh_count = 0
    triangle_count = 0
    for obj in list(bpy.context.scene.objects):
        if obj.type == "MESH":
            finish_mesh(obj)
            mesh_count += 1
            triangle_count += sum(len(poly.vertices) - 2 for poly in obj.data.polygons)
    bpy.ops.export_scene.gltf(
        filepath=str(destination),
        export_format="GLTF_SEPARATE",
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_attributes=True,
        export_cameras=False,
        export_lights=False,
    )
    doc = json.loads(destination.read_text(encoding="utf-8"))
    for buffer in doc.get("buffers", []):
        uri = buffer.get("uri", "")
        if uri.startswith("data:"):
            continue
        binary_path = destination.parent / uri
        data = binary_path.read_bytes()
        buffer["uri"] = "data:application/octet-stream;base64," + base64.b64encode(data).decode("ascii")
        binary_path.unlink()
    for image in doc.get("images", []):
        uri = image.get("uri", "")
        if not uri or uri.startswith("data:"):
            continue
        image_path = destination.parent / uri
        data = image_path.read_bytes()
        suffix = image_path.suffix.lower()
        mime = "image/jpeg" if suffix in (".jpg", ".jpeg") else "image/png"
        image["mimeType"] = mime
        image["uri"] = f"data:{mime};base64," + base64.b64encode(data).decode("ascii")
        image_path.unlink()
    destination.write_text(
        json.dumps(doc, ensure_ascii=False, separators=(",", ":")), encoding="utf-8"
    )
    return {"file": destination.name, "meshes": mesh_count, "triangles": triangle_count}


def build_editable_source(repo: Path, delivery: Path) -> None:
    reset_scene()
    runtime = repo / "assets/models/weapons/realism_v1/shotgun"
    for module in MODULES:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=str(runtime / f"{module}.gltf"))
        collection = bpy.data.collections.new(f"MODULE_{module}")
        bpy.context.scene.collection.children.link(collection)
        imported = [obj for obj in bpy.data.objects if obj not in before]
        for obj in imported:
            for parent_collection in list(obj.users_collection):
                parent_collection.objects.unlink(obj)
            collection.objects.link(obj)
            if obj.type == "MESH":
                finish_mesh(obj)
        collection["asset_role"] = "runtime_module"
        collection["source_generator"] = "build_realistic_shotgun.py"
    bpy.context.scene["weapon_interface"] = "realism-shotgun-v1"
    bpy.context.scene["rights"] = "original geometry; reference images not embedded"
    bpy.context.scene.unit_settings.system = "METRIC"
    bpy.context.scene.unit_settings.scale_length = 1.0
    bpy.ops.wm.save_as_mainfile(filepath=str(delivery / "realistic-shotgun-v1.blend"))


def update_contract(runtime: Path, reports: list[dict]) -> None:
    path = runtime / "interface.json"
    contract = json.loads(path.read_text(encoding="utf-8"))
    contract["mesh_count"] = sum(row["meshes"] for row in reports)
    contract["triangles"] = sum(row["triangles"] for row in reports)
    contract["blender_finish"] = {
        "version": bpy.app.version_string,
        "bevel_segments": 2,
        "normal_policy": "smooth surfaces with 48 degree sharp-edge split",
        "source_blend_versioned_in_git": False,
    }
    path.write_text(json.dumps(contract, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def main() -> None:
    repo, delivery = args()
    runtime = repo / "assets/models/weapons/realism_v1/shotgun"
    delivery.mkdir(parents=True, exist_ok=True)
    source_copy = delivery / "blockout"
    source_copy.mkdir(exist_ok=True)
    for module in MODULES:
        (source_copy / f"{module}.gltf").write_bytes((runtime / f"{module}.gltf").read_bytes())
    reports = []
    for module in MODULES:
        reports.append(export_module(source_copy / f"{module}.gltf", runtime / f"{module}.gltf"))
    update_contract(runtime, reports)
    build_editable_source(repo, delivery)
    report = {
        "blender": bpy.app.version_string,
        "modules": reports,
        "editable_source": str(delivery / "realistic-shotgun-v1.blend"),
    }
    (delivery / "blender-finish-report.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    print(json.dumps(report, ensure_ascii=False))


if __name__ == "__main__":
    main()