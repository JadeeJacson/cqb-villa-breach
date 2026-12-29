"""Render ordinary hand movement in the selected cloth look; fixed art camera, no gameplay."""
import argparse,hashlib,json,math,sys
from pathlib import Path
import bpy
from mathutils import Vector,Matrix

p=argparse.ArgumentParser(description=__doc__)
p.add_argument("--asset",type=Path,required=True);p.add_argument("--asset-sha",required=True)
p.add_argument("--out",type=Path,required=True);p.add_argument("--samples",type=int,default=12)
p.add_argument("--start",type=int,default=0);p.add_argument("--end",type=int,default=72)
a=p.parse_args(sys.argv[sys.argv.index("--")+1:])
if hashlib.sha256(a.asset.read_bytes()).hexdigest()!=a.asset_sha:raise ValueError("wrong pinned art candidate")
if not 0<=a.start<a.end<=72:raise ValueError("bad frame range")
a.out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(a.asset))
scene=bpy.context.scene;rig=next(o for o in scene.objects if o.type=="ARMATURE")
actions={t.name:t.strips[0].action for t in rig.animation_data.nla_tracks}
assert set(actions)=={"OpenHandsIdle","OpenHandsLift"}
for t in rig.animation_data.nla_tracks:t.mute=True
for obj in scene.objects:
    if obj.type=="MESH" and obj.parent!=rig:obj.hide_render=True
# Material-only F2 graphite sleeve overlay; no change to actual motion/geometry.
cloth=next(m for m in bpy.data.materials if m.name=="Human.male_casualsuit01")
nodes=cloth.node_tree.nodes;links=cloth.node_tree.links
shader=next(n for n in nodes if n.type=="BSDF_PRINCIPLED")
base=shader.inputs["Base Color"];assert base.is_linked
previous=base.links[0].from_socket
mix=nodes.new("ShaderNodeMixRGB");mix.blend_type="MULTIPLY";mix.inputs[0].default_value=1;mix.inputs[2].default_value=(.78,.65,.49,1)
links.new(previous,mix.inputs[1]);links.new(mix.outputs[0],base)
def aim(obj,target):
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat("-Z","Y").to_euler()
def light(pos,target,power,color,size):
    bpy.ops.object.light_add(type="AREA",location=pos);o=bpy.context.object;o.data.energy=power;o.data.color=color;o.data.shape="DISK";o.data.size=size;aim(o,target)
target=(0,-.42,1.2)
light((1.2,-2.1,2.0),target,150,(1,.92,.84),1.2)
light((-1.7,-1.0,1.6),target,90,(.76,.85,1),1.4)
light((0,.8,1.8),target,60,(.7,.85,1),.65)
bpy.ops.object.camera_add(location=(0,-.04,1.63));camera=bpy.context.object;camera.data.type="PERSP";camera.data.angle=math.radians(76);aim(camera,(0,-.45,1.19))
scene.camera=camera;scene.world=bpy.data.worlds.new("Photo studio");scene.world.color=(.15,.18,.21)
scene.render.engine="CYCLES";scene.cycles.device="CPU";scene.cycles.samples=a.samples;scene.cycles.use_denoising=False;scene.cycles.seed=41
scene.render.resolution_x=768;scene.render.resolution_y=432;scene.render.resolution_percentage=100
scene.render.image_settings.file_format="PNG";scene.render.fps=18
report={"source_sha256":a.asset_sha,"fps":18,"duration_seconds":4,"frame_count":72,"actual_source_clips":["OpenHandsIdle","OpenHandsLift"],"duration_each_s":2,"graphite_sleeve_linear_factor":[.78,.65,.49,1],"renderer":"Blender Cycles CPU, original approved ordinary pose clips, independent material appearance"}
(a.out/"sequence-info.json").write_text(json.dumps(report,indent=2)+"\n")
for index in range(a.start,a.end):
    time=index/18
    action=actions["OpenHandsIdle" if time<2 else "OpenHandsLift"]
    phase=time if time<2 else time-2
    rig.animation_data.action=None
    for bone in rig.pose.bones:bone.matrix_basis=Matrix.Identity(4)
    rig.animation_data.action=action
    frame=action.frame_range[0]+phase*24
    scene.frame_set(math.floor(frame),subframe=frame-math.floor(frame))
    dst=a.out/f"frame-{index:04d}.png"
    if dst.exists():raise FileExistsError(dst)
    scene.render.filepath=str(dst);bpy.ops.render.render(write_still=True)
