"""CPU review, using the exported gallery figure, its actual perspective camera and viewport size.
This is not a Godot screenshot: Cycles supplies the presentation lighting here.
"""
import json,math,sys
from pathlib import Path
import bpy
from mathutils import Matrix,Vector

args=sys.argv[sys.argv.index("--")+1:]
if len(args)!=2:raise SystemExit("render_portrait_exhibit.py -- /absolute/native-proof /absolute/figure.jpg")
source=Path(args[0]);dest=Path(args[1]);camera=json.loads((source/"ui.json").read_bytes())["greeting"]["camera"]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str((source/"gallery-wave.glb").resolve()))
scene=bpy.context.scene
if len([obj for obj in scene.objects if obj.type=="MESH"])!=9:
    raise ValueError("expected the nine visible, neutral pose parts")
scene.render.engine="CYCLES";scene.cycles.device="CPU";scene.cycles.samples=72;scene.cycles.seed=311
scene.cycles.use_denoising=False;scene.render.threads_mode="FIXED";scene.render.threads=4
scene.render.resolution_percentage=100;scene.render.resolution_x=1280;scene.render.resolution_y=720
scene.world=bpy.data.worlds.new("Gallery review");scene.world.use_nodes=True
bg=scene.world.node_tree.nodes["Background"];bg.inputs["Color"].default_value=(.16,.18,.19,1);bg.inputs["Strength"].default_value=.38
bpy.ops.mesh.primitive_plane_add(size=150,location=(0,0,-.004))
floor=bpy.data.materials.new("Studio floor");floor.diffuse_color=(.075,.086,.09,1);bpy.context.object.data.materials.append(floor)
def conv(x):return Vector((x[0],-x[2],x[1]))
cam=bpy.data.objects.new("Native exhibit camera",bpy.data.cameras.new("Gallery lens"));scene.collection.objects.link(cam)
cam.location=conv(camera["position"]);axes=[conv(axis) for axis in camera["basis"]]
cam.rotation_euler=Matrix(axes).transposed().to_euler();cam.data.type="PERSP";cam.data.sensor_fit="VERTICAL"
cam.data.sensor_height=24;cam.data.lens=12/math.tan(math.radians(camera["fov"])/2);scene.camera=cam
for label,loc,size,energy in [("Warm window",(-2.,3.7,3.7),3.0,510),("Soft fill",(2.4,3.3,2.2),2.4,230),("Back",(1.4,-2.2,3.6),1.8,400)]:
    light=bpy.data.lights.new(label,"AREA");light.energy=energy;light.size=size
    ob=bpy.data.objects.new(label,light);scene.collection.objects.link(ob);ob.location=loc
    ob.rotation_euler=(Vector((0,0,1.02))-ob.location).to_track_quat("-Z","Y").to_euler()
dest.parent.mkdir(parents=True,exist_ok=True);scene.render.image_settings.file_format="JPEG";scene.render.image_settings.quality=93
scene.render.filepath=str(dest.resolve());bpy.ops.render.render(write_still=True)
