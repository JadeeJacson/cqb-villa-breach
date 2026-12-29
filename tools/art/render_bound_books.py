"""Fixed CPU review of native book art exports, not a game screenshot."""
import sys
from pathlib import Path
import bpy
from mathutils import Vector

src, dst = (Path(x).resolve() for x in sys.argv[sys.argv.index("--") + 1:])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(src))
scene = bpy.context.scene
assert len([o for o in scene.objects if o.type == "MESH"]) == 18
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 64
scene.cycles.use_denoising = False
scene.render.threads_mode = "FIXED"
scene.render.threads = 4
scene.render.resolution_x = 950
scene.render.resolution_y = 640
scene.render.resolution_percentage = 100
scene.world = bpy.data.worlds.new("Book study")
scene.world.use_nodes = True
bg = scene.world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (.22,.26,.24,1)
bg.inputs["Strength"].default_value = .62
bpy.ops.mesh.primitive_plane_add(size=12, location=(0,0,-.0002))
mat=bpy.data.materials.new("Linen-toned background")
mat.diffuse_color=(.25,.225,.19,1)
bpy.context.object.data.materials.append(mat)
target=Vector((-.015,0,.13))
for name,p,size,energy in [
    ("North window",(-.42,-.48,.63),.56,24),
    ("Soft fill",(.47,-.33,.42),.5,8),
    ("Warm rim",(.1,.48,.52),.4,14),
]:
    light=bpy.data.lights.new(name,"AREA");light.energy=energy;light.size=size
    obj=bpy.data.objects.new(name,light);scene.collection.objects.link(obj)
    obj.location=p;obj.rotation_euler=(target-obj.location).to_track_quat("-Z","Y").to_euler()
camera=bpy.data.objects.new("Book still life",bpy.data.cameras.new("Lens"))
scene.collection.objects.link(camera);scene.camera=camera
camera.location=(.35,-1.02,.58)
camera.rotation_euler=(target-camera.location).to_track_quat("-Z","Y").to_euler()
camera.data.type="ORTHO";camera.data.ortho_scale=.76
scene.render.image_settings.file_format="JPEG";scene.render.image_settings.quality=90
scene.render.filepath=str(dst)
bpy.ops.render.render(write_still=True)
