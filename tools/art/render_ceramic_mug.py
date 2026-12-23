"""Fixed-view CPU studio render of a Godot-exported product mesh (no replacement art)."""
import sys
from pathlib import Path

import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index('--') + 1:]
if len(args) != 2:
    raise SystemExit("blender -b --python render_ceramic_mug.py -- mug.glb out.jpg")
source, output = map(lambda p: Path(p).resolve(), args)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(source))
if len([o for o in bpy.context.scene.objects if o.type == 'MESH']) != 4:
    raise ValueError("Expected the four actual mug parts")
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = 48
scene.cycles.use_denoising = False
scene.cycles.seed = 631
scene.render.threads_mode = 'FIXED'
scene.render.threads = 4
scene.render.resolution_x = 560
scene.render.resolution_y = 420
scene.render.resolution_percentage = 100
world = bpy.data.worlds.new('Studio')
world.use_nodes = True
world.node_tree.nodes.get('Background').inputs['Color'].default_value = (.25,.3,.34,1)
world.node_tree.nodes.get('Background').inputs['Strength'].default_value = .42
scene.world = world
bpy.ops.mesh.primitive_plane_add(size=4, location=(0,0,-.00005))
mat = bpy.data.materials.new('Studio floor')
mat.diffuse_color = (.06,.09,.105,1)
bpy.context.object.data.materials.append(mat)
target = Vector((.017,0,.047))
def aim(obj):
    obj.rotation_euler = (target - obj.location).to_track_quat('-Z', 'Y').to_euler()
camera = bpy.data.objects.new('Review', bpy.data.cameras.new('Lens'))
scene.collection.objects.link(camera)
scene.camera = camera
camera.location = (.052,-.38,.145)
aim(camera)
camera.data.type = 'ORTHO'
camera.data.ortho_scale = .161
camera.data.clip_start = .001
for name, point, size, energy in [
        ('Key',(-.23,-.24,.34),.21,6.5), ('Fill',(.26,-.20,.20),.18,1.3),
        ('Rim',(.08,.21,.30),.17,5.0)]:
    light = bpy.data.lights.new(name,'AREA')
    light.energy = energy
    light.shape = 'DISK'
    light.size = size
    obj = bpy.data.objects.new(name,light)
    scene.collection.objects.link(obj)
    obj.location = point
    aim(obj)
scene.render.image_settings.file_format = 'JPEG'
scene.render.image_settings.quality = 93
scene.render.filepath = str(output)
bpy.ops.render.render(write_still=True)
