"""Fixed CPU comparison of the two actual exported clock bodies; not a game screenshot."""
from pathlib import Path
import sys
import bpy
from mathutils import Vector
args=sys.argv[sys.argv.index("--")+1:]
if len(args)!=2:raise SystemExit("render_archive_clock.py -- GLB_DIRECTORY OUTPUT_DIRECTORY")
source,out=(Path(s).resolve() for s in args);out.mkdir(parents=True,exist_ok=True)
for stem in ["catalog","archive"]:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source/(stem+".glb")))
    s=bpy.context.scene
    if not 4<=sum(o.type=="MESH" for o in s.objects)<=24:raise ValueError("unexpected native clock geometry")
    s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.seed=7027;s.cycles.samples=48;s.cycles.use_denoising=False
    s.render.threads_mode="FIXED";s.render.threads=4
    s.render.resolution_x=540;s.render.resolution_y=540;s.render.resolution_percentage=100
    s.world=bpy.data.worlds.new("Dial review");s.world.use_nodes=True;bg=s.world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value=(.46,.49,.5,1);bg.inputs["Strength"].default_value=.35
    bpy.ops.mesh.primitive_plane_add(size=8,location=(0,.030,0),rotation=(1.57079632679,0,0))
    wall=bpy.data.materials.new("Presentation wall");wall.diffuse_color=(.21,.24,.24,1);bpy.context.object.data.materials.append(wall)
    for name,pt,size,energy in [("North window",(-.50,-.62,.77),.70,24),("Bounce",(.63,-.36,.09),.6,8)]:
        l=bpy.data.lights.new(name,"AREA");l.energy=energy;l.size=size
        o=bpy.data.objects.new(name,l);s.collection.objects.link(o);o.location=pt;o.rotation_euler=(-o.location).to_track_quat("-Z","Y").to_euler()
    cam=bpy.data.objects.new("Clock comparison",bpy.data.cameras.new("Lens"));s.collection.objects.link(cam);s.camera=cam;cam.data.type="ORTHO"
    s.render.image_settings.file_format="JPEG";s.render.image_settings.quality=94
    for view,loc in [("front",(.024,-1.04,.024)),("case",(.66,-1.0,.22))]:
        if view=="case" and stem!="archive":continue
        cam.location=loc;cam.rotation_euler=(-cam.location).to_track_quat("-Z","Y").to_euler()
        cam.data.ortho_scale=.46;s.render.filepath=str(out/(stem+"-"+view+".jpg"));bpy.ops.render.render(write_still=True)
