"""Render the actual recorded and CPU-skinned independent Godot mannequin poses."""
import argparse
import hashlib
import json
import math
import sys
from pathlib import Path
import bpy
from mathutils import Vector
import numpy as np

parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("--replay",type=Path,required=True)
parser.add_argument("--out",type=Path,required=True)
parser.add_argument("--start",type=int,default=0)
parser.add_argument("--end",type=int,default=81)
parser.add_argument("--samples",type=int,default=12)
args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
report=json.loads(args.replay.with_suffix(".json").read_text())
if hashlib.sha256(args.replay.read_bytes()).hexdigest()!=report["replay_sha256"]:
    raise ValueError("Replay mismatches the recorded arrays")
data=np.load(args.replay,allow_pickle=False)
assert report["baked_frames"]==81 and report["fps"]==20 and report["surface_count"]==2
if not 0<=args.start<args.end<=81:raise ValueError("Invalid frames")
args.out.mkdir(parents=True,exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
objects=[]
for index in range(report["surface_count"]):
    mesh=bpy.data.meshes.new("Captured mannequin surface "+str(index))
    mesh.from_pydata(data[f"positions_{index}"][0].tolist(),[],data[f"triangles_{index}"].tolist())
    mesh.update()
    mesh.normals_split_custom_set_from_vertices(data[f"normals_{index}"][0].tolist())
    for face in mesh.polygons:face.use_smooth=True
    object_=bpy.data.objects.new(mesh.name,mesh)
    scene.collection.objects.link(object_)
    material=bpy.data.materials.new("Source mannequin material "+str(index))
    material.use_nodes=True
    shader=material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value=(*data[f"albedo_{index}"].tolist(),1)
    shader.inputs["Roughness"].default_value=float(data[f"roughness_{index}"])
    shader.inputs["Metallic"].default_value=float(data[f"metallic_{index}"])
    mesh.materials.append(material)
    objects.append(object_)
def studio_material(name,color):
    material=bpy.data.materials.new(name)
    material.use_nodes=True
    shader=material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value=(*color,1)
    shader.inputs["Roughness"].default_value=.85
    return material
floor=studio_material("Actual studio floor height",(.16,.22,.28))
bpy.ops.mesh.primitive_plane_add(size=8,location=(0,0,0))
bpy.context.object.data.materials.append(floor)
bpy.ops.mesh.primitive_plane_add(size=20,location=(0,5,0),rotation=(math.pi/2,0,0))
bpy.context.object.data.materials.append(floor)
def light(pos,power,color,size):
    bpy.ops.object.light_add(type="AREA",location=pos)
    object_=bpy.context.object
    object_.data.energy=power
    object_.data.color=color
    object_.data.shape="DISK"
    object_.data.size=size
    object_.rotation_euler=(Vector((0,0,.7))-object_.location).to_track_quat("-Z","Y").to_euler()
light((2,-3,4),260,(1,.9,.8),3.2)
light((-2,-1,2.7),130,(.78,.88,1),2.6)
light((0,1.6,3.2),140,(.8,.9,1),2.0)
bpy.ops.object.camera_add(location=(3.3,-4.8,2.6))
camera=bpy.context.object
camera.data.type="ORTHO"
camera.data.ortho_scale=2.7
camera.rotation_euler=(Vector((-.1,.00,.88))-camera.location).to_track_quat("-Z","Y").to_euler()
scene.camera=camera
scene.world=bpy.data.worlds.new("Studio")
scene.world.color=(.15,.18,.2)
scene.render.engine="CYCLES"
scene.cycles.device="CPU"
scene.cycles.samples=args.samples
scene.cycles.use_denoising=False
scene.cycles.seed=12
scene.render.resolution_x=640
scene.render.resolution_y=480
scene.render.resolution_percentage=100
scene.render.image_settings.file_format="PNG"
scene.render.fps=report["fps"]
for frame in range(args.start,args.end):
    for index,object_ in enumerate(objects):
        mesh=object_.data
        mesh.vertices.foreach_set("co",data[f"positions_{index}"][frame].ravel())
        mesh.update()
        mesh.normals_split_custom_set_from_vertices(data[f"normals_{index}"][frame].tolist())
    scene.frame_set(frame)
    destination=args.out/f"frame-{frame:04d}.png"
    if destination.exists():raise FileExistsError(destination)
    scene.render.filepath=str(destination)
    bpy.ops.render.render(write_still=True)
