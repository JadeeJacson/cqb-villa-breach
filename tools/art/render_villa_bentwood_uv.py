"""Matched review photographs of the actual native Godot chair GLB."""
import sys
from pathlib import Path
import bpy
from mathutils import Vector
args=sys.argv[sys.argv.index("--")+1:]
source,output=map(Path,args[:2])
selected=set(args[2:]) or {"walnut","rim","edge"}
source=source.resolve();output=output.resolve();output.mkdir(exist_ok=True,parents=True)
for label,eye,target,scale,diagnostic in [
    ("walnut",(-.9,1.35,1.14),(0,-.08,.60),1.06,False),
    ("rim",(1.0,-1.25,1.08),(0,-.31,.75),.69,True),
    ("edge",(.62,-.82,1.44),(.13,-.31,.85),.32,True),
]:
    if label not in selected:continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source/"chair.glb"))
    scene=bpy.context.scene
    assert len([o for o in scene.objects if o.type=="MESH"])==3
    if diagnostic:
        # A strictly offline explanatory texture, not a game material.
        checker=bpy.data.materials.new("UV diagnostic only")
        checker.use_nodes=True
        nodes=checker.node_tree.nodes;links=checker.node_tree.links
        coords=nodes.new("ShaderNodeTexCoord");pat=nodes.new("ShaderNodeTexChecker")
        pat.inputs["Color1"].default_value=(.04,.10,.17,1)
        pat.inputs["Color2"].default_value=(.78,.68,.42,1)
        pat.inputs["Scale"].default_value=32
        shader=nodes.get("Principled BSDF");shader.inputs["Roughness"].default_value=.7
        links.new(coords.outputs["UV"],pat.inputs["Vector"]);links.new(pat.outputs["Color"],shader.inputs["Base Color"])
        count=0
        for ob in scene.objects:
            if ob.type=="MESH" and "VL_Walnut" in ob.name:
                for slot in ob.material_slots:slot.material=checker
                count+=1
        assert count==1
    scene.render.engine="CYCLES";scene.cycles.device="CPU";scene.cycles.samples=48
    scene.cycles.use_denoising=False;scene.cycles.seed=619
    scene.render.threads_mode="FIXED";scene.render.threads=4
    scene.render.resolution_x=760;scene.render.resolution_y=610;scene.render.resolution_percentage=100
    world=bpy.data.worlds.new("Review world");world.use_nodes=True
    world.node_tree.nodes["Background"].inputs["Color"].default_value=(.29,.33,.38,1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value=.6;scene.world=world
    bpy.ops.mesh.primitive_plane_add(size=8,location=(0,0,-.002))
    floor=bpy.data.materials.new("Review backdrop");floor.diffuse_color=(.13,.15,.17,1)
    bpy.context.object.data.materials.append(floor)
    at=Vector(target)
    def aim(obj):obj.rotation_euler=(at-obj.location).to_track_quat("-Z","Y").to_euler()
    cam=bpy.data.objects.new("Matched camera",bpy.data.cameras.new("Orthographic"))
    scene.collection.objects.link(cam);scene.camera=cam;cam.location=eye;cam.data.type="ORTHO";cam.data.ortho_scale=scale;aim(cam)
    for name,offset,size,power in [
        ("Key",(-.85,1.15,1.35),1.1,170),
        ("Fill",(1.3,.55,.55),.9,95),
        ("Rim",(.65,-1.1,.85),1.0,205),
    ]:
        light=bpy.data.lights.new(name,"AREA");light.energy=power;light.shape="DISK";light.size=size
        ob=bpy.data.objects.new(name,light);scene.collection.objects.link(ob);ob.location=at+Vector(offset);aim(ob)
    scene.render.image_settings.file_format="JPEG";scene.render.image_settings.quality=94
    scene.render.filepath=str(output/(label+".jpg"));bpy.ops.render.render(write_still=True)
