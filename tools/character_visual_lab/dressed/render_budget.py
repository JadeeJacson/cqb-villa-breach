"""Fixed CPU art review of actual animated GLB texture alternatives."""
import bpy,sys,math
from argparse import ArgumentParser
from mathutils import Vector
from pathlib import Path
parser=ArgumentParser();parser.add_argument("--asset",type=Path,required=True);parser.add_argument("--out",type=Path,required=True);args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(args.asset))
rig=next(o for o in bpy.context.scene.objects if o.type=="ARMATURE")
for track in list(rig.animation_data.nla_tracks):rig.animation_data.nla_tracks.remove(track)
action=next(a for a in bpy.data.actions if a.name.startswith("Idle_") or a.name=="Idle")
rig.animation_data.action=action
start,end=action.frame_range
frame=start+(end-start)*.35
scene=bpy.context.scene;scene.frame_set(int(frame),subframe=frame-int(frame))
rig.location.z=.0366
bpy.context.view_layer.update()
def material(name,color):
 m=bpy.data.materials.new(name);m.use_nodes=True;p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(*color,1);p.inputs['Roughness'].default_value=.88;return m
floor=material("neutral studio",(.095,.115,.14))
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,0));bpy.context.object.data.materials.append(floor)
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,3,0),rotation=(math.pi/2,0,0));bpy.context.object.data.materials.append(floor)
def light(pos,power,color,size):
 bpy.ops.object.light_add(type="AREA",location=pos);o=bpy.context.object;o.data.energy=power;o.data.color=color;o.data.shape="DISK";o.data.size=size;o.rotation_euler=(Vector((0,0,1))-o.location).to_track_quat("-Z","Y").to_euler()
light((3,-4.5,5),410,(1,.9,.8),4)
light((-2.3,-2.1,2.7),180,(.72,.82,1),3)
light((1.3,2.1,3.8),260,(.72,.9,1),2)
bpy.ops.object.camera_add(location=(.65,-2.9,1.59))
cam=bpy.context.object;cam.rotation_euler=(Vector((0,0,1.45))-cam.location).to_track_quat("-Z","Y").to_euler();cam.data.type="ORTHO";cam.data.ortho_scale=.76
scene.camera=cam;scene.world=bpy.data.worlds.new("Studio");scene.world.color=(.1,.12,.14)
scene.render.engine="CYCLES";scene.cycles.samples=32;scene.cycles.seed=12;scene.cycles.use_denoising=False
scene.render.resolution_x=640;scene.render.resolution_y=640;scene.render.resolution_percentage=100
scene.render.filepath=str(args.out);bpy.ops.render.render(write_still=True)
