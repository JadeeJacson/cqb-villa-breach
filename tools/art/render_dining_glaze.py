"""Render the actual Godot-exported dining group in two studio views. Blender CPU.
blender -b -t 4 --python tools/art/render_dining_glaze.py -- group.glb output-prefix
"""
import bpy
from pathlib import Path
from mathutils import Vector
import sys

src, prefix=sys.argv[sys.argv.index('--')+1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(Path(src).resolve()))
scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.device='CPU'
scene.cycles.samples=64;scene.cycles.seed=122;scene.cycles.use_denoising=False
scene.render.threads_mode='FIXED';scene.render.threads=4
scene.render.resolution_x=696;scene.render.resolution_y=424;scene.render.resolution_percentage=100
scene.world=bpy.data.worlds.new('Soft overcast studio');scene.world.use_nodes=True
bg=scene.world.node_tree.nodes['Background'];bg.inputs[0].default_value=(.44,.47,.49,1);bg.inputs[1].default_value=.48
def aim(ob, pos):
    ob.rotation_euler=(Vector(pos)-ob.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.mesh.primitive_plane_add(size=50,location=(0,0,-.003))
floor=bpy.context.object; m=bpy.data.materials.new('Backdrop');m.diffuse_color=(.12,.13,.13,1);floor.data.materials.append(m)
for name,loc,power,size in [('Soft window',(-1.1,-2.8,4.4),420,2.7),('Fill',(3.0,1.3,3.4),230,2.6),('Gloss strip',(-2.1,2.1,2.5),110,1.2)]:
    light=bpy.data.lights.new(name,'AREA');o=bpy.data.objects.new(name,light);scene.collection.objects.link(o)
    light.shape='DISK';light.size=size;light.energy=power;o.location=loc;aim(o,(0,0,.79))
cam=bpy.data.objects.new('Dining review',bpy.data.cameras.new('Ortho'));scene.collection.objects.link(cam);scene.camera=cam;cam.data.type='ORTHO'
for key,position,target,span in [
    ('table',(2.7,-4.2,4.7),(0,0,.62),3.45),
    ('close',(1.35,-1.16,1.62),(.93,-.42,.82),.53)]:
    cam.location=position;aim(cam,target);cam.data.ortho_scale=span
    scene.render.filepath=str(Path(prefix+'-'+key+'.png').resolve())
    bpy.ops.render.render(write_still=True)
