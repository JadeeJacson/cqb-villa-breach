"""Fixed studio photographs of the actual Villa foliage exported by Godot."""
import sys
from pathlib import Path
import bpy
from mathutils import Vector

args=sys.argv[sys.argv.index("--")+1:]
if len(args)!=2:
    raise SystemExit("blender -b --python render_villa_leaf_finish.py -- glb-directory jpg-directory")
source,output=map(lambda p:Path(p).resolve(),args)
output.mkdir(exist_ok=True,parents=True)
views={
    "full_plant":("plant_large",(2.4,-3.4,2.5),(0,0,1.19),2.65,1.15),
    "plant_detail":("plant_large",(1.5,-1.8,2.0),(.08,0,1.66),.67,.37),
    "table_sprigs":("dining_props",(.42,-.55,.68),(0,0,.52),.36,.18),
}
for title,(asset,eye,centre,scale,ls) in views.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source/(asset+".glb")))
    if not any(obj.type=="MESH" for obj in bpy.context.scene.objects):
        raise ValueError("No actual imported foliage")
    scene=bpy.context.scene
    scene.render.engine="CYCLES"
    scene.cycles.device="CPU"
    scene.cycles.samples=64
    scene.cycles.seed=631
    scene.cycles.use_denoising=False
    scene.render.threads_mode="FIXED"
    scene.render.threads=4
    scene.render.resolution_x=560
    scene.render.resolution_y=560
    scene.render.resolution_percentage=100
    world=bpy.data.worlds.new("Studio")
    world.use_nodes=True
    world.node_tree.nodes["Background"].inputs["Color"].default_value=(.32,.35,.39,1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value=.35
    scene.world=world
    bpy.ops.mesh.primitive_plane_add(size=8,location=(0,0,-.00005))
    mat=bpy.data.materials.new("Studio floor")
    mat.diffuse_color=(.10,.12,.13,1)
    bpy.context.object.data.materials.append(mat)
    target=Vector(centre)
    def aim(obj):
        obj.rotation_euler=(target-obj.location).to_track_quat("-Z","Y").to_euler()
    camera=bpy.data.objects.new("Fixed review camera",bpy.data.cameras.new("Lens"))
    scene.collection.objects.link(camera)
    scene.camera=camera
    camera.location=eye
    camera.data.type="ORTHO"
    camera.data.ortho_scale=scale
    aim(camera)
    for name,offset,size,energy in [
        ("Key",(-1.3,-1.7,2.0),1.2,180),
        ("Fill",(1.6,-1.0,.8),1.0,70),
        ("Rim",(.3,1.6,1.6),1.4,150),
    ]:
        light=bpy.data.lights.new(name,"AREA")
        light.energy=energy*ls*ls
        light.shape="DISK"
        light.size=size*ls
        obj=bpy.data.objects.new(name,light)
        scene.collection.objects.link(obj)
        obj.location=target+Vector(offset)*ls
        aim(obj)
    scene.render.image_settings.file_format="JPEG"
    scene.render.image_settings.quality=94
    scene.render.filepath=str(output/(title+".jpg"))
    bpy.ops.render.render(write_still=True)
