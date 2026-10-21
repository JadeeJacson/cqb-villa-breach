#!/usr/bin/env python3
"""Render neutral Blender QA views of the refined shotgun asset."""

from __future__ import annotations

import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector


def look_at(obj: bpy.types.Object, target: tuple[float, float, float]) -> None:
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()


def add_area(name: str, location, energy: float, size: float, color) -> None:
    light_data = bpy.data.lights.new(name, "AREA")
    light_data.energy = energy
    light_data.shape = "DISK"
    light_data.size = size
    light_data.color = color
    light = bpy.data.objects.new(name, light_data)
    bpy.context.scene.collection.objects.link(light)
    light.location = location
    look_at(light, (0, 0.02, -0.16))


def main() -> None:
    tail = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    if len(tail) != 2:
        raise SystemExit("expected REPO and OUTPUT_DIR")
    repo, output = Path(tail[0]).resolve(), Path(tail[1]).resolve()
    output.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    runtime = repo / "assets/models/weapons/realism_v1/shotgun"
    for module in ("core", "foreend", "furniture", "sights", "shell"):
        bpy.ops.import_scene.gltf(filepath=str(runtime / f"{module}.gltf"))

    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1120
    scene.render.resolution_y = 630
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.film_transparent = False
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.world.color = (0.006, 0.009, 0.014)

    bpy.ops.mesh.primitive_plane_add(size=8, location=(0, 0.18, -0.082))
    plane = bpy.context.object
    plane.name = "QA Ground"
    ground = bpy.data.materials.new("QA Ground")
    ground.diffuse_color = (0.012, 0.018, 0.025, 1)
    ground.roughness = 0.78
    plane.data.materials.append(ground)

    add_area("Key", (0.75, 0.9, -0.08), 950, 0.8, (1.0, 0.84, 0.68))
    add_area("Fill", (-0.85, 0.45, -0.22), 720, 0.9, (0.55, 0.72, 1.0))
    add_area("Rim", (0.15, 0.35, -1.0), 820, 0.55, (0.65, 0.82, 1.0))

    camera_data = bpy.data.cameras.new("QA Camera")
    camera_data.lens = 62
    camera_data.sensor_width = 36
    camera = bpy.data.objects.new("QA Camera", camera_data)
    scene.collection.objects.link(camera)
    scene.camera = camera
    # Runtime Godot coordinates (+Y up, -Z muzzle) are imported into Blender as
    # +Z up, +Y muzzle. Positions below are Blender coordinates.
    target = (0, 0.18, 0.035)
    views = {
        "right": ((1.45, 0.18, 0.10), 52),
        "left": ((-1.45, 0.18, 0.10), 52),
        "top": ((0.0, 0.18, 1.65), 52),
        "three-quarter": ((1.10, -0.62, 0.52), 50),
        "first-person": ((0.0, -0.53, 0.145), 43),
    }
    for name, (location, lens) in views.items():
        camera.location = location
        camera.data.lens = lens
        look_at(camera, (0, 0.34, 0.10) if name == "first-person" else target)
        scene.render.filepath = str(output / f"shotgun-{name}.png")
        bpy.ops.render.render(write_still=True)
    print("SHOTGUN_RENDER_DONE views=5")


if __name__ == "__main__":
    main()