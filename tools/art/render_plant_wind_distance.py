"""Same close review camera on actual broadleaf GLBs; wind sampled in Godot."""
from pathlib import Path
import bpy,sys
from mathutils import Vector
src,out=map(lambda x:Path(x).resolve(),sys.argv[sys.argv.index("--")+1:]);out.mkdir(parents=True,exist_ok=True)
for name in ("near","half","far"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(src/(name+".glb")))
    s=bpy.context.scene
    s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.samples=36;s.cycles.use_denoising=False
    s.render.threads_mode="FIXED";s.render.threads=4;s.render.resolution_x=450;s.render.resolution_y=540;s.render.resolution_percentage=100
    w=bpy.data.worlds.new("Review ambient");w.use_nodes=True;s.world=w
    w.node_tree.nodes["Background"].inputs["Color"].default_value=(.34,.38,.37,1)
    w.node_tree.nodes["Background"].inputs["Strength"].default_value=.5
    bpy.ops.mesh.primitive_plane_add(size=8,location=(0,0,-.002))
    m=bpy.data.materials.new("Neutral studio floor");m.diffuse_color=(.23,.25,.24,1);bpy.context.object.data.materials.append(m)
    target=Vector((0,0,.48))
    for label,power,size,pos in [("Key",75,.85,(-.9,1.2,1.5)),("Fill",38,1.1,(1.1,.7,1.25))]:
        light=bpy.data.lights.new(label,"AREA");light.energy=power;light.size=size
        o=bpy.data.objects.new(label,light);s.collection.objects.link(o);o.location=pos
        o.rotation_euler=(target-o.location).to_track_quat("-Z","Y").to_euler()
    cam=bpy.data.objects.new("Near review camera",bpy.data.cameras.new("Lens"));s.collection.objects.link(cam);s.camera=cam
    cam.location=(.85,1.75,.87);cam.rotation_euler=(target-cam.location).to_track_quat("-Z","Y").to_euler()
    cam.data.type="ORTHO";cam.data.ortho_scale=1.12
    s.render.image_settings.file_format="JPEG";s.render.image_settings.quality=94
    s.render.filepath=str(out/(name+".jpg"));bpy.ops.render.render(write_still=True)
