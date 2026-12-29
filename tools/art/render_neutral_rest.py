"""Fixed studio views of CPU-skinned neutral V2 poses from the Godot art lab.

Only the visible neutral study figure is in the GLB; no held props.
"""
import sys
from pathlib import Path
import bpy
from mathutils import Vector

args=sys.argv[sys.argv.index("--")+1:]
if len(args) not in (2,3) or (len(args)==3 and args[2]!="hello"):
    raise SystemExit("blender -b --python render_neutral_rest.py -- glb-directory output-directory [hello]")
source,output=map(lambda p:Path(p).resolve(),args[:2])
greeting=len(args)==3
output.mkdir(exist_ok=True,parents=True)
views={
    "front":((1.1,5,2.1),(0,0,.93),2.13),
    "side":((4.8,.25,1.9),(0,0,.93),2.13),
}
poses=("neutral-rest","neutral-inhale")
if greeting:
    poses=("hello-rest","hello-left","hello-right")
    views={"front":((.35,5,1.95),(0,0,.94),2.05),
           "portrait":((.40,4,1.84),(.11,0,1.42),1.12)}
for pose in poses:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source/(pose+".glb")))
    if len([o for o in bpy.context.scene.objects if o.type=="MESH"])!=9:
        raise ValueError("Expected nine visible neutral figure mesh modules")
    scene=bpy.context.scene
    scene.render.engine="CYCLES"
    scene.cycles.device="CPU"
    scene.cycles.samples=48 if greeting else 64
    scene.cycles.seed=631
    scene.cycles.use_denoising=False
    scene.render.threads_mode="FIXED"
    scene.render.threads=4
    scene.render.resolution_x=468 if greeting else 420
    scene.render.resolution_y=520 if greeting else 620
    scene.render.resolution_percentage=100
    world=bpy.data.worlds.new("Neutral study studio")
    world.use_nodes=True
    world.node_tree.nodes["Background"].inputs["Color"].default_value=(.23,.27,.31,1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value=.4
    scene.world=world
    bpy.ops.mesh.primitive_plane_add(size=10,location=(0,0,-.001))
    floor=bpy.data.materials.new("Review floor")
    floor.diffuse_color=(.105,.13,.15,1)
    bpy.context.object.data.materials.append(floor)
    target=Vector((0,0,.95))
    for name,point,size,energy in [
        ("Key",(-2.8,3.3,3.8),2.0,490),
        ("Fill",(2.6,2.9,2.5),1.8,230),
        ("Rim",(1.1,-2.4,3.4),1.7,410),
    ]:
        light=bpy.data.lights.new(name,"AREA")
        light.energy=energy
        light.shape="DISK"
        light.size=size
        obj=bpy.data.objects.new(name,light)
        scene.collection.objects.link(obj)
        obj.location=point
        obj.rotation_euler=(target-obj.location).to_track_quat("-Z","Y").to_euler()
    camera=bpy.data.objects.new("Review camera",bpy.data.cameras.new("Lens"))
    scene.collection.objects.link(camera)
    scene.camera=camera
    camera.data.type="ORTHO"
    scene.render.image_settings.file_format="JPEG"
    scene.render.image_settings.quality=94
    for view,(eye,centre,scale) in views.items():
        camera.location=eye
        camera.rotation_euler=(Vector(centre)-camera.location).to_track_quat("-Z","Y").to_euler()
        camera.data.ortho_scale=scale
        scene.render.filepath=str(output/(pose+"-"+view+".jpg"))
        bpy.ops.render.render(write_still=True)
