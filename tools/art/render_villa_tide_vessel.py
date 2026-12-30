"""CPU comparison using the Godot-exported production console mesh, exactly."""
import sys
from pathlib import Path
import bpy
from mathutils import Vector

if len(sys.argv[sys.argv.index("--")+1:])!=2:
    raise SystemExit("render_villa_tide_vessel.py -- EXPORT_DIRECTORY IMAGE_DIRECTORY")
source,out=map(lambda x:Path(x).resolve(),sys.argv[sys.argv.index("--")+1:])
out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(source/"gallery_console.glb"))
actual=[obj for obj in bpy.context.scene.objects if obj.type=="MESH"]
if len(actual)!=9:
    raise ValueError(f"Expected nine production pieces, got {len(actual)}")

s=bpy.context.scene
s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.samples=48;s.cycles.seed=748
s.cycles.use_denoising=False;s.render.threads_mode="FIXED";s.render.threads=4
s.world=bpy.data.worlds.new("Soft ambient");s.world.use_nodes=True
bg=s.world.node_tree.nodes["Background"];bg.inputs["Color"].default_value=(.39,.43,.48,1);bg.inputs["Strength"].default_value=.38
# Plain studio floor and wall are the same context in both renders.
def block(name,loc,scale,color):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc)
    ob=bpy.context.object;ob.name=name;ob.scale=scale
    material=bpy.data.materials.new(name);material.diffuse_color=(*color,1)
    ob.data.materials.append(material)
block("Studio floor",(0,0,-.026),(200,200,.05),(.28,.31,.30))
block("Studio wall",(0,-.48,2),(200,.05,4),(.23,.25,.24))
focus=Vector((.04,0,1.07))
for name,pos,power,size,col in [
    ("Large warm window",(-1.3,1.5,2.9),155,1.65,(1,.87,.70)),
    ("Cool soft bounce",(1.7,1.8,1.9),106,1.2,(.74,.85,1)),
    ("Soft top strip",(.25,-.12,2.55),46,.70,(1,1,.95)),
]:
    light=bpy.data.lights.new(name,"AREA");light.energy=power;light.size=size;light.color=col
    obj=bpy.data.objects.new(name,light);s.collection.objects.link(obj);obj.location=pos
    obj.rotation_euler=(focus-obj.location).to_track_quat("-Z","Y").to_euler()
cam=bpy.data.objects.new("Comparison camera",bpy.data.cameras.new("Lens"));s.collection.objects.link(cam);s.camera=cam
cam.data.type="ORTHO"
s.render.image_settings.file_format="JPEG";s.render.image_settings.quality=94
s.view_settings.view_transform="AgX"
for name,position,target,scale,res in [
    ("console",(1.06,3.1,2.04),(0,0,.73),3.2,(900,520)),
    ("detail",(.35,1.32,1.98),(.04,0,1.095),.49,(860,620)),
]:
    cam.location=position
    cam.rotation_euler=(Vector(target)-cam.location).to_track_quat("-Z","Y").to_euler()
    cam.data.ortho_scale=scale
    s.render.resolution_x,s.render.resolution_y=res;s.render.resolution_percentage=100
    s.render.filepath=str(out/(name+".jpg"));bpy.ops.render.render(write_still=True)
