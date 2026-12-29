"""Matched photograph of actual native cloth hem at three view-distance states.
Camera stays close for diagnosis; distance was applied in the native controller.
"""
import bpy,sys
from pathlib import Path
from mathutils import Vector
root,out=map(lambda x:Path(x).resolve(),sys.argv[sys.argv.index("--")+1:])
out.mkdir(parents=True,exist_ok=True)
for name in ("near","half","far"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(root/(name+".glb")))
    s=bpy.context.scene
    s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.samples=48;s.cycles.use_denoising=False
    s.render.threads_mode="FIXED";s.render.threads=4
    s.render.resolution_x=660;s.render.resolution_y=560;s.render.resolution_percentage=100
    world=bpy.data.worlds.new("Native detail review");world.use_nodes=True;s.world=world
    world.node_tree.nodes["Background"].inputs["Color"].default_value=(.35,.37,.38,1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value=.45
    target=Vector((0,0,.27))
    bpy.ops.mesh.primitive_plane_add(size=7,location=(0,0,0));ob=bpy.context.object
    mat=bpy.data.materials.new("Neutral studio floor");mat.diffuse_color=(.22,.25,.24,1);ob.data.materials.append(mat)
    for label,pos,energy,size in [("Soft key",(-1.15,1.85,2.0),110,1.3),("Fill",(1.7,-1.0,1.6),65,1.4)]:
        light=bpy.data.lights.new(label,"AREA");light.energy=energy;light.size=size
        obj=bpy.data.objects.new(label,light);s.collection.objects.link(obj);obj.location=pos
        obj.rotation_euler=(target-obj.location).to_track_quat("-Z","Y").to_euler()
    cam=bpy.data.objects.new("Review lens",bpy.data.cameras.new("Lens"));s.collection.objects.link(cam);s.camera=cam
    cam.location=(1.0,1.15,.69);cam.rotation_euler=(target-cam.location).to_track_quat("-Z","Y").to_euler()
    cam.data.type="ORTHO";cam.data.ortho_scale=.94
    s.render.image_settings.file_format="JPEG";s.render.image_settings.quality=95
    s.render.filepath=str(out/(name+".jpg"));bpy.ops.render.render(write_still=True)
