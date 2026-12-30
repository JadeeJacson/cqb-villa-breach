"""Same actual asset and pose, fixed CPU art review of mouth and full figure."""
import bpy,sys,math
from argparse import ArgumentParser
from mathutils import Vector
from pathlib import Path
p=ArgumentParser();p.add_argument("--asset",type=Path,required=True);p.add_argument("--out",type=Path,required=True);a=p.parse_args(sys.argv[sys.argv.index("--")+1:])
bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(a.asset))
rig=next(o for o in bpy.context.scene.objects if o.type=="ARMATURE")
for track in list(rig.animation_data.nla_tracks):rig.animation_data.nla_tracks.remove(track)
def set_clip(clip,phase):
 action=next(act for act in bpy.data.actions if act.name==clip or act.name.startswith(clip+"_") and (clip!="Walk" or "Formal" not in act.name))
 rig.animation_data.action=action
 start,end=action.frame_range;frame=start+(end-start)*phase
 bpy.context.scene.frame_set(int(frame),subframe=frame-int(frame));rig.location.z={"Idle":.0366,"Walk":.0299}[clip];bpy.context.view_layer.update()
def material(name,color):
 m=bpy.data.materials.new(name);m.use_nodes=True
 p=m.node_tree.nodes.get("Principled BSDF");p.inputs["Base Color"].default_value=(*color,1);p.inputs["Roughness"].default_value=.88
 return m
floor=material("neutral studio",(.095,.115,.14))
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,0));bpy.context.object.data.materials.append(floor)
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,3,0),rotation=(math.pi/2,0,0));bpy.context.object.data.materials.append(floor)
for pos,power,color,size in [((3,-4.5,5),410,(1,.9,.8),4),((-2.3,-2.1,2.7),180,(.72,.82,1),3),((1.3,2.1,3.8),260,(.72,.9,1),2)]:
 bpy.ops.object.light_add(type="AREA",location=pos);o=bpy.context.object;o.data.energy=power;o.data.color=color;o.data.shape="DISK";o.data.size=size;o.rotation_euler=(Vector((0,0,1))-o.location).to_track_quat("-Z","Y").to_euler()
bpy.ops.object.camera_add(location=(0,-2.9,1.5));camera=bpy.context.object;camera.data.type="ORTHO"
s=bpy.context.scene;s.camera=camera;s.world=bpy.data.worlds.new("Studio");s.world.color=(.1,.12,.14)
s.render.engine="CYCLES";s.cycles.samples=32;s.cycles.seed=12;s.cycles.use_denoising=False
s.render.resolution_x=512;s.render.resolution_y=512;s.render.resolution_percentage=100
a.out.mkdir(parents=True,exist_ok=True)
# Close crop includes nose, lips, neck. Full art view uses actual walk frame.
for name,clip,phase,pos,target,scale in [("mouth-front","Idle",.35,(0,-2.8,1.48),(0,0,1.46),.32),("mouth-three-quarter","Idle",.35,(1.4,-2.8,1.5),(0,0,1.46),.32),("full-walk","Walk",.20,(1.85,-4.8,1.55),(0,0,.86),2.2)]:
 set_clip(clip,phase)
 camera.location=pos;camera.rotation_euler=(Vector(target)-camera.location).to_track_quat("-Z","Y").to_euler();camera.data.ortho_scale=scale
 s.render.filepath=str(a.out/(name+".png"));bpy.ops.render.render(write_still=True)
