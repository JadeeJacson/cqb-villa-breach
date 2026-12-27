"""Render the actual exported independent retail fixture at fixed studio angles."""
import argparse,sys,math
from pathlib import Path
import bpy
from mathutils import Vector
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("--asset",type=Path,required=True);parser.add_argument("--out",type=Path,required=True)
args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(args.asset.resolve()))
scene=bpy.context.scene
objs=[o for o in scene.objects if o.type=="MESH"]
assert len(objs)==4
def plain(name,color,rough):
 m=bpy.data.materials.new(name);m.use_nodes=True;b=m.node_tree.nodes.get("Principled BSDF");b.inputs["Base Color"].default_value=(*color,1);b.inputs["Roughness"].default_value=rough;return m
floor=plain("Neutral warm studio",(.20,.22,.24),.8)
bpy.ops.mesh.primitive_plane_add(size=30,location=(0,0,0));bpy.context.object.data.materials.append(floor)
bpy.ops.mesh.primitive_plane_add(size=30,location=(0,4,0),rotation=(math.pi/2,0,0));bpy.context.object.data.materials.append(floor)
def light(pos,power,color,size):
 bpy.ops.object.light_add(type="AREA",location=pos);o=bpy.context.object;o.data.energy=power;o.data.color=color;o.data.shape="DISK";o.data.size=size;o.rotation_euler=(Vector((0,0,.45))-o.location).to_track_quat("-Z","Y").to_euler()
light((-.5,-3.1,3.0),330,(1,.92,.83),2.8)
light((2.1,-1.7,1.8),160,(.80,.88,1),2.2)
light((0,2.5,2.3),170,(.9,.95,1),1.5)
bpy.ops.object.camera_add(location=(2.3,-3.7,2.1));cam=bpy.context.object
cam.data.type="ORTHO";cam.data.ortho_scale=2.65
cam.rotation_euler=(Vector((0,0,.50))-cam.location).to_track_quat("-Z","Y").to_euler()
scene.camera=cam;scene.world=bpy.data.worlds.new("Studio");scene.world.color=(.12,.15,.18)
scene.render.engine="CYCLES";scene.cycles.samples=32;scene.cycles.seed=27;scene.cycles.use_denoising=False
scene.render.resolution_x=900;scene.render.resolution_y=640;scene.render.resolution_percentage=100
args.out.mkdir(parents=True,exist_ok=True)
for name in ("wide","detail"):
 if name=="detail":
  cam.location=(1.4,-2.8,1.45);cam.data.ortho_scale=1.12
  cam.rotation_euler=(Vector((.49,-.14,.68))-cam.location).to_track_quat("-Z","Y").to_euler()
 scene.render.filepath=str(args.out/(name+".png"));bpy.ops.render.render(write_still=True)
