"""Same cameras and lights on the actual skinned rest and greeting GLBs."""
from pathlib import Path
import sys
import bpy
from mathutils import Vector
src,out=map(lambda x:Path(x).resolve(),sys.argv[sys.argv.index("--")+1:])
out.mkdir(parents=True,exist_ok=True)
for pose in ("rest","open"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(src/(pose+".glb")))
    s=bpy.context.scene
    s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.samples=48;s.cycles.use_denoising=False
    s.render.threads_mode="FIXED";s.render.threads=4
    s.render.resolution_x=660;s.render.resolution_y=520;s.render.resolution_percentage=100
    world=bpy.data.worlds.new("Soft studio");world.use_nodes=True;s.world=world
    world.node_tree.nodes["Background"].inputs["Color"].default_value=(.45,.47,.50,1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value=.6
    if pose=="rest":focus=Vector((-.315,0,.81))
    else:focus=Vector((.454,.141,1.705))
    for name,offset,power,size in [("Key",(-.585,.9,.69),48,.7),("Fill",(-.085,-.9,.34),28,.8)]:
        light=bpy.data.lights.new(name,"AREA");light.energy=power;light.size=size
        obj=bpy.data.objects.new(name,light);s.collection.objects.link(obj)
        obj.location=focus+Vector(offset);obj.rotation_euler=(focus-obj.location).to_track_quat("-Z","Y").to_euler()
    cam=bpy.data.objects.new("Camera",bpy.data.cameras.new("Lens"));s.collection.objects.link(cam);s.camera=cam
    cam.data.type="ORTHO";cam.data.ortho_scale=.33 if pose=="rest" else .42
    s.render.image_settings.file_format="JPEG";s.render.image_settings.quality=95
    views=[("outer",(-.685,1.0,.19)),("side",(-.885,-.35,.09))] if pose=="rest" else [("hello",(.2,1.4,.16))]
    for name,offset in views:
        cam.location=focus+Vector(offset)
        cam.rotation_euler=(focus-cam.location).to_track_quat("-Z","Y").to_euler()
        s.render.filepath=str(out/(name+".jpg"));bpy.ops.render.render(write_still=True)
