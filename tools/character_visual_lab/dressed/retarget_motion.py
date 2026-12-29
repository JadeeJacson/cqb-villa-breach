import bpy,sys,math,hashlib
from mathutils import Vector,Quaternion
from pathlib import Path
from argparse import ArgumentParser
parser=ArgumentParser();parser.add_argument("--source",required=True,type=Path);parser.add_argument("--target",required=True,type=Path);parser.add_argument("--out",required=True,type=Path);args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
if hashlib.sha256(args.source.read_bytes()).hexdigest()!="08d3dcb5fba5f1c498cfb42e75b2b68af9c5d78d8c3715a6bea69ef84ba44b57":
    raise ValueError("Only pinned neutral C1 source accepted")
if hashlib.sha256(args.target.read_bytes()).hexdigest()!="add076e560d40b86ddbdc979b0aafc6477a1c4f9bca7c14f4edfbc53216da474":
    raise ValueError("Only exact D2a fitted target accepted")
if args.out.exists():raise SystemExit("Output exists; not overwriting")
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(args.target))
target=next(o for o in bpy.context.scene.objects if o.type=="ARMATURE")
target_objects=list(bpy.context.scene.objects)
bpy.ops.import_scene.gltf(filepath=str(args.source))
source=next(o for o in bpy.context.scene.objects if o.type=="ARMATURE" and o!=target)
source_objects=[o for o in bpy.context.scene.objects if o not in target_objects]
for track in list(source.animation_data.nla_tracks):source.animation_data.nla_tracks.remove(track)
source_actions=list(bpy.data.actions)
print('source actions',[(a.name,list(a.frame_range)) for a in source_actions])
# Only ordinary body motion; no source finger, accessory or scale tracks.
mapping={"pelvis":"DEF-hips","spine_01":"DEF-spine.001","spine_02":"DEF-spine.002","spine_03":"DEF-spine.003","neck_01":"DEF-neck","head":"DEF-head"}
ends={}
for s,ss in [('l','L'),('r','R')]:
 for tgt,src in [('clavicle','shoulder'),('upperarm','upper_arm'),('lowerarm','forearm'),('hand','hand'),('thigh','thigh'),('calf','shin'),('foot','foot'),('ball','toe')]:
  mapping[tgt+"_"+s]="DEF-"+src+"."+ss
 for a,b in [('upperarm','lowerarm'),('lowerarm','hand'),('thigh','calf'),('calf','foot'),('foot','ball')]:
  ends[a+"_"+s]=b+"_"+s
# Parent-ordered mapped body bones, rest orientation retained.
ordered=[b.name for b in target.data.bones if b.name in mapping]
assert len(ordered)==len(mapping),set(mapping)-set(ordered)
print('mapped body',ordered)
def qrest(bone):return bone.bone.matrix_local.to_quaternion()
def rest_direction(rig,b,e):
 return (rig.data.bones[e].head_local-rig.data.bones[b].head_local).normalized()
target.animation_data_create()
actions=[]
source_scale=source.data.bones["DEF-hips"].head_local.z
target_scale=target.data.bones["pelvis"].head_local.z
print("hip height scale",source_scale,target_scale)
scene=bpy.context.scene
old_fps=scene.render.fps
print("import fps",old_fps)
for clip in ["Idle","Walk","Walk_Formal"]:
 act=next(a for a in source_actions if a.name.startswith(clip+"_") and (clip!="Idle" or "Talking" not in a.name) and (clip!="Walk" or "Formal" not in a.name))
 source.animation_data.action=act
 out=bpy.data.actions.new(clip)
 target.animation_data.action=out
 start,end=act.frame_range
 frames=round((end-start)/old_fps*30)
 for frame in range(frames+1):
  t=start+(end-start)*frame/frames
  scene.frame_set(int(t),subframe=t-int(t))
  # No target translations except ordinary hip displacement, preserve rest shape.
  for pb in target.pose.bones:
   pb.rotation_mode="QUATERNION";pb.rotation_quaternion=Quaternion((1,0,0,0));pb.location=Vector((0,0,0));pb.scale=Vector((1,1,1))
  bpy.context.view_layer.update()
  for name in ordered:
   tb=target.pose.bones[name];sb=source.pose.bones[mapping[name]]
   source_rest=qrest(sb); target_rest=qrest(tb)
   delta=sb.matrix.to_quaternion()@source_rest.inverted()
   correction=Quaternion((1,0,0,0))
   if name in ends:
    end_name=ends[name]
    trd=rest_direction(target,name,end_name)
    srd=rest_direction(source,mapping[name],mapping[end_name])
    correction=trd.rotation_difference(srd)
   desired=delta@correction@target_rest
   if tb.parent:
    parent_rest=qrest(tb.parent);local_rest=parent_rest.inverted()@target_rest
    parent_pose=tb.parent.matrix.to_quaternion()
    local=local_rest.inverted()@parent_pose.inverted()@desired
   else: local=target_rest.inverted()@desired
   # Source wrist rolls were visually unnatural on the target's different hand rig.
   # Keep the target wrist's local rest; forearm movement still propagates.
   tb.rotation_quaternion=Quaternion((1,0,0,0)) if name in ("hand_l","hand_r") else local.normalized()
   if name=="pelvis":
    # Small source relative pelvis offset in the target's local rest frame.
    disp=(sb.head-sb.bone.head_local)*(target_scale/source_scale)
    tb.location=target_rest.inverted()@disp
    tb.keyframe_insert(data_path="location",frame=frame)
   tb.keyframe_insert(data_path="rotation_quaternion",frame=frame)
   bpy.context.view_layer.update()
  # Retain the target's own hand rig and add a restrained, constant
  # ordinary relaxed finger pose. No source finger tracks are copied.
  for side in ("l","r"):
   for digit in ("index","middle","ring","pinky"):
    for part,angle in (("01",10.0),("02",16.0),("03",8.0)):
     finger=target.pose.bones[f"{digit}_{part}_{side}"]
     finger.rotation_quaternion=Quaternion(Vector((1,0,0)),math.radians(angle))
     finger.keyframe_insert(data_path="rotation_quaternion",frame=frame)
 print("baked",clip,frames+1,"samples")
 actions.append(out)
# retain only target and three neutral actions
for obj in source_objects:
 if obj.name in bpy.data.objects:bpy.data.objects.remove(obj,do_unlink=True)
for action in source_actions:
 if action.name in bpy.data.actions:bpy.data.actions.remove(action)
scene.render.fps=30
for action in actions:
 track=target.animation_data.nla_tracks.new();track.name=action.name
 track.strips.new(action.name,0,action);track.mute=True
target.animation_data.action=actions[0]
for obj in bpy.context.scene.objects:obj.select_set(obj in target_objects and obj.type in {"MESH","ARMATURE"})
bpy.context.view_layer.objects.active=target
# Explicitly ensure all action ranges are exported, only selected target hierarchy.
bpy.ops.export_scene.gltf(filepath=str(args.out),export_format='GLB',use_selection=True,export_animations=True,export_animation_mode='ACTIONS',export_all_influences=False)
print('DONE',args.out)
