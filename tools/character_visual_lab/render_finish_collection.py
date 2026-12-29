"""Render four independent art specimens together on a neutral photography stage.
This is not a level or game scene. The ceiling cassette is upright as a material sample.
"""
import argparse,math,sys
from pathlib import Path
import bpy
from mathutils import Vector

parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("--assets",type=Path,required=True)
parser.add_argument("--format",choices=("glb","gltf"),required=True)
parser.add_argument("--quality",choices=("high","low"),required=True)
parser.add_argument("--output",type=Path,required=True)
args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
def specimen(key,x,y,angle=0):
    existing=set(scene.objects)
    file=args.assets/(key+"-"+args.quality+"."+args.format)
    bpy.ops.import_scene.gltf(filepath=str(file.resolve()))
    objects=[obj for obj in scene.objects if obj not in existing]
    meshes=[obj for obj in objects if obj.type=="MESH"]
    assert meshes,key
    root=bpy.data.objects.new(key,None);scene.collection.objects.link(root)
    for obj in objects:
        if obj.parent is None:obj.parent=root
    root.rotation_euler.x=angle
    bpy.context.view_layer.update()
    lower_z=min((o.matrix_world@Vector(v)).z for o in meshes for v in o.bound_box)
    root.location=(x,y,-lower_z)
    bpy.context.view_layer.update()
specimen("column",-2.85,.12)
specimen("retail-counter",-1.28,.06)
specimen("bench-sage",.83,-.08)
specimen("ceiling",2.82,.18,-math.pi/2)
def plain(name,color,roughness):
    m=bpy.data.materials.new(name);m.use_nodes=True;b=m.node_tree.nodes.get("Principled BSDF");b.inputs["Base Color"].default_value=(*color,1);b.inputs["Roughness"].default_value=roughness;return m
bpy.ops.mesh.primitive_plane_add(size=40,location=(0,0,-.003));bpy.context.object.data.materials.append(plain("Neutral photographic stage",(.18,.20,.22),.82))
# Exhibition stand is separate studio furniture, not part of the specimen or packaged assets.
bpy.ops.mesh.primitive_cube_add(size=1,location=(2.82,.23,.035));stand=bpy.context.object;stand.scale=(1.85,.42,.075);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
stand.data.materials.append(plain("Studio stand charcoal",(.035,.042,.049),.8))
# Raise the upright finish sample above the stand, no hidden object intersection.
scene.objects["ceiling"].location.z+=.074
focus=Vector((0,0,.8))
def light(pos,power,color,size):
    bpy.ops.object.light_add(type="AREA",location=pos);o=bpy.context.object;o.data.energy=power;o.data.color=color;o.data.shape="DISK";o.data.size=size;o.rotation_euler=(focus-o.location).to_track_quat("-Z","Y").to_euler()
light((-2,-4,5),1150,(1,.94,.86),5.5);light((4,-3,3.2),430,(.82,.91,1),4);light((0,3.5,4.5),580,(.93,.97,1),3.5)
scene.world=bpy.data.worlds.new("Studio");scene.world.color=(.14,.17,.2)
bpy.ops.object.camera_add(location=(1.2,-10,4.0));cam=bpy.context.object
cam.data.type="ORTHO";cam.data.ortho_scale=7.8;cam.rotation_euler=(Vector((.22,0,1.11))-cam.location).to_track_quat("-Z","Y").to_euler()
scene.camera=cam;scene.render.engine="CYCLES";scene.cycles.samples=32;scene.cycles.seed=27;scene.cycles.use_denoising=False
scene.render.resolution_x=1600;scene.render.resolution_y=900;scene.render.resolution_percentage=100
args.output.parent.mkdir(parents=True,exist_ok=True);scene.render.filepath=str(args.output.resolve());bpy.ops.render.render(write_still=True)
