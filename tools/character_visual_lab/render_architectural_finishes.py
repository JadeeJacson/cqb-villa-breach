"""Render the actual exported GLB finish specimens under fixed studio lighting."""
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
column=args.asset.name.startswith("column")
def plain(name,color,roughness):
    m=bpy.data.materials.new(name);m.use_nodes=True;b=m.node_tree.nodes.get("Principled BSDF");b.inputs["Base Color"].default_value=(*color,1);b.inputs["Roughness"].default_value=roughness;return m
if column:
    bpy.ops.mesh.primitive_plane_add(size=30,location=(0,0,-.003));bpy.context.object.data.materials.append(plain("Studio",(.16,.18,.20),.82))
target=Vector((0,0,1.2 if column else 0))
def light(pos,power,color,size):
    bpy.ops.object.light_add(type="AREA",location=pos);o=bpy.context.object;o.data.energy=power;o.data.color=color;o.data.shape="DISK";o.data.size=size;o.rotation_euler=(target-o.location).to_track_quat("-Z","Y").to_euler()
if column:
    light((-2,-3,4),460,(1,.94,.85),3);light((3,-2,2),220,(.82,.90,1),2.5);light((0,2.5,3.6),260,(.96,.98,1),2)
else:
    light((-1.4,-1.8,-2.3),250,(1,.95,.85),2);light((2,-.4,-1.8),110,(.82,.90,1),1.8);light((0,1.7,-.9),100,(1,.98,.92),1.2)
bpy.ops.object.camera_add();cam=bpy.context.object;cam.data.type="ORTHO";scene.camera=cam
scene.world=bpy.data.worlds.new("Neutral studio");scene.world.color=(.16,.18,.20)
scene.render.engine="CYCLES";scene.cycles.samples=32;scene.cycles.seed=27;scene.cycles.use_denoising=False
scene.render.resolution_x=900;scene.render.resolution_y=720;scene.render.resolution_percentage=100
args.out.mkdir(parents=True,exist_ok=True)
for view in ("wide","detail"):
    if column:
        cam.location=(3,-5,2.5) if view=="wide" else (1.7,-3.2,1.0)
        focus=Vector((0,0,1.19 if view=="wide" else .43));cam.data.ortho_scale=3.35 if view=="wide" else 1.10
    else:
        cam.location=(2.3,-3.2,-3.1) if view=="wide" else (1.4,-2.0,-2.7)
        focus=Vector((0,0,0)) if view=="wide" else Vector((.31,-.29,-.02));cam.data.ortho_scale=2.46 if view=="wide" else 1.05
    cam.rotation_euler=(focus-cam.location).to_track_quat("-Z","Y").to_euler()
    scene.render.filepath=str((args.out/(view+".png")).resolve());bpy.ops.render.render(write_still=True)
