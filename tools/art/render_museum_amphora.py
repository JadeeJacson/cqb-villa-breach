"""CPU review of the catalogue amphora's real Godot exports at two authored sizes."""
import sys
from pathlib import Path
import bpy
from mathutils import Vector

args=sys.argv[sys.argv.index("--")+1:]
if len(args)!=2:raise SystemExit("render_museum_amphora.py -- GLB_DIRECTORY IMAGE_DIRECTORY")
src,d=(Path(x).resolve() for x in args);d.mkdir(exist_ok=True,parents=True)
for stem,h in [('catalog',.58),('exhibit',.40)]:
    bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(src/(stem+'.glb')))
    s=bpy.context.scene
    if len([o for o in s.objects if o.type=='MESH']) not in (3,5): raise ValueError("unexpected urn drawing modules")
    s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.samples=64;s.cycles.seed=4205;s.cycles.use_denoising=False
    s.render.threads_mode="FIXED";s.render.threads=4
    s.render.resolution_x=570;s.render.resolution_y=660;s.render.resolution_percentage=100
    s.world=bpy.data.worlds.new("Ceramic study");s.world.use_nodes=True;bg=s.world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value=(.25,.26,.24,1);bg.inputs["Strength"].default_value=.39
    bpy.ops.mesh.primitive_plane_add(size=12,location=(0,0,-.0005))
    floor=bpy.data.materials.new("Review floor");floor.diffuse_color=(.17,.155,.13,1);bpy.context.object.data.materials.append(floor)
    target=Vector((0,0,h*.49))
    for name,pt,size,energy in [('Window',(-.68,.94,1.18),.70,36),('Bounce',(.88,.45,.58),.75,12),('Back',(.3,-.79,1.04),.55,24)]:
        l=bpy.data.lights.new(name,"AREA");l.energy=energy;l.size=size
        o=bpy.data.objects.new(name,l);s.collection.objects.link(o);o.location=pt;o.rotation_euler=(target-o.location).to_track_quat("-Z","Y").to_euler()
    cam=bpy.data.objects.new("Ceramic review lens",bpy.data.cameras.new("Lens"));s.collection.objects.link(cam);s.camera=cam;cam.data.type="ORTHO"
    s.render.image_settings.file_format="JPEG";s.render.image_settings.quality=94
    for view,eye,at,width in [('front',(.25,1.65,.76),(0,0,h*.49),h*1.17),('rim',(.36,.78,1.42),(0,0,h*.79),h*.70)]:
        if stem=='exhibit' and view=='rim':continue
        cam.location=eye;cam.rotation_euler=(Vector(at)-cam.location).to_track_quat("-Z","Y").to_euler()
        cam.data.ortho_scale=width;s.render.filepath=str(d/(stem+'-'+view+'.jpg'));bpy.ops.render.render(write_still=True)
