"""Render actual exported seating specimen with two reproducible studio views."""
import argparse,sys
from pathlib import Path
import bpy
from mathutils import Vector
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("--asset",type=Path,required=True);parser.add_argument("--out",type=Path,required=True)
args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(args.asset.resolve()))
scene=bpy.context.scene
assert len([o for o in scene.objects if o.type=="MESH"])==5
def plain(name,color,roughness):
    m=bpy.data.materials.new(name);m.use_nodes=True;b=m.node_tree.nodes.get("Principled BSDF");b.inputs["Base Color"].default_value=(*color,1);b.inputs["Roughness"].default_value=roughness;return m
bpy.ops.mesh.primitive_plane_add(size=30,location=(0,0,-.001));bpy.context.object.data.materials.append(plain("Studio",(.17,.19,.21),.8))
target=Vector((0,0,.30))
def light(pos,power,color,size):
    bpy.ops.object.light_add(type="AREA",location=pos);o=bpy.context.object;o.data.energy=power;o.data.color=color;o.data.shape="DISK";o.data.size=size;o.rotation_euler=(target-o.location).to_track_quat("-Z","Y").to_euler()
light((-.5,-2.3,3),360,(1,.92,.83),2.9)
light((2.1,-1.4,1.8),150,(.80,.88,1),2.2)
light((0,2.5,2.3),200,(.9,.95,1),1.5)
scene.world=bpy.data.worlds.new("Neutral studio");scene.world.color=(.14,.16,.18)
bpy.ops.object.camera_add();cam=bpy.context.object;cam.data.type="ORTHO";scene.camera=cam
scene.render.engine="CYCLES";scene.cycles.samples=48;scene.cycles.seed=27;scene.cycles.use_denoising=False
scene.render.resolution_x=1000;scene.render.resolution_y=720;scene.render.resolution_percentage=100
args.out.mkdir(parents=True,exist_ok=True)
for view in ("wide","detail"):
    cam.location=(2.3,-3.9,1.9) if view=="wide" else (1.4,-2.5,1.5)
    focus=Vector((0,0,.25)) if view=="wide" else Vector((.27,-.13,.43))
    cam.data.ortho_scale=2.6 if view=="wide" else .83
    cam.rotation_euler=(focus-cam.location).to_track_quat("-Z","Y").to_euler()
    scene.render.filepath=str((args.out/(view+".png")).resolve());bpy.ops.render.render(write_still=True)
