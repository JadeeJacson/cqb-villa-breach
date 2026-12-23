"""Matched close views at the four actual same-finish room-piece boundaries."""
from pathlib import Path
import sys
import bpy
from mathutils import Vector
src,out=map(lambda x:Path(x).resolve(),sys.argv[sys.argv.index("--")+1:])
out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(src/"floors.glb"))
s=bpy.context.scene
if len([o for o in s.objects if o.type=="MESH"])!=7:raise ValueError("seven actual floor pieces required")
s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.samples=36;s.cycles.seed=483;s.cycles.use_denoising=False
s.render.threads_mode="FIXED";s.render.threads=4
s.render.resolution_x=700;s.render.resolution_y=480;s.render.resolution_percentage=100
s.world=bpy.data.worlds.new("Fixed review ambient");s.world.use_nodes=True
s.world.node_tree.nodes["Background"].inputs["Color"].default_value=(.35,.36,.37,1)
s.world.node_tree.nodes["Background"].inputs["Strength"].default_value=.48
cam=bpy.data.objects.new("Review Camera",bpy.data.cameras.new("Lens"));s.collection.objects.link(cam);s.camera=cam
cam.data.type="ORTHO";cam.rotation_euler=(0,0,0);cam.data.ortho_scale=2.8
lamps=[]
for name,offset,power,shade,colour in [
    ("Window",(-2.5,-1.5,3.4),480,2.0,(1,.91,.78)),
    ("Fill",(1.5,1.9,3.0),240,1.8,(.85,.94,1)),
]:
    light=bpy.data.lights.new(name,"AREA");light.energy=power;light.size=shade;light.color=colour
    obj=bpy.data.objects.new(name,light);s.collection.objects.link(obj);lamps.append((obj,Vector(offset)))
s.render.image_settings.file_format="JPEG";s.render.image_settings.quality=95
for name,x,y,z in [("oak",0,0,.5),("entry",0,0,6.5),("gallery",6,0,6),("upper",6,3.4,-3.9)]:
    # Native glTF up-Y maps to Blender up-Z, native Z maps to Blender -Y.
    target=Vector((x,-z,y))
    cam.location=target+Vector((0,0,5))
    for obj,offset in lamps:
        obj.location=target+offset;obj.rotation_euler=(target-obj.location).to_track_quat("-Z","Y").to_euler()
    # Select only the actual adjacent pieces so unrelated upper floors do not
    # obstruct the lower-floor top-view comparison. Do not alter their assets.
    keep={
        "oak":{"FloorLiving","FloorDining"},"entry":{"FloorEntry","FloorGallery"},
        "gallery":{"FloorGallery","FloorLower"},"upper":{"FloorUpperGallery","FloorUpper"}
    }[name]
    for ob in s.objects:
        if ob.type=="MESH":ob.hide_render=ob.name.split("__")[-1] not in keep
    if sum(ob.type=="MESH" and not ob.hide_render for ob in s.objects)!=2:raise ValueError("missing actual named adjacent pieces "+name)
    s.render.filepath=str(out/(name+".jpg"));bpy.ops.render.render(write_still=True)
