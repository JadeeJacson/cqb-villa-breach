"""Fixed before/after lotus jar details, using the actual Godot GLBs and Blender CPU."""
import sys
from pathlib import Path
import bpy
from mathutils import Vector

if "--" not in sys.argv:raise SystemExit("blender -b --python render_courtyard_lotus.py -- GLB_DIR IMAGE_DIR")
source,out=(Path(p).resolve() for p in sys.argv[sys.argv.index("--")+1:])
out.mkdir(parents=True,exist_ok=True)
# Native catalogue coordinates convert to +Z up in Blender. Two orthographic
# views, a whole-vessel view and a higher detail view looking into the bowl.
views={"vessel":("lotus",(.95,1.28,.92),(0,0,.43),1.27),
       "blossom":("lotus",(-.38,.50,.77),(-.025,.020,.777),.65)}
for name,(asset,offset,center,width) in views.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source/(asset+".glb")))
    s=bpy.context.scene;target=Vector(center)
    # Studio-floor shadow reference only, not part of either shipped asset.
    bpy.ops.mesh.primitive_plane_add(size=8,location=(0,0,-.001))
    floor=bpy.data.materials.new("Studio floor");floor.diffuse_color=(.12,.15,.15,1)
    bpy.context.object.data.materials.append(floor)
    def aim(o):o.rotation_euler=(target-o.location).to_track_quat("-Z","Y").to_euler()
    camera=bpy.data.objects.new("Proof camera",bpy.data.cameras.new("Lens"))
    s.collection.objects.link(camera);s.camera=camera;camera.location=target+Vector(offset)
    camera.data.type="ORTHO";camera.data.ortho_scale=width;aim(camera)
    s.world=bpy.data.worlds.new("Studio");s.world.use_nodes=True
    bg=s.world.node_tree.nodes.get("Background");bg.inputs["Color"].default_value=(.28,.32,.36,1);bg.inputs["Strength"].default_value=.35
    for pname,direction,size,power in [("Window",(-.65,.7,1),.65,56),("Bounce",(.8,.9,.25),.72,27),("Top",(-.3,-.4,1.1),.62,38)]:
        light=bpy.data.lights.new(pname,"AREA");light.energy=power;light.shape="DISK";light.size=size
        ob=bpy.data.objects.new(pname,light);s.collection.objects.link(ob);ob.location=target+Vector(direction);aim(ob)
    s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.samples=56;s.cycles.seed=713;s.cycles.use_denoising=False
    s.render.threads_mode="FIXED";s.render.threads=4
    s.render.resolution_x=640;s.render.resolution_y=520;s.render.resolution_percentage=100
    s.render.image_settings.file_format="JPEG";s.render.image_settings.quality=94
    s.render.filepath=str(out/(name+".jpg"));bpy.ops.render.render(write_still=True)
