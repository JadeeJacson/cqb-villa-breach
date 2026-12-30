"""CPU portrait study, same ordinary rest pose and fixed lens for actual GLB variants."""
import argparse,sys,math
from pathlib import Path
import bpy
from mathutils import Vector,Matrix
parser=argparse.ArgumentParser()
parser.add_argument("--asset",type=Path,required=True);parser.add_argument("--out",type=Path,required=True)
args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(args.asset))
scene=bpy.context.scene
rig=next(object_ for object_ in scene.objects if object_.type=="ARMATURE")
rig.animation_data_clear()
for bone in rig.pose.bones:bone.matrix_basis=Matrix.Identity(4)
bpy.context.view_layer.update()
# Fix camera around eyes and hair from actual source skeleton.
head=rig.matrix_world@rig.pose.bones["head"].head
print("Rest head",head[:])
target=Vector((0,0,head.z+.075))
bpy.ops.object.camera_add(location=(0,-2.2,target.z+.015))
cam=bpy.context.object
cam.data.type="ORTHO";cam.data.ortho_scale=.39
cam.rotation_euler=(target-cam.location).to_track_quat("-Z","Y").to_euler()
scene.camera=cam
scene.world=bpy.data.worlds.new("Neutral studio");scene.world.color=(.10,.12,.14)
def light(pos,power,color,size):
    bpy.ops.object.light_add(type="AREA",location=pos);object_=bpy.context.object
    object_.data.energy=power;object_.data.color=color;object_.data.shape="DISK";object_.data.size=size
    object_.rotation_euler=(target-object_.location).to_track_quat("-Z","Y").to_euler()
    return object_
key=light((.43,-.82,target.z+.34),32,(1,.95,.9),.48)
fill=light((-.8,-.6,target.z+.14),18,(.9,.95,1),.8)
scene.render.engine="CYCLES";scene.cycles.samples=48;scene.cycles.seed=22;scene.cycles.use_denoising=False
scene.render.resolution_x=640;scene.render.resolution_y=640;scene.render.resolution_percentage=100
args.out.mkdir(parents=True,exist_ok=True)
for label in ("front","angle"):
    if label=="angle":
        cam.location=(.65,-2.05,target.z+.04)
        cam.rotation_euler=(target-cam.location).to_track_quat("-Z","Y").to_euler()
        key.location=(.95,-.4,target.z+.22);key.data.size=.22;key.data.energy=35
        key.rotation_euler=(target-key.location).to_track_quat("-Z","Y").to_euler()
    scene.render.filepath=str(args.out/(label+".png"))
    bpy.ops.render.render(write_still=True)
