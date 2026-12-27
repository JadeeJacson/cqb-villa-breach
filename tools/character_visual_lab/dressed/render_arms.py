"""Render the final imported neutral arm artwork; fixed independent art camera."""
import bpy, sys, math
from argparse import ArgumentParser
from pathlib import Path
from mathutils import Vector
p=ArgumentParser();p.add_argument("--asset",type=Path,required=True);p.add_argument("--preview",type=Path,required=True);a=p.parse_args(sys.argv[sys.argv.index("--")+1:])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(a.asset))
rig=next(o for o in bpy.context.scene.objects if o.type=="ARMATURE")
for track in rig.animation_data.nla_tracks:track.mute=True
scene=bpy.context.scene;scene.render.fps=30
def light(pos,power,color,size):
 bpy.ops.object.light_add(type="AREA",location=pos);o=bpy.context.object;o.data.energy=power;o.data.color=color;o.data.shape="DISK";o.data.size=size;o.rotation_euler=(Vector((0,-.42,1.2))-o.location).to_track_quat("-Z","Y").to_euler()
light((1.2,-2.1,2.0),130,(1,.9,.8),1.8)
light((-1.7,-1.0,1.6),80,(.72,.82,1),1.5)
bpy.ops.object.camera_add(location=(0,-.04,1.63));cam=bpy.context.object;cam.data.type="PERSP";cam.data.angle=math.radians(76)
cam.rotation_euler=(Vector((0,-.45,1.19))-cam.location).to_track_quat("-Z","Y").to_euler()
scene.camera=cam;scene.world=bpy.data.worlds.new("Studio");scene.world.color=(.19,.22,.25)
scene.render.engine="CYCLES";scene.cycles.samples=32;scene.cycles.seed=12;scene.cycles.use_denoising=False
scene.render.resolution_x=800;scene.render.resolution_y=450;scene.render.resolution_percentage=100
a.preview.mkdir(parents=True,exist_ok=True)
for label,index,frame in [("neutral",0,15),("lift",1,30)]:
 clip_name=("OpenHandsIdle","OpenHandsLift")[index]
 action=next(track.strips[0].action for track in rig.animation_data.nla_tracks if track.name==clip_name)
 rig.animation_data.action=action
 scene.frame_set(round(action.frame_range[0]+(action.frame_range[1]-action.frame_range[0])*frame/60))
 scene.render.filepath=str(a.preview/(label+".png"));bpy.ops.render.render(write_still=True)
