"""Render the actual visible panels exported from the Villa. No redraws or mock-up replacements."""
import math
import sys
from pathlib import Path
import bpy
from mathutils import Vector

args=sys.argv[sys.argv.index("--")+1:]
if len(args)!=2:raise SystemExit("render_villa_gallery.py -- GLB_DIRECTORY IMAGE_DIRECTORY")
src,out=map(lambda x:Path(x).resolve(),args);out.mkdir(exist_ok=True,parents=True)
for stem in ("dining","entry","gallery","upper","upper_gallery"):
    file=src/(stem+".glb")
    if not file.exists():continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(file))
    meshes=[ob for ob in bpy.context.scene.objects if ob.type=="MESH"]
    if len(meshes) not in (2,5): raise ValueError((stem,len(meshes)))
    s=bpy.context.scene
    s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.samples=40;s.cycles.seed=761
    s.cycles.use_denoising=False;s.render.threads_mode="FIXED";s.render.threads=4
    s.render.resolution_x=780;s.render.resolution_y=492;s.render.resolution_percentage=100
    s.world=bpy.data.worlds.new("Neutral wall");s.world.use_nodes=True
    bg=s.world.node_tree.nodes["Background"];bg.inputs["Color"].default_value=(.38,.38,.38,1);bg.inputs["Strength"].default_value=.5
    bpy.ops.mesh.primitive_plane_add(size=8,location=(0,-.033,0),rotation=(-math.pi/2,0,0))
    wall=bpy.data.materials.new("Review wall");wall.diffuse_color=(.22,.23,.21,1);bpy.context.object.data.materials.append(wall)
    target=Vector((0,0,0))
    for name,xyz,power,size in [("Studio key",(-1.1,1.6,1.85),100,1.65),("Bounce",(1.2,2.0,.25),43,1.4)]:
        light=bpy.data.lights.new(name,"AREA");light.energy=power;light.size=size
        obj=bpy.data.objects.new(name,light);s.collection.objects.link(obj);obj.location=xyz
        obj.rotation_euler=(target-obj.location).to_track_quat("-Z","Y").to_euler()
    cam=bpy.data.objects.new("Framed print camera",bpy.data.cameras.new("Lens"));s.collection.objects.link(cam);s.camera=cam
    cam.location=(.09,2.9,.035);cam.rotation_euler=(target-cam.location).to_track_quat("-Z","Y").to_euler()
    cam.data.type="ORTHO";cam.data.ortho_scale=1.92
    s.render.image_settings.file_format="JPEG";s.render.image_settings.quality=95
    s.render.filepath=str(out/(stem+".jpg"));bpy.ops.render.render(write_still=True)
