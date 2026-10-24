"""CPU-only art QA, not an in-engine FPS acceptance test."""
import bpy,math,pathlib,os
from mathutils import Vector
OUT=pathlib.Path(__file__).resolve().parent/'renders';OUT.mkdir(exist_ok=True)
s=bpy.context.scene;s.render.engine='CYCLES';s.cycles.device='CPU';s.cycles.samples=16;s.cycles.use_denoising=True
s.render.resolution_x=1440;s.render.resolution_y=900;s.render.resolution_percentage=100;s.render.image_settings.file_format='PNG';s.render.image_settings.color_mode='RGB';s.render.film_transparent=False
s.view_settings.look='AgX - Medium High Contrast';s.world.use_nodes=True
bg=s.world.node_tree.nodes.get('Background');bg.inputs['Color'].default_value=(.32,.36,.42,1);bg.inputs['Strength'].default_value=.35
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.225));g=bpy.context.object;g.name='QA_Ground';m=bpy.data.materials.new('QA_GroundMat');m.diffuse_color=(.13,.15,.18,1);g.data.materials.append(m)
def aim(o,p):o.rotation_euler=(Vector(p)-o.location).to_track_quat('-Z','Y').to_euler()
for name,loc,power,size in [('Key',(.55,-.1,.9),85,.85),('Fill',(-.6,.2,.5),55,1),('Rim',(0,.75,.65),100,.7)]:
 bpy.ops.object.light_add(type='AREA',location=loc);o=bpy.context.object;o.name='QA_'+name;o.data.energy=power;o.data.shape='DISK';o.data.size=size;aim(o,(0,.1,.035))
bpy.ops.object.camera_add();c=bpy.context.object;s.camera=c;c.data.clip_start=.015;c.data.clip_end=100
views=[('br01_side_right',(1.6,.12,.065),(0,.12,.025),'ORTHO',1.18),('br01_side_left',(-1.6,.12,.065),(0,.12,.025),'ORTHO',1.18),('br01_hero_right',(.85,-.66,.48),(0,.12,.025),'ORTHO',1.18),('br01_firstperson_check',(-.08,-.32,.22),(-.035,.38,.13),'PERSP',80),('br01_ads_check',(0,-.23,.153),(0,.5,.153),'PERSP',72),('br01_no_optic',(1.6,.12,.065),(0,.12,.025),'ORTHO',1.18)]
for name,loc,target,typ,param in views:
 if os.environ.get('AR_QA_VIEW') and name != os.environ['AR_QA_VIEW']:continue
 for o in bpy.data.objects:
  if o.type=='MESH' and o.parent and o.parent.name=='ART_optic':o.hide_render=name=='br01_no_optic'
 c.location=loc;aim(c,target);c.data.type=typ
 if typ=='ORTHO':c.data.ortho_scale=param
 else:c.data.lens=36/(2*math.tan(math.radians(param)/2));c.data.sensor_width=36;c.data.sensor_fit='HORIZONTAL'
 s.render.filepath=str(OUT/(name+'.png'));bpy.ops.render.render(write_still=True);print('QA_RENDERED',name,flush=True)
