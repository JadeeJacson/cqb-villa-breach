"""Render actual Godot-exported Villa furniture in fixed close-up studio views."""
import sys
from pathlib import Path
import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--")+1:]
if len(args) not in (2,3) or (len(args)==3 and args[2]!="diagnostic"):
    raise SystemExit("blender -b --python render_villa_lathe_uv.py -- glb-directory jpg-directory [diagnostic]")
source,output=map(lambda p:Path(p).resolve(),args[:2])
diagnostic=len(args)==3
output.mkdir(exist_ok=True,parents=True)
views={
    "coffee_table": ((2.0,-3.0,.66),(0,0,.19),1.85,1.0),
    "side_table": ((1.0,-1.2,1.35),(0,0,.32),.85,.45),
    "floor_lamp": ((1.25,-.3,1.87),(0,0,1.79),.63,.42),
}
for name,(eye,centre,scale,ls) in views.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source/(name+".glb")))
    if not any(o.type=="MESH" for o in bpy.context.scene.objects):
        raise ValueError(f"{name}: no imported native meshes")
    scene=bpy.context.scene
    if diagnostic:
        # An explicit UV checker is a measurement aid, never a game material.
        targets={"coffee_table__VL_Walnut","side_table__VL_Walnut",
                 "side_table__VL_Stone","floor_lamp__VL_FabricOat"}
        checker=bpy.data.materials.new("UV interpolation diagnostic ONLY")
        checker.use_nodes=True
        nodes=checker.node_tree.nodes
        links=checker.node_tree.links
        coordinates=nodes.new("ShaderNodeTexCoord")
        pattern=nodes.new("ShaderNodeTexChecker")
        pattern.inputs["Color1"].default_value=(.07,.18,.25,1)
        pattern.inputs["Color2"].default_value=(.80,.79,.63,1)
        pattern.inputs["Scale"].default_value=16
        shader=nodes.get("Principled BSDF")
        shader.inputs["Roughness"].default_value=.78
        links.new(coordinates.outputs["UV"],pattern.inputs["Vector"])
        links.new(pattern.outputs["Color"],shader.inputs["Base Color"])
        for obj in scene.objects:
            if obj.type=="MESH" and obj.name in targets:
                for i in range(len(obj.material_slots)):
                    obj.material_slots[i].material=checker
    scene.render.engine="CYCLES"
    scene.cycles.device="CPU"
    scene.cycles.samples=64
    scene.cycles.seed=631
    scene.cycles.use_denoising=False
    scene.render.threads_mode="FIXED"
    scene.render.threads=4
    scene.render.resolution_x=500
    scene.render.resolution_y=440
    scene.render.resolution_percentage=100
    world=bpy.data.worlds.new("Review world")
    world.use_nodes=True
    world.node_tree.nodes["Background"].inputs["Color"].default_value=(.30,.32,.35,1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value=.5
    scene.world=world
    bpy.ops.mesh.primitive_plane_add(size=8,location=(0,0,-.00005))
    floor=bpy.data.materials.new("Studio floor")
    floor.diffuse_color=(.10,.11,.12,1)
    bpy.context.object.data.materials.append(floor)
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
    for label,offset,size,energy in [
        ("Key",(-1.3,-1.5,2.2),1.5,260),
        ("Fill",(1.5,-1.0,1.25),.9,95),
        ("Rim",(.6,1.3,1.8),1.1,220),
    ]:
        light=bpy.data.lights.new(label,"AREA")
        light.energy=energy*ls*ls
        light.shape="DISK"
        light.size=size*ls
        obj=bpy.data.objects.new(label,light)
        scene.collection.objects.link(obj)
        obj.location=target+Vector(offset)*ls
        aim(obj)
    scene.render.image_settings.file_format="JPEG"
    scene.render.image_settings.quality=94
    scene.render.filepath=str(output/(name+".jpg"))
    bpy.ops.render.render(write_still=True)
