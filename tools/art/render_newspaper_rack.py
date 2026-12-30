"""CPU review of the Godot-exported newspaper rack and authored paper poses."""
import sys
from pathlib import Path
import bpy
from mathutils import Vector

src, dst = (Path(x).resolve() for x in sys.argv[sys.argv.index("--") + 1:])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(src))
s = bpy.context.scene
assert len([o for o in s.objects if o.type == "MESH"]) == 15
s.render.engine = "CYCLES"
s.cycles.device = "CPU"
s.cycles.samples = 40
s.cycles.use_denoising = False
s.render.threads_mode = "FIXED"
s.render.threads = 4
s.render.resolution_x = 700
s.render.resolution_y = 780
s.render.resolution_percentage = 100
s.world = bpy.data.worlds.new("Muted studio")
s.world.use_nodes=True
bg=s.world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value=(.22,.24,.26,1)
bg.inputs["Strength"].default_value=.69
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.001))
m=bpy.data.materials.new("Warm gray review floor")
m.diffuse_color=(.21,.23,.24,1)
bpy.context.object.data.materials.append(m)
target=Vector((0,-.015,.67))
for name,p,size,energy in [
    ("Large window",(-2.4,-3.0,3.3),3.0,360),
    ("Fill",(2.4,-1.8,2.0),2.4,120),
    ("Rim",(.7,2.4,2.7),2.0,230),
]:
    l=bpy.data.lights.new(name,"AREA");l.energy=energy;l.size=size
    o=bpy.data.objects.new(name,l);s.collection.objects.link(o)
    o.location=p;o.rotation_euler=(target-o.location).to_track_quat("-Z","Y").to_euler()
cam=bpy.data.objects.new("Review camera",bpy.data.cameras.new("Review lens"))
s.collection.objects.link(cam);s.camera=cam
cam.location=(1.55,-3.6,2.8);cam.rotation_euler=(target-cam.location).to_track_quat("-Z","Y").to_euler()
cam.data.type="ORTHO";cam.data.ortho_scale=1.68
s.render.image_settings.file_format="JPEG";s.render.image_settings.quality=90
s.render.filepath=str(dst)
bpy.ops.render.render(write_still=True)
