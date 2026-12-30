"""Fixed before/after book details, using the actual Godot GLBs and Blender CPU."""
import sys
from pathlib import Path
import bpy
from mathutils import Vector

if "--" not in sys.argv:raise SystemExit("blender -b --python render_villa_books.py -- GLB_DIR IMAGE_DIR")
source,out=(Path(p).resolve() for p in sys.argv[sys.argv.index("--")+1:])
out.mkdir(parents=True,exist_ok=True)
# glTF imports with north (-Z) facing Blender +Y; all cameras see the spines.
views={"shelf":("bookcase",(-.18,1.65,.36),(-.16,.07,1.37),.59),
       "sideboard":("sideboard",(.67,1.50,.49),(.665,-.02,1.20),.58)}
for name,(asset,offset,center,width) in views.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source/(asset+".glb")))
    s=bpy.context.scene;target=Vector(center)
    for o in s.objects:
        if o.type=="MESH" and "Book" in o.name:
            print("RENDER_BOOK",name,o.name)
    def aim(o):o.rotation_euler=(target-o.location).to_track_quat("-Z","Y").to_euler()
    camera=bpy.data.objects.new("Proof camera",bpy.data.cameras.new("Lens"))
    s.collection.objects.link(camera);s.camera=camera;camera.location=target+Vector(offset)
    camera.data.type="ORTHO";camera.data.ortho_scale=width;aim(camera)
    s.world=bpy.data.worlds.new("Studio");s.world.use_nodes=True
    bg=s.world.node_tree.nodes.get("Background");bg.inputs["Color"].default_value=(.28,.32,.36,1);bg.inputs["Strength"].default_value=.35
    for pname,direction,size,power in [("Window",(-.65,.7,1),.65,56),("Bounce",(.8,.9,.25),.72,27),("Top",(-.3,-.4,1.1),.62,38)]:
        light=bpy.data.lights.new(pname,"AREA");light.energy=power;light.shape="DISK";light.size=size
        ob=bpy.data.objects.new(pname,light);s.collection.objects.link(ob);ob.location=target+Vector(direction);aim(ob)
    s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.samples=40;s.cycles.seed=713;s.cycles.use_denoising=False
    s.render.threads_mode="FIXED";s.render.threads=4
    s.render.resolution_x=720;s.render.resolution_y=466;s.render.resolution_percentage=100
    s.render.image_settings.file_format="JPEG";s.render.image_settings.quality=94
    s.render.filepath=str(out/(name+".jpg"));bpy.ops.render.render(write_still=True)
