"""Offscreen material comparison; same neutral bind pose, lens, lights, render seed."""
import json, os, sys, tempfile
import bpy
from pathlib import Path
from mathutils import Vector
before,eyes,out=sys.argv[sys.argv.index('--')+1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
# Only keep renderable eye/brow surfaces from this mechanism-independent
# portrait comparison. Original joint mappings and bindings are left intact.
with tempfile.TemporaryDirectory() as temp:
 eye_doc=json.loads(Path(eyes).read_text())
 for mesh in eye_doc['meshes']:
  mesh['primitives']=[v for v in mesh['primitives'] if eye_doc['materials'][v['material']]['name'] in ('Eyebrow','Eye_Sclera','Eye_Pupil','Eye_Iris')]
 if sum(len(m['primitives']) for m in eye_doc['meshes'])!=4:raise ValueError('Expected the four original neutral eye and brow surfaces')
 clean=Path(temp)/'neutral_eyes.gltf';clean.write_text(json.dumps(eye_doc,separators=(',',':')))
 for file in (before,clean):
  bpy.ops.import_scene.gltf(filepath=str(Path(file).resolve()))
for o in bpy.data.objects:
 if o.type=='ARMATURE':
  o.animation_data_clear();o.data.pose_position='REST'
s=bpy.context.scene;s.render.engine='CYCLES';s.cycles.device='CPU';s.cycles.samples=128;s.cycles.seed=231;s.cycles.use_denoising=False
s.render.resolution_x=420;s.render.resolution_y=420;s.render.resolution_percentage=100
s.render.threads_mode='FIXED';s.render.threads=4
world=bpy.data.worlds.new('Neutral studio world');world.use_nodes=True;s.world=world
bg=world.node_tree.nodes.get('Background');bg.inputs[0].default_value=(.3,.34,.38,1);bg.inputs[1].default_value=.4
aim=Vector((0,.095,1.675))
def point(o,target):
 o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler()
cam=bpy.data.objects.new('PortraitCam',bpy.data.cameras.new('Lens'));s.collection.objects.link(cam);s.camera=cam
cam.location=(.14,.78,1.695);point(cam,aim);cam.data.type='ORTHO';cam.data.ortho_scale=.31;cam.data.clip_start=.01
if os.environ.get('DETAIL_CROP')=='1':
 aim=Vector((-.032,.145,1.65));cameye=Vector((.14,.78,1.695))
 cam.location=aim+(cameye-Vector((0,.095,1.675)));point(cam,aim)
 cam.data.ortho_scale=.138
for name,pos,energy,size in [('Softbox',(.27,.49,1.96),9,.22),('Fill',(-.31,.35,1.69),2,.29),('Rim',(-.25,-.2,1.89),5,.2)]:
 light=bpy.data.lights.new(name,'AREA');light.energy=energy;light.shape='DISK';light.size=size
 o=bpy.data.objects.new(name,light);s.collection.objects.link(o);o.location=pos;point(o,aim)
s.render.image_settings.file_format='PNG';s.render.filepath=str(Path(out).resolve())
bpy.ops.render.render(write_still=True)
