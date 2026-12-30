#!/usr/bin/env python3
"""Static glTF/interface validation for the realistic shotgun asset."""

from __future__ import annotations

import base64
import json
import math
import struct
import sys
from pathlib import Path


REQUIRED = {
    "WPN_Body",
    "WPN_Grip_R",
    "WPN_Support_L",
    "WPN_Muzzle",
    "WPN_EjectionPort",
    "WPN_OpticSocket",
    "WPN_StockContact",
    "WPN_SightRear",
    "WPN_SightFront",
    "WPN_ShellLoadPort",
    "WPN_ShellInsert",
    "WPN_ShellGrip_L",
    "WPN_Bolt",
    "WPN_Pump",
}
REQUIRED_ANCHORS = REQUIRED - {"WPN_Body"}


def fail(errors: list[str], message: str) -> None:
    errors.append(message)


def component_format(component: int) -> tuple[str, int]:
    return {5126: ("f", 4), 5125: ("I", 4), 5123: ("H", 2)}[component]


def read_accessor(doc: dict, blob: bytes, index: int) -> list[tuple[float, ...]]:
    acc = doc["accessors"][index]
    view = doc["bufferViews"][acc["bufferView"]]
    fmt, width = component_format(acc["componentType"])
    size = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[acc["type"]]
    stride = view.get("byteStride", width * size)
    start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    return [
        struct.unpack_from("<" + fmt * size, blob, start + i * stride)
        for i in range(acc["count"])
    ]


def validate_gltf(path: Path, errors: list[str]) -> tuple[int, int, set[str], list[list[float]]]:
    try:
        doc = json.loads(path.read_text(encoding="utf-8"))
    except Exception as exc:
        fail(errors, f"{path.name}: invalid JSON: {exc}")
        return 0, 0, set(), []
    if doc.get("asset", {}).get("version") != "2.0":
        fail(errors, f"{path.name}: not glTF 2.0")
    buffers = doc.get("buffers", [])
    if len(buffers) != 1 or not buffers[0].get("uri", "").startswith("data:application/octet-stream;base64,"):
        fail(errors, f"{path.name}: buffer is not embedded")
        return 0, 0, set(), []
    blob = base64.b64decode(buffers[0]["uri"].split(",", 1)[1], validate=True)
    if len(blob) != buffers[0]["byteLength"]:
        fail(errors, f"{path.name}: decoded buffer length mismatch")
    images = doc.get("images", [])
    if not images:
        fail(errors, f"{path.name}: no embedded PBR images")
    for image in images:
        uri = image.get("uri", "")
        if not uri.startswith("data:image/") or ";base64," not in uri:
            fail(errors, f"{path.name}: image is not embedded")
            continue
        try:
            payload = base64.b64decode(uri.split(",", 1)[1], validate=True)
        except Exception:
            fail(errors, f"{path.name}: invalid embedded image")
            continue
        if len(payload) < 128:
            fail(errors, f"{path.name}: embedded image unexpectedly small")
    names = {n.get("name", "") for n in doc.get("nodes", [])}
    triangles = 0
    bounds: list[list[float]] = []
    for mesh in doc.get("meshes", []):
        for primitive in mesh.get("primitives", []):
            attrs = primitive.get("attributes", {})
            for key in ("POSITION", "NORMAL", "TEXCOORD_0"):
                if key not in attrs:
                    fail(errors, f"{path.name}/{mesh.get('name')}: missing {key}")
            if "indices" not in primitive:
                fail(errors, f"{path.name}/{mesh.get('name')}: missing indices")
                continue
            positions = read_accessor(doc, blob, attrs["POSITION"])
            normals = read_accessor(doc, blob, attrs["NORMAL"])
            uvs = read_accessor(doc, blob, attrs["TEXCOORD_0"])
            indices = [int(v[0]) for v in read_accessor(doc, blob, primitive["indices"])]
            if not (len(positions) == len(normals) == len(uvs)):
                fail(errors, f"{path.name}/{mesh.get('name')}: vertex attribute count mismatch")
                continue
            if len(indices) == 0 or len(indices) % 3:
                fail(errors, f"{path.name}/{mesh.get('name')}: bad triangle index count")
                continue
            for normal in normals:
                length = math.sqrt(sum(v * v for v in normal))
                if not math.isfinite(length) or abs(length - 1.0) > 0.025:
                    fail(errors, f"{path.name}/{mesh.get('name')}: non-unit normal")
                    break
            for i in range(0, len(indices), 3):
                a, b, c = indices[i:i + 3]
                if min(a, b, c) < 0 or max(a, b, c) >= len(positions):
                    fail(errors, f"{path.name}/{mesh.get('name')}: out-of-range index")
                    break
                pa, pb, pc = positions[a], positions[b], positions[c]
                ab = [pb[k] - pa[k] for k in range(3)]
                ac = [pc[k] - pa[k] for k in range(3)]
                cross = (
                    ab[1] * ac[2] - ab[2] * ac[1],
                    ab[2] * ac[0] - ab[0] * ac[2],
                    ab[0] * ac[1] - ab[1] * ac[0],
                )
                if sum(v * v for v in cross) < 1e-18:
                    fail(errors, f"{path.name}/{mesh.get('name')}: zero-area triangle")
                    break
            triangles += len(indices) // 3
            bounds.extend(positions)
    return len(doc.get("meshes", [])), triangles, names, bounds


def main() -> int:
    repo = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parents[2]
    folder = repo / "assets/models/weapons/realism_v1/shotgun"
    errors: list[str] = []
    contract = json.loads((folder / "interface.json").read_text(encoding="utf-8"))
    if contract.get("interface_version") != "realism-shotgun-v1":
        fail(errors, "interface namespace mismatch")
    if contract.get("unit") != "metre" or contract.get("root_transform") != "identity / scale 1":
        fail(errors, "unit/root contract mismatch")
    anchors = contract.get("anchors", {})
    missing = REQUIRED_ANCHORS - set(anchors)
    if missing:
        fail(errors, "missing anchors: " + ", ".join(sorted(missing)))
    if "WPN_Magazine" in anchors or contract.get("capabilities", {}).get("detachable_magazine") is True:
        fail(errors, "tube-fed shotgun must not advertise a detachable box magazine")
    if not str(contract.get("capabilities", {}).get("detachable_magazine", "")).startswith("not_applicable"):
        fail(errors, "detachable-magazine reason not recorded")
    modules = contract.get("modules", [])
    expected_files = {m["file"] for m in modules}
    if expected_files != {"core.gltf", "foreend.gltf", "furniture.gltf", "sights.gltf", "shell.gltf"}:
        fail(errors, "module manifest mismatch")
    total_meshes = total_triangles = 0
    core_names: set[str] = set()
    all_points: list[list[float]] = []
    for row in modules:
        path = folder / row["file"]
        if not path.is_file():
            fail(errors, f"missing module {row['file']}")
            continue
        mesh_count, triangles, names, points = validate_gltf(path, errors)
        total_meshes += mesh_count
        total_triangles += triangles
        all_points.extend(points)
        if path.name == "core.gltf":
            core_names = names
    if not REQUIRED.issubset(core_names):
        fail(errors, "core semantic hierarchy missing: " + ", ".join(sorted(REQUIRED - core_names)))
    if total_meshes != contract.get("mesh_count"):
        fail(errors, f"mesh count {total_meshes} != contract {contract.get('mesh_count')}")
    if total_triangles != contract.get("triangles"):
        fail(errors, f"triangle count {total_triangles} != contract {contract.get('triangles')}")
    if all_points:
        mins = [min(p[i] for p in all_points) for i in range(3)]
        maxs = [max(p[i] for p in all_points) for i in range(3)]
        if maxs[2] - mins[2] < 1.0:
            fail(errors, "weapon longitudinal extent is unexpectedly short")
    ejection = contract.get("effects", {}).get("ejection_local_direction")
    if ejection != [1, 0, 0]:
        fail(errors, "ejection direction is not local +X")
    loading = contract.get("loading", {})
    if loading.get("type") != "tube_per_shell" or loading.get("commit_marker") != "shell_insert":
        fail(errors, "tube loading/commit contract mismatch")
    if contract.get("first_person", {}).get("ak_magazine_timeline_forbidden") is not True:
        fail(errors, "AK magazine timeline rejection is not explicit")
    report = {
        "checks": 18,
        "failures": len(errors),
        "mesh_count": total_meshes,
        "triangles": total_triangles,
        "modules": sorted(expected_files),
        "errors": errors,
        "scope": "static JSON/glTF contract validation; no Blender/Godot import or visual acceptance",
    }
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return 1 if errors else 0


if __name__ == "__main__":
    raise SystemExit(main())