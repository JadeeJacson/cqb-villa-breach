"""Offscreen material comparison; same neutral bind pose, lens, lights, render seed."""
import base64, json, math, os, sys, tempfile
import bpy
from pathlib import Path
from mathutils import Vector
args = sys.argv[sys.argv.index('--')+1:]
if not 3 <= len(args) <= 7 or (len(args)>=4 and args[3] not in ("close","portrait","mouth")):
 raise SystemExit("usage: blender -b --python render_neutral_face.py -- HEAD.gltf DETAILS.gltf out.png [close|portrait|mouth [shape_weight [yaw_degrees [NeutralBlink|PortraitSmile]]]]")
before, eyes, out = args[:3]
scale = args[3] if len(args)>=4 else "close"
weight = float(args[4]) if len(args)>=5 else None
yaw = float(args[5]) if len(args)>=6 else 0.0
shape=args[6] if len(args)>=7 else "NeutralBlink"
if shape not in ("NeutralBlink","PortraitSmile"): raise ValueError("Unknown portrait expression")
if weight is not None and not 0.0 <= weight <= 1.0: raise ValueError("Expected weight in [0, 1]")
if not math.isfinite(yaw) or abs(yaw)>60: raise ValueError("Expected a portrait angle within 60 degrees")
bpy.ops.wm.read_factory_settings(use_empty=True)
# Only keep renderable eye/brow surfaces from this mechanism-independent
# portrait comparison. Original joint mappings and bindings are left intact.
with tempfile.TemporaryDirectory() as temp:
 eye_doc=json.loads(Path(eyes).read_text(encoding="utf-8"))
 for image in eye_doc.get("images",[]):
  uri=image.get("uri","")
  if uri and not uri.startswith("data:"):
   data=(Path(eyes).parent/uri).resolve().read_bytes()
   image["uri"]="data:image/png;base64,"+base64.b64encode(data).decode()
 for mesh in eye_doc['meshes']:
  mesh['primitives']=[v for v in mesh['primitives'] if eye_doc['materials'][v['material']]['name'] in ('Eyebrow','Eye_Sclera','Eye_Pupil','Eye_Iris')]
 if sum(len(m['primitives']) for m in eye_doc['meshes'])!=4:raise ValueError('Expected the four original neutral eye and brow surfaces')
 clean=Path(temp)/'neutral_eyes.gltf';clean.write_text(json.dumps(eye_doc,separators=(',',':')), encoding='utf-8')
 for file in (before,clean):
  bpy.ops.import_scene.gltf(filepath=str(Path(file).resolve()))
if weight is not None:
 channels = [o.data.shape_keys.key_blocks[shape] for o in bpy.data.objects
             if o.type=='MESH' and o.data.shape_keys and shape in o.data.shape_keys.key_blocks]
 if len(channels)!=1: raise ValueError("Expected one reviewed facial channel on the actual head")
 channels[0].value=weight
for o in bpy.data.objects:
 if o.type=='ARMATURE':
  o.animation_data_clear();o.data.pose_position='REST'
s=bpy.context.scene;s.render.engine='CYCLES';s.cycles.device='CPU';s.cycles.samples=96;s.cycles.seed=231;s.cycles.use_denoising=False
s.render.resolution_x=540;s.render.resolution_y=290;s.render.resolution_percentage=100
s.render.threads_mode='FIXED';s.render.threads=4
world=bpy.data.worlds.new('Neutral studio world');world.use_nodes=True;s.world=world
bg=world.node_tree.nodes.get('Background');bg.inputs[0].default_value=(.3,.34,.38,1);bg.inputs[1].default_value=.4
aim=Vector((0,.13,1.681))
def point(o,target):
 o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler()
cam=bpy.data.objects.new('PortraitCam',bpy.data.cameras.new('Lens'));s.collection.objects.link(cam);s.camera=cam
cam.location=(.045,.78,1.695);point(cam,aim);cam.data.type='ORTHO';cam.data.ortho_scale=.14;cam.data.clip_start=.01
if scale == 'portrait':
 aim=Vector((0,.10,1.674));point(cam,aim)
 cam.data.ortho_scale=.318
 s.render.resolution_y=480
if scale == 'mouth':
 aim=Vector((0,.13,1.610));point(cam,aim);cam.data.ortho_scale=.150
 s.render.resolution_y=330
if yaw:
 from mathutils import Matrix
 cam.location=aim+Matrix.Rotation(math.radians(yaw),3,'Z')@(cam.location-aim)
 point(cam,aim)
for name,pos,energy,size in [('Softbox',(.27,.49,1.96),9,.22),('Fill',(-.31,.35,1.69),2,.29),('Rim',(-.25,-.2,1.89),5,.2)]:
 light=bpy.data.lights.new(name,'AREA');light.energy=energy;light.shape='DISK';light.size=size
 o=bpy.data.objects.new(name,light);s.collection.objects.link(o);o.location=pos;point(o,aim)
s.render.image_settings.file_format='JPEG' if Path(out).suffix.lower() in ('.jpg','.jpeg') else 'PNG'
s.render.image_settings.quality=93
s.render.filepath=str(Path(out).resolve())
bpy.ops.render.render(write_still=True)
