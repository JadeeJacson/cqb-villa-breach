"""Fixed CPU studio render of actual Godot-exported decorative villa meshes.

blender -b -t 4 --python tools/art/render_villa_stone_review.py -- review.glb review.png
This deliberately does not resemble a gameplay camera or claim live GPU output.
"""
import bpy
import math
import sys
from pathlib import Path
from mathutils import Vector

src, out = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(Path(src).resolve()))
# Rotate the whole cabinet in the studio so its doors and brass handles, not
# its back panel, face the same fixed camera in both images.
board = bpy.data.objects["sideboard"]
board.rotation_mode = "XYZ"
board.rotation_euler.z += math.pi
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 72
scene.cycles.seed = 311
scene.cycles.use_denoising = False
scene.render.threads_mode = "FIXED"
scene.render.threads = 4
scene.render.resolution_x = 680
scene.render.resolution_y = 530
scene.render.resolution_percentage = 100
scene.world = bpy.data.worlds.new("same soft studio environment")
scene.world.use_nodes = True
bg = scene.world.node_tree.nodes.get("Background")
bg.inputs[0].default_value = (.48, .47, .43, 1)
bg.inputs[1].default_value = .5

def aim(obj, pos):
    obj.rotation_euler = (Vector(pos) - obj.location).to_track_quat("-Z", "Y").to_euler()

# Keep neutral ground and lights identical for before and after exports.
bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, -.002))
floor = bpy.context.object
floor.name = "Studio floor - independent of gameplay"
mat = bpy.data.materials.new("Soft graphite studio")
mat.use_nodes = True
p = mat.node_tree.nodes.get("Principled BSDF")
p.inputs["Base Color"].default_value = (.115, .105, .092, 1)
p.inputs["Roughness"].default_value = .83
floor.data.materials.append(mat)
cam = bpy.data.objects.new("Furniture slab review", bpy.data.cameras.new("Orthographic"))
scene.collection.objects.link(cam)
scene.camera = cam
cam.location = (2.7, -5.8, 4.1)
aim(cam, (-.09,.01,.46))
cam.data.type = "ORTHO"
cam.data.ortho_scale = 3.90
for name, position, power, size in [
    ("Window-like key", (-3.2, -4.0, 5.5), 1500, 4.0),
    ("Broad room fill", (4.0, 2.0, 4.2), 720, 4.0),
    ("Grazing studio highlight", (-3.0, 3.0, 1.6), 120, 3.0),
]:
    light = bpy.data.lights.new(name, "AREA")
    light.energy = power
    light.shape = "DISK"
    light.size = size
    obj = bpy.data.objects.new(name, light)
    scene.collection.objects.link(obj)
    obj.location = position
    aim(obj, (0,0,0))
scene.render.image_settings.file_format = "PNG"
scene.render.filepath = str(Path(out).resolve())
bpy.ops.render.render(write_still=True)
