"""Offline CPU footage of the two authored ordinary open-hand source clips."""
import argparse
import hashlib
import json
import math
import sys
from pathlib import Path
import bpy
from mathutils import Vector, Matrix

SOURCE = "307c7c4a00bf1f1efa1693e15d2ad5ee6fd0c678691459cf4a10be248bc4646e"
FPS = 18
SOURCE_FPS = 24
SECONDS = 4.0
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--asset", type=Path, required=True)
parser.add_argument("--out", type=Path, required=True)
parser.add_argument("--samples", type=int, default=12)
args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
if hashlib.sha256(args.asset.read_bytes()).hexdigest()!=SOURCE:
    raise ValueError("Wrong pinned independent open-hands art source")
args.out.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(args.asset))
scene=bpy.context.scene
rig=next(object_ for object_ in scene.objects if object_.type=="ARMATURE")
actions={track.name:track.strips[0].action for track in rig.animation_data.nla_tracks}
assert set(actions)=={"OpenHandsIdle","OpenHandsLift"}
for track in rig.animation_data.nla_tracks:track.mute=True
assert all(abs((action.frame_range[1]-action.frame_range[0])/SOURCE_FPS-2.0)<0.001 for action in actions.values())
for object_ in scene.objects:
    if object_.type=="MESH" and object_.parent!=rig:
        object_.hide_render=True
def pose(clip, phase):
    rig.animation_data.action=None
    for bone in rig.pose.bones:bone.matrix_basis=Matrix.Identity(4)
    action=actions[clip]
    rig.animation_data.action=action
    frame=action.frame_range[0]+phase*SOURCE_FPS
    scene.frame_set(math.floor(frame),subframe=frame-math.floor(frame))
def light(pos,power,color,size):
    bpy.ops.object.light_add(type="AREA",location=pos)
    object_=bpy.context.object
    object_.data.energy=power
    object_.data.color=color
    object_.data.shape="DISK"
    object_.data.size=size
    object_.rotation_euler=(Vector((0,-.42,1.2))-object_.location).to_track_quat("-Z","Y").to_euler()
light((1.2,-2.1,2.0),130,(1,.9,.8),1.8)
light((-1.7,-1.0,1.6),80,(.72,.82,1),1.5)
bpy.ops.object.camera_add(location=(0,-.04,1.63))
camera=bpy.context.object
camera.data.type="PERSP"
camera.data.angle=math.radians(76)
camera.rotation_euler=(Vector((0,-.45,1.19))-camera.location).to_track_quat("-Z","Y").to_euler()
scene.camera=camera
scene.world=bpy.data.worlds.new("Neutral studio")
scene.world.color=(.19,.22,.25)
scene.render.engine="CYCLES"
scene.cycles.device="CPU"
scene.cycles.samples=args.samples
scene.cycles.use_denoising=False
scene.cycles.seed=12
scene.render.resolution_x=640
scene.render.resolution_y=360
scene.render.resolution_percentage=100
scene.render.image_settings.file_format="PNG"
scene.render.fps=FPS
# These clips were authored to share the same opening and closing pose.
def snapshot():
    return [bone.matrix_basis.to_quaternion().copy() for bone in rig.pose.bones]
pose("OpenHandsIdle",2.0)
end=snapshot()
pose("OpenHandsLift",0.0)
start=snapshot()
difference=max(math.degrees(a.rotation_difference(b).angle) for a,b in zip(end,start))
report={"source_sha256":SOURCE,"fps":FPS,"duration_seconds":SECONDS,"frames":int(FPS*SECONDS),
        "clips":["OpenHandsIdle","OpenHandsLift"],"switch_seconds":2.0,
        "join_max_local_rotation_difference_degrees":difference,
        "renderer":"Blender Cycles CPU, actual authored ordinary source clips, fixed independent art camera"}
(args.out/"arms-report.json").write_text(json.dumps(report,indent=2)+"\n")
print(json.dumps(report,indent=2),flush=True)
for index in range(int(SECONDS*FPS)):
    time=index/FPS
    clip="OpenHandsIdle" if time<2.0 else "OpenHandsLift"
    pose(clip,time if time<2 else time-2)
    destination=args.out/f"frame-{index:04d}.png"
    if destination.exists():raise FileExistsError(destination)
    scene.render.filepath=str(destination)
    bpy.ops.render.render(write_still=True)
