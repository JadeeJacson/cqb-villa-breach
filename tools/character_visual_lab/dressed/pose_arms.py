"""Original ordinary open-hand art poses, no held objects or functional actions."""
import bpy,sys,math,hashlib
from argparse import ArgumentParser
from pathlib import Path
from mathutils import Vector,Quaternion
p=ArgumentParser();p.add_argument("--asset",type=Path,required=True);p.add_argument("--output",type=Path,required=True);p.add_argument("--preview",type=Path,required=True);a=p.parse_args(sys.argv[sys.argv.index("--")+1:])
if hashlib.sha256(a.asset.read_bytes()).hexdigest()!="fc28c563823c4a4226e2c013f42a8520e28c31efc5d20e3a2df54f4210c92c18":raise ValueError("Unexpected neutral arms asset")
if a.output.exists():raise SystemExit("Output exists; not overwriting")
bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(a.asset))
rig=next(o for o in bpy.context.scene.objects if o.type=="ARMATURE")
visible=[o for o in bpy.context.scene.objects if o.type=="MESH" and o.parent==rig]
print("visible garment and hand meshes",[(o.name,len(o.data.vertices)) for o in visible])
assert len(visible)==2
rig.animation_data_create()
scene=bpy.context.scene;scene.render.fps=30
def qrest(pb):return pb.bone.matrix_local.to_quaternion()
def align(name,child,target_direction):
 pb=rig.pose.bones[name];rest=pb.bone.matrix_local.to_quaternion()
 current=(rig.pose.bones[child].head-pb.head).normalized()
 delta=current.rotation_difference(target_direction.normalized())
 desired=delta@pb.matrix.to_quaternion()
 qlocal=(qrest(pb.parent).inverted()@rest).inverted()@pb.parent.matrix.to_quaternion().inverted()@desired
 pb.rotation_quaternion=qlocal.normalized()
 bpy.context.view_layer.update()
def pose(height,spread):
 for pb in rig.pose.bones:
  pb.rotation_mode="QUATERNION";pb.rotation_quaternion=Quaternion((1,0,0,0))
 bpy.context.view_layer.update()
 for s,sgn in (("l",1),("r",-1)):
  align("upperarm_"+s,"lowerarm_"+s,Vector((sgn*.30,-.68,-.67)))
  align("lowerarm_"+s,"hand_"+s,Vector((-sgn*spread,-.90,height)))
  # Target wrist rest and restrained open hand; no source grip/operation.
  rig.pose.bones["hand_"+s].rotation_quaternion=Quaternion((1,0,0,0))
  for digit in ("index","middle","ring","pinky"):
   for piece,degrees in (("01",5),("02",8),("03",4)):
    rig.pose.bones[f"{digit}_{piece}_{s}"].rotation_quaternion=Quaternion(Vector((1,0,0)),math.radians(degrees))
  bpy.context.view_layer.update()
names=[f"{part}_{s}" for s in ("l","r") for part in ("upperarm","lowerarm","hand")]+[f"{digit}_{piece}_{s}" for s in ("l","r") for digit in ("index","middle","ring","pinky") for piece in ("01","02","03")]
actions=[]
for clip in ("OpenHandsIdle","OpenHandsLift"):
 action=bpy.data.actions.new(clip);rig.animation_data.action=action
 for frame in range(61):
  t=frame/60
  if clip=="OpenHandsIdle":
   height=.25+.045*math.sin(t*math.tau);spread=.22
  else:
   height=.25+.35*math.sin(math.pi*t)**2;spread=.22+.05*math.sin(math.pi*t)**2
  pose(height,spread)
  for name in names:rig.pose.bones[name].keyframe_insert(data_path="rotation_quaternion",frame=frame)
 actions.append(action)
for action in actions:
 track=rig.animation_data.nla_tracks.new();track.name=action.name;track.strips.new(action.name,0,action);track.mute=True
rig.animation_data.action=actions[0]
scene.frame_set(0)
for o in bpy.context.scene.objects:o.select_set(o==rig or o in visible)
bpy.context.view_layer.objects.active=rig
bpy.ops.export_scene.gltf(filepath=str(a.output),export_format="GLB",use_selection=True,export_animations=True,export_animation_mode="ACTIONS")
print("Exported",a.output)
# Fixed independent art camera, not a player or simulation.
def light(pos,power,color,size):
 bpy.ops.object.light_add(type="AREA",location=pos);o=bpy.context.object;o.data.energy=power;o.data.color=color;o.data.shape="DISK";o.data.size=size;o.rotation_euler=(Vector((0,-.42,1.2))-o.location).to_track_quat("-Z","Y").to_euler()
light((1.2,-2.1,2.0),130,(1,.9,.8),1.8)
light((-1.7,-1.0,1.6),80,(.72,.82,1),1.5)
bpy.ops.object.camera_add(location=(0,-.04,1.63));cam=bpy.context.object;cam.data.type="PERSP";cam.data.angle=math.radians(76)
cam.rotation_euler=(Vector((0,-.45,1.19))-cam.location).to_track_quat("-Z","Y").to_euler()
scene.camera=cam;scene.world=bpy.data.worlds.new("Studio");scene.world.color=(.19,.22,.25)
scene.render.engine="CYCLES";scene.cycles.samples=32;scene.cycles.seed=12;scene.cycles.use_denoising=False
scene.render.resolution_x=800;scene.render.resolution_y=450;scene.render.resolution_percentage=100
a.preview.mkdir(parents=True,exist_ok=True)
for label,index,frame in [("neutral",0,15),("lift",1,30)]:
 rig.animation_data.action=actions[index];scene.frame_set(frame)
 scene.render.filepath=str(a.preview/(label+".png"));bpy.ops.render.render(write_still=True)
