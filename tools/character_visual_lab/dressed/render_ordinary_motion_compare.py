"""Render a fixed noninteractive ordinary idle/walk art sequence, hard cut vs local blend."""
import argparse
import hashlib
import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

SOURCE = "cd43caec6c0d201631105e533b0972a1e3c8cd5338ffa8735d93fa76961918f0"
FPS = 18
SECONDS = 6.0
SOURCE_FPS = 24
BLEND = 0.35
SWITCHES = (1.5, 4.5)

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--asset", type=Path, required=True)
parser.add_argument("--out", type=Path, required=True)
parser.add_argument("--samples", type=int, default=16)
parser.add_argument("--frame-start", type=int, default=0)
parser.add_argument("--frame-end", type=int, default=int(FPS * SECONDS))
args = parser.parse_args(sys.argv[sys.argv.index("--")+1:])
if hashlib.sha256(args.asset.read_bytes()).hexdigest() != SOURCE:
    raise ValueError("Expected pinned ordinary character art source")
if not 0 <= args.frame_start < args.frame_end <= int(FPS*SECONDS):
    raise ValueError("Invalid frame range")
args.out.mkdir(parents=True, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(args.asset))
scene = bpy.context.scene
rig = next(object_ for object_ in scene.objects if object_.type == "ARMATURE")
source_actions = {
    track.name: track.strips[0].action
    for track in rig.animation_data.nla_tracks if track.name in ("Idle", "Walk")
}
assert set(source_actions) == {"Idle", "Walk"}
for track in rig.animation_data.nla_tracks:
    track.mute = True
names = [bone.name for bone in rig.pose.bones]
assert len(names) == 53
duration = {
    name: float((action.frame_range[1] - action.frame_range[0]) / SOURCE_FPS)
    for name, action in source_actions.items()
}
assert abs(duration["Idle"]-2.5) < 0.001 and abs(duration["Walk"]-4/3) < 0.001

def source_pose(clip, time):
    # Source clips are evaluated from actual imported actions, no generated walk.
    rig.animation_data.action = None
    for bone in rig.pose.bones:
        bone.matrix_basis = Matrix.Identity(4)
    action = source_actions[clip]
    rig.animation_data.action = action
    frame = action.frame_range[0] + ((time % duration[clip]) * SOURCE_FPS)
    scene.frame_set(math.floor(frame), subframe=frame-math.floor(frame))
    return {
        name: tuple(component.copy() for component in rig.pose.bones[name].matrix_basis.decompose())
        for name in names
    }

def sequence(time):
    if time < SWITCHES[0]:
        return ("Idle", time, None, 0.0, 1.0)
    if time < SWITCHES[1]:
        elapsed = time - SWITCHES[0]
        return ("Walk", elapsed, "Idle", SWITCHES[0]+elapsed, min(1.0, elapsed/BLEND))
    elapsed = time - SWITCHES[1]
    return ("Idle", elapsed, "Walk", SWITCHES[1]-SWITCHES[0]+elapsed, min(1.0, elapsed/BLEND))

def interpolate(outgoing, incoming, amount):
    weight = amount*amount*(3-2*amount)
    return {name: (
        outgoing[name][0].lerp(incoming[name][0], weight),
        outgoing[name][1].slerp(incoming[name][1], weight),
        outgoing[name][2].lerp(incoming[name][2], weight),
    ) for name in names}

def maximum_angle(previous, following):
    return max(math.degrees(previous[name][1].rotation_difference(following[name][1]).angle)
               if previous[name][1].dot(following[name][1]) >= 0
               else math.degrees(previous[name][1].rotation_difference(-following[name][1]).angle)
               for name in names)

poses = []
for index in range(int(SECONDS*FPS)):
    time = index / FPS
    clip, phase, prior, prior_phase, amount = sequence(time)
    direct = source_pose(clip, phase)
    smooth = interpolate(source_pose(prior, prior_phase), direct, amount) if prior and amount < 1 else direct
    poses.append((direct, smooth))
metrics=[]
for boundary in SWITCHES:
    frame = round(boundary*FPS)
    metrics.append({
        "time_seconds": boundary,
        "cut_step_degrees": maximum_angle(poses[frame-1][0], poses[frame][0]),
        "smooth_step_degrees": maximum_angle(poses[frame-1][1], poses[frame][1]),
        "cut_max_first_7_steps_degrees": max(maximum_angle(poses[i-1][0],poses[i][0]) for i in range(frame, frame+7)),
        "smooth_max_first_7_steps_degrees": max(maximum_angle(poses[i-1][1],poses[i][1]) for i in range(frame, frame+7)),
    })
report = {
    "source_sha256": SOURCE, "fps": FPS, "duration_seconds": SECONDS, "frames": len(poses),
    "source_clip_durations": duration, "blend_seconds": BLEND,
    "pose_metric": "max per sampled interval of individual local bone quaternion angular delta, degrees",
    "boundaries": metrics,
    "same_pose_outside_blend": all(all(a[name][1].rotation_difference(b[name][1]).angle < 1e-6
                                     or abs(a[name][1].dot(b[name][1]))>0.9999999
                                     for name in names)
                                   for i,(a,b) in enumerate(poses)
                                   if all(not t <= i/FPS < t+BLEND for t in SWITCHES)),
    "renderer": "Blender Cycles CPU; sampled source actions and authored display-only blend, not Godot gameplay",
}
(args.out/"motion-report.json").write_text(json.dumps(report, indent=2)+"\n")
print(json.dumps(report, indent=2), flush=True)
rig.animation_data_clear()
source_meshes = [object_ for object_ in scene.objects if object_.type == "MESH" and object_.parent == rig]
assert len(source_meshes) == 9
copy_rig = rig.copy()
copy_rig.data = rig.data.copy()
copy_rig.animation_data_clear()
bpy.context.collection.objects.link(copy_rig)
for mesh in source_meshes:
    clone = mesh.copy()
    clone.data = mesh.data
    clone.parent = copy_rig
    clone.matrix_parent_inverse = mesh.matrix_parent_inverse.copy()
    bpy.context.collection.objects.link(clone)
    for modifier in clone.modifiers:
        if modifier.type=="ARMATURE":
            modifier.object=copy_rig
    clone.animation_data_clear()
for object_ in scene.objects:
    if object_.type=="MESH" and object_.parent not in (rig,copy_rig):
        object_.hide_render=True
rig.location=Vector((-0.73,0,0.0366))
copy_rig.location=Vector((0.73,0,0.0366))

def apply_pose(target, pose):
    for name, values in pose.items():
        bone = target.pose.bones[name]
        bone.rotation_mode = "QUATERNION"
        bone.location, bone.rotation_quaternion, bone.scale = values

def material(name, color):
    result = bpy.data.materials.new(name)
    result.use_nodes=True
    shader=result.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value=(*color,1)
    shader.inputs["Roughness"].default_value=.78
    return result

floor=material("Studio floor", (.13,.16,.20))
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,0))
bpy.context.object.data.materials.append(floor)
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,3.0,0),rotation=(math.pi/2,0,0))
bpy.context.object.data.materials.append(floor)
def light(pos, power, color, size):
    bpy.ops.object.light_add(type="AREA", location=pos)
    object_=bpy.context.object
    object_.data.energy=power
    object_.data.color=color
    object_.data.shape="DISK"
    object_.data.size=size
    object_.rotation_euler=(Vector((0,0,.95))-object_.location).to_track_quat("-Z","Y").to_euler()
light((1.5,-3.0,4.0),350,(1,.91,.83),3.4)
light((-2.3,-2.1,2.4),190,(.78,.88,1),2.8)
light((0,2.3,3.4),220,(.8,.9,1),2.0)
bpy.ops.object.camera_add(location=(0,-5.5,1.19))
camera=bpy.context.object
camera.data.type="ORTHO"
camera.data.ortho_scale=2.9
camera.rotation_euler=(Vector((0,0,.92))-camera.location).to_track_quat("-Z","Y").to_euler()
scene.camera=camera
scene.world=bpy.data.worlds.new("Studio")
scene.world.color=(.13,.16,.19)
scene.render.engine="CYCLES"
scene.cycles.device="CPU"
scene.cycles.samples=args.samples
scene.cycles.use_denoising=False
scene.cycles.seed=12
scene.render.resolution_x=640
scene.render.resolution_y=480
scene.render.resolution_percentage=100
scene.render.image_settings.file_format="PNG"
scene.render.fps=FPS
for index in range(args.frame_start, args.frame_end):
    destination=args.out/f"frame-{index:04d}.png"
    if destination.exists():raise FileExistsError(destination)
    scene.frame_set(index)
    apply_pose(rig,poses[index][0])
    apply_pose(copy_rig,poses[index][1])
    bpy.context.view_layer.update()
    scene.render.filepath=str(destination)
    bpy.ops.render.render(write_still=True)
