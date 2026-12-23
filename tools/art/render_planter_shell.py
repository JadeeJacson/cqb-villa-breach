"""Studio-only review of the five Godot-exported production pot/soil meshes."""
import sys
from pathlib import Path
import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
if len(args) != 2:
    raise SystemExit("blender -b --python render_planter_shell.py -- glb-directory review.jpg")
source, output = map(lambda p: Path(p).resolve(), args)
bpy.ops.wm.read_factory_settings(use_empty=True)
for i, kind in enumerate(("monstera", "snake", "broadleaf", "hanging", "dead")):
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=str(source / f"plant_{kind}.glb"))
    new = set(bpy.context.scene.objects) - before
    if len([o for o in new if o.type == "MESH"]) != 2:
        raise ValueError(f"{kind}: expected actual shell and soil")
    for o in new:
        if o.parent not in new:
            o.location.x += (i - 2) * .39
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = 48
scene.cycles.seed = 631
scene.cycles.use_denoising = False
scene.render.threads_mode = 'FIXED'
scene.render.threads = 4
scene.render.resolution_x = 1360
scene.render.resolution_y = 420
scene.render.resolution_percentage = 100
world = bpy.data.worlds.new("Studio")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (.25, .30, .34, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = .55
scene.world = world
bpy.ops.mesh.primitive_plane_add(size=8, location=(0, 0, -.00005))
mat = bpy.data.materials.new("Studio floor")
mat.diffuse_color = (.09, .10, .115, 1)
bpy.context.object.data.materials.append(mat)
target = Vector((0, 0, .12))
def aim(obj, at=target):
    obj.rotation_euler = (at-obj.location).to_track_quat("-Z", "Y").to_euler()

camera = bpy.data.objects.new("Review", bpy.data.cameras.new("Lens"))
scene.collection.objects.link(camera)
scene.camera = camera
camera.location = (0, -3, 1.65)
aim(camera)
camera.data.type = "ORTHO"
camera.data.ortho_scale = 2.05
for name, point, size, energy in [
    ("Key", (-.8,-.85,1.55), 1.1, 185),
    ("Fill", (.92,-.8,.85), .6, 56),
    ("Rim", (.12,.9,1.5), 1.25, 135),
]:
    light = bpy.data.lights.new(name, "AREA")
    light.energy = energy
    light.shape = "DISK"
    light.size = size
    obj = bpy.data.objects.new(name, light)
    scene.collection.objects.link(obj)
    obj.location = point
    aim(obj)
scene.render.image_settings.file_format = "JPEG"
scene.render.image_settings.quality = 94
scene.render.filepath = str(output)
bpy.ops.render.render(write_still=True)
