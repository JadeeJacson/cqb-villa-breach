"""Render native before/after hanging-plant exports with fixed CPU studio views."""
import sys
from pathlib import Path
import bpy
from mathutils import Vector

src,out=(Path(x).resolve() for x in sys.argv[sys.argv.index("--")+1:])
out.mkdir(parents=True,exist_ok=True)
for name in ("parent","current"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(src/(name+".glb")))
    s=bpy.context.scene
    assert len([o for o in s.objects if o.type=="MESH"])==35
    s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.samples=40;s.cycles.use_denoising=False;s.cycles.seed=7101
    s.render.threads_mode="FIXED";s.render.threads=4
    s.render.resolution_x=465;s.render.resolution_y=655;s.render.resolution_percentage=100
    s.world=bpy.data.worlds.new("Plant studio");s.world.use_nodes=True
    bg=s.world.node_tree.nodes["Background"];bg.inputs["Color"].default_value=(.20,.23,.21,1);bg.inputs["Strength"].default_value=.65
    target=Vector((0,0,-.39))
    for n,p,size,energy in [
        ("North window",(-.65,-.95,.2),.85,100),
        ("Soft side",(.8,-.3,-.18),.65,42),
        ("Rim",(.22,.82,.16),.7,72),
    ]:
        l=bpy.data.lights.new(n,"AREA");l.energy=energy;l.size=size
        o=bpy.data.objects.new(n,l);s.collection.objects.link(o);o.location=p
        o.rotation_euler=(target-o.location).to_track_quat("-Z","Y").to_euler()
    cam=bpy.data.objects.new("Plant lens",bpy.data.cameras.new("Lens"))
    s.collection.objects.link(cam);s.camera=cam;cam.data.type="ORTHO"
    s.render.image_settings.file_format="PNG"
    for view,eye,at,width in [
        ("full",(.34,-1.26,-.25),(0,0,-.455),1.10),
        ("detail",(.20,-.81,-.08),(0,0,-.32),.39),
    ]:
        cam.location=eye;cam.rotation_euler=(Vector(at)-cam.location).to_track_quat("-Z","Y").to_euler()
        cam.data.ortho_scale=width
        s.render.filepath=str(out/(name+"-"+view+".png"));bpy.ops.render.render(write_still=True)
