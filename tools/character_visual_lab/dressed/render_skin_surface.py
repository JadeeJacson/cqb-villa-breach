"""Fixed close-up material review of independent ordinary art GLBs in Cycles CPU."""
import argparse,math,sys
from pathlib import Path
import bpy
from mathutils import Vector
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("--asset",type=Path,required=True)
parser.add_argument("--kind",choices=("body","arms"),required=True)
parser.add_argument("--out",type=Path,required=True)
args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(args.asset))
scene=bpy.context.scene
rig=next(object_ for object_ in scene.objects if object_.type=="ARMATURE")
for track in rig.animation_data.nla_tracks:track.mute=True
clip="Idle" if args.kind=="body" else "OpenHandsLift"
action=next(a for a in bpy.data.actions if a.name==clip or a.name.startswith(clip+"_"))
rig.animation_data.action=action
frame=action.frame_range[0]+(action.frame_range[1]-action.frame_range[0])*(.35 if args.kind=="body" else .5)
scene.frame_set(int(frame),subframe=frame-int(frame))
bpy.context.view_layer.update()
if args.kind=="body":
    target=Vector((0,0,1.52));camera_pos=(.28,-2.6,1.59);ortho=.48
else:
    target=Vector((0,-.45,1.28));camera_pos=(0,-.04,1.63)
bpy.ops.object.camera_add(location=camera_pos);cam=bpy.context.object
cam.rotation_euler=(target-cam.location).to_track_quat("-Z","Y").to_euler()
if args.kind=="body":cam.data.type="ORTHO";cam.data.ortho_scale=ortho
else:cam.data.type="PERSP";cam.data.angle=math.radians(76)
scene.camera=cam
scene.world=bpy.data.worlds.new("Neutral studio");scene.world.color=(.11,.13,.15)
scene.render.engine="CYCLES";scene.cycles.samples=48;scene.cycles.seed=12;scene.cycles.use_denoising=False
scene.render.resolution_x=640
scene.render.resolution_y=640 if args.kind=="body" else 360
scene.render.resolution_percentage=100
def light(pos,power,color,size):
    bpy.ops.object.light_add(type="AREA",location=pos);object_=bpy.context.object
    object_.data.energy=power;object_.data.color=color;object_.data.shape="DISK";object_.data.size=size
    object_.rotation_euler=(target-object_.location).to_track_quat("-Z","Y").to_euler()
    return object_
if args.kind=="body":positions=[((.75,-1.0,2.05),45,(1,.95,.89),.85),((-1.0,-.5,1.72),20,(.86,.92,1),.8)]
else:positions=[((.65,-1.2,1.85),35,(1,.95,.89),.65),((-.9,-.52,1.45),16,(.86,.92,1),.65)]
key,fill=[light(*entry) for entry in positions]
args.out.mkdir(parents=True,exist_ok=True)
for label in ("soft","grazing"):
    if label=="grazing":
        key.location=(1.1,-.25,1.70) if args.kind=="body" else (1.08,-.75,1.48)
        key.rotation_euler=(target-key.location).to_track_quat("-Z","Y").to_euler()
        key.data.energy=70 if args.kind=="body" else 46
        key.data.size=.18
        fill.data.energy=8
    scene.render.filepath=str(args.out/(label+".png"))
    bpy.ops.render.render(write_still=True)
