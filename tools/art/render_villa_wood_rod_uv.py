"""Matched detail views of two actual Godot-exported production chair models."""
import sys
from pathlib import Path
import bpy
from mathutils import Vector
args=sys.argv[sys.argv.index("--")+1:]
source,output=map(lambda x:Path(x).resolve(),args[:2])
selected=set(args[2:]) or {"armchair","dining_chair"}
output.mkdir(exist_ok=True,parents=True)
views={
 "armchair":((1.13,1.42,.69),(0,0,.35),1.03,1.0),
 "dining_chair":((1.05,1.46,.60),(0,-.05,.39),.92,1.0),
}
for name,(eye,target,scale,ls) in views.items():
    if name not in selected:continue
    for diagnostic in (False,True):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=str(source/(name+".glb")))
        scene=bpy.context.scene
        assert any(o.type=="MESH" for o in scene.objects)
        if diagnostic:
            checker=bpy.data.materials.new("UV measurement grid only")
            checker.use_nodes=True
            nodes=checker.node_tree.nodes;links=checker.node_tree.links
            coords=nodes.new("ShaderNodeTexCoord");pat=nodes.new("ShaderNodeTexChecker")
            pat.inputs["Color1"].default_value=(.05,.13,.20,1)
            pat.inputs["Color2"].default_value=(.80,.72,.53,1)
            pat.inputs["Scale"].default_value=32
            shade=nodes.get("Principled BSDF");shade.inputs["Roughness"].default_value=.72
            links.new(coords.outputs["UV"],pat.inputs["Vector"]);links.new(pat.outputs["Color"],shade.inputs["Base Color"])
            count=0
            for ob in scene.objects:
                if ob.type=="MESH" and "VL_Walnut" in ob.name:
                    for slot in ob.material_slots:slot.material=checker
                    count+=1
            assert count==1
        scene.render.engine="CYCLES";scene.cycles.device="CPU";scene.cycles.samples=40
        scene.cycles.use_denoising=False;scene.cycles.seed=723
        scene.render.threads_mode="FIXED";scene.render.threads=4
        scene.render.resolution_x=720;scene.render.resolution_y=590;scene.render.resolution_percentage=100
        world=bpy.data.worlds.new("Review world");world.use_nodes=True
        world.node_tree.nodes["Background"].inputs["Color"].default_value=(.31,.34,.38,1)
        world.node_tree.nodes["Background"].inputs["Strength"].default_value=.6;scene.world=world
        bpy.ops.mesh.primitive_plane_add(size=8,location=(0,0,-.002))
        floor=bpy.data.materials.new("Backdrop");floor.diffuse_color=(.15,.16,.17,1)
        bpy.context.object.data.materials.append(floor)
        at=Vector(target)
        def aim(obj):obj.rotation_euler=(at-obj.location).to_track_quat("-Z","Y").to_euler()
        cam=bpy.data.objects.new("Matched camera",bpy.data.cameras.new("Orthographic"))
        scene.collection.objects.link(cam);scene.camera=cam;cam.location=eye;cam.data.type="ORTHO";cam.data.ortho_scale=scale;aim(cam)
        for label,offset,size,power in [
            ("Key",(-.8,1.2,1.0),1.15,180),
            ("Fill",(1.25,.55,.25),.9,115),
            ("Rim",(.5,-1.1,.95),.9,165),
        ]:
            light=bpy.data.lights.new(label,"AREA");light.energy=power*ls**2;light.shape="DISK";light.size=size*ls
            ob=bpy.data.objects.new(label,light);scene.collection.objects.link(ob);ob.location=at+Vector(offset)*ls;aim(ob)
        scene.render.image_settings.file_format="JPEG";scene.render.image_settings.quality=93
        suffix="-grid" if diagnostic else "-walnut"
        scene.render.filepath=str(output/(name+suffix+".jpg"));bpy.ops.render.render(write_still=True)
