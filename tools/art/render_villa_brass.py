"""Same-camera/same-softbox proof for two native Godot decorative pendant exports."""
import sys
from pathlib import Path
import bpy
from mathutils import Vector

args=sys.argv[sys.argv.index("--")+1:]
if len(args)!=2:raise SystemExit("render_villa_brass.py -- actual_pendant.glb image_directory")
f,d=(Path(x).resolve() for x in args);d.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(f))
meshes=[o for o in bpy.context.scene.objects if o.type=="MESH"]
if len(meshes)!=3:raise ValueError("expected 3 actual imported fixture modules")
s=bpy.context.scene;s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.samples=80;s.cycles.seed=1691;s.cycles.use_denoising=False
s.render.threads_mode="FIXED";s.render.threads=4;s.render.resolution_x=760;s.render.resolution_y=520;s.render.resolution_percentage=100
s.world=bpy.data.worlds.new("Soft grey studio");s.world.use_nodes=True
bg=s.world.node_tree.nodes["Background"];bg.inputs["Color"].default_value=(.17,.20,.22,1);bg.inputs["Strength"].default_value=.38
target=Vector((0,0,2.67))
for name,xyz,sx,sy,power in [
    ("Long silk",(-.84,1.18,3.0),.16,1.55,33),
    ("Broad card",(.80,.72,3.34),1.1,1.0,35),
    ("Rear edge",(.33,-.87,2.84),.30,.88,24),
]:
    light=bpy.data.lights.new(name,"AREA");light.shape="RECTANGLE";light.size=sx;light.size_y=sy;light.energy=power
    o=bpy.data.objects.new(name,light);s.collection.objects.link(o);o.location=xyz
    o.rotation_euler=(target-o.location).to_track_quat("-Z","Y").to_euler()
cam=bpy.data.objects.new("Studio lens",bpy.data.cameras.new("Lens"));s.collection.objects.link(cam);s.camera=cam;cam.data.type="ORTHO"
s.render.image_settings.file_format="JPEG";s.render.image_settings.quality=95
for name,eye,centre,width in [
    ("fixture",(.84,2.35,2.42),(0,0,2.83),1.13),
    ("shade",(.61,1.8,3.04),(0,0,2.655),.805),
]:
    cam.location=eye;cam.rotation_euler=(Vector(centre)-cam.location).to_track_quat("-Z","Y").to_euler();cam.data.ortho_scale=width
    s.render.filepath=str(d/(name+".jpg"));bpy.ops.render.render(write_still=True)
