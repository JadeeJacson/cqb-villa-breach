"""Fixed CPU studio render of actual Godot-exported decorative villa meshes.

blender -b -t 4 --python tools/art/render_villa_rug_review.py -- review.glb review.png
This deliberately does not resemble a gameplay camera or claim live GPU output.
"""
import bpy
import sys
from pathlib import Path
from mathutils import Vector

src, out = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(Path(src).resolve()))
# Godot 4.7's GLTFDocument writes KHR_texture_transform for the albedo and
# metallic/roughness but omits it on the normal/AO slots. In Godot all four
# use the same UV1 transform. Carry that same vector into the studio-only
# importer graph so the CPU review follows the actual bound material.
rug = bpy.data.materials.get("VL_Rug")
if rug:
    nodes = rug.node_tree.nodes
    links = rug.node_tree.links
    color = next((n for n in nodes if n.type == "TEX_IMAGE" and n.image and
                  n.image.name.startswith("living_rug_albedo")), None)
    if color and color.inputs["Vector"].is_linked:
        same_uv = color.inputs["Vector"].links[0].from_socket
        for node in nodes:
            if node.type == "TEX_IMAGE" and node.image and node.image.name.startswith(
                    ("living_rug_normal", "living_rug_orm")):
                links.new(same_uv, node.inputs["Vector"])
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 96
scene.cycles.seed = 311
scene.cycles.use_denoising = False
scene.render.threads_mode = "FIXED"
scene.render.threads = 4
scene.render.resolution_x = 600
scene.render.resolution_y = 600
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
p.inputs["Base Color"].default_value = (.082, .090, .095, 1)
p.inputs["Roughness"].default_value = .83
floor.data.materials.append(mat)
cam = bpy.data.objects.new("Textile review", bpy.data.cameras.new("Orthographic"))
scene.collection.objects.link(cam)
scene.camera = cam
cam.location = (4.4, -5.8, 7.2)
aim(cam, (0,0,.13))
cam.data.type = "ORTHO"
cam.data.ortho_scale = 5.55
for name, position, power, size in [
    ("Window-like key", (-3.2, -4.0, 5.5), 1500, 4.0),
    ("Broad room fill", (4.0, 2.0, 4.2), 720, 4.0),
    ("Grazing textile highlight", (-3.0, 3.0, 1.6), 120, 3.0),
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
