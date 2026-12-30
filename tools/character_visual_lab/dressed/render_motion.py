import bpy,sys,math
from pathlib import Path
from mathutils import Vector
from argparse import ArgumentParser
parser=ArgumentParser();parser.add_argument("--asset",type=Path,required=True);parser.add_argument("--out",type=Path,required=True);args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(args.asset))
rig=next(o for o in bpy.context.scene.objects if o.type=="ARMATURE")
print("source armature",rig.name,"bone count",len(rig.data.bones))
print("actions",[(a.name,list(a.frame_range)) for a in bpy.data.actions])
for track in list(rig.animation_data.nla_tracks):rig.animation_data.nla_tracks.remove(track)
def material(name,color):
 m=bpy.data.materials.new(name);m.use_nodes=True
 p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(*color,1);p.inputs['Roughness'].default_value=.88
 return m
floor=material("Neutral slate",(.095,.115,.14))
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,0));bpy.context.object.data.materials.append(floor)
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,3,0),rotation=(math.pi/2,0,0));bpy.context.object.data.materials.append(floor)
def light(pos,power,color,size):
 bpy.ops.object.light_add(type="AREA",location=pos);o=bpy.context.object;o.data.energy=power;o.data.color=color;o.data.shape="DISK";o.data.size=size;o.rotation_euler=(Vector((0,0,1))-o.location).to_track_quat("-Z","Y").to_euler()
light((3,-4.5,5),410,(1,.9,.8),4)
light((-2.3,-2.1,2.7),180,(.72,.82,1),3)
light((1.3,2.1,3.8),260,(.72,.9,1),2)
bpy.ops.object.camera_add(location=(1.85,-4.8,1.55))
cam=bpy.context.object;cam.rotation_euler=(Vector((0,0,.86))-cam.location).to_track_quat("-Z","Y").to_euler();cam.data.type="ORTHO";cam.data.ortho_scale=2.1
scene=bpy.context.scene;scene.camera=cam;scene.world=bpy.data.worlds.new("Studio");scene.world.color=(.1,.12,.14)
scene.render.engine="CYCLES";scene.cycles.samples=32;scene.cycles.use_denoising=False
scene.render.resolution_x=480;scene.render.resolution_y=600;scene.render.resolution_percentage=100
args.out.mkdir(parents=True,exist_ok=True)
for label,clip,phase in [('idle','Idle',.35),('walk-a','Walk',.20),('walk-b','Walk',.58)]:
 action=next(a for a in bpy.data.actions if a.name.split("_")[0]==clip and (clip!="Idle" or "Talking" not in a.name) and (clip!="Walk" or "Formal" not in a.name))
 rig.animation_data.action=action
 start,end=action.frame_range
 frame=start+(end-start)*phase
 scene.frame_set(int(frame),subframe=frame-int(frame))
 rig.location.z={"Idle":.0366,"Walk":.0299,"Walk_Formal":.0298}[clip]
 bpy.context.view_layer.update()
 print("RENDER",label,action.name,frame)
 scene.render.filepath=str(args.out/(label+".png"));bpy.ops.render.render(write_still=True)
