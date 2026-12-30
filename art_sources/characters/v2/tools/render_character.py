import bpy,pathlib,math,sys
from mathutils import Vector
ROOT=pathlib.Path(__file__).resolve().parents[1]
bpy.ops.wm.open_mainfile(filepath=str(ROOT/'source/buddy_v2.generated.blend'))
arm=next(o for o in bpy.data.objects if o.type=='ARMATURE')
scene=bpy.context.scene
scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=16;scene.cycles.use_denoising=True
scene.render.resolution_x=760;scene.render.resolution_y=1020;scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG';scene.render.film_transparent=False
scene.render.threads_mode='FIXED';scene.render.threads=2
scene.view_settings.view_transform='AgX'
world=bpy.data.worlds.new('Studio') if not scene.world else scene.world;scene.world=world;world.use_nodes=True
world.node_tree.nodes.get('Background').inputs['Color'].default_value=(.13,.16,.17,1)
world.node_tree.nodes.get('Background').inputs['Strength'].default_value=.40
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.001));floor=bpy.context.object;floor.name='Studio_Floor'
m=bpy.data.materials.new('StudioFloor');m.diffuse_color=(.065,.075,.076,1);m.use_nodes=True
m.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(.065,.075,.076,1);m.node_tree.nodes.get('Principled BSDF').inputs['Roughness'].default_value=.93;floor.data.materials.append(m)
def area(name,pos,power,color,size):
 d=bpy.data.lights.new(name,'AREA');d.energy=power;d.color=color;d.shape='DISK';d.size=size
 o=bpy.data.objects.new(name,d);bpy.context.collection.objects.link(o);o.location=pos;o.rotation_euler=(Vector((0,0,1.0))-o.location).to_track_quat('-Z','Y').to_euler()
area('Soft_Key',(2.5,3.5,4.5),650,(1,.87,.74),3.5)
area('Soft_Fill',(-3,2,2.2),450,(.72,.84,1),3)
area('Rim',(1,-2.5,3.8),900,(.81,.92,1),2)
d=bpy.data.cameras.new('PresentationCamera');cam=bpy.data.objects.new('PresentationCamera',d);bpy.context.collection.objects.link(cam);scene.camera=cam;d.type='ORTHO'
views=[('ready_front','ready_idle',(2.7,5.0,2.6),(0,0,.92),2.25),('aim_close','aim_idle',(2.7,5.0,2.6),(0,.19,1.44),1.10),('grip_left','aim_idle',(-2.7,5.0,2.1),(0,.35,1.42),.85),('crouch','crouch_ready',(2.7,5.0,2.3),(0,0,.76),1.95),('kneel','kneel_hands_up',(2.5,5,2.1),(0,0,.69),1.85),('cuffed','cuffed_idle',(2,-5,1.9),(0,0,.69),1.85),('back','ready_idle',(-2,-5,2.5),(0,0,.95),2.25),('finger_open','finger_articulation',(2.7,5,2.6),(0,.2,1.30),1.4),('finger_closed','finger_articulation',(2.7,5,2.6),(0,.2,1.30),1.4)]
views += [('walk_step','walk_ready',(2.7,5,2.6),(0,0,.92),2.25),('crouch_step','crouch_walk',(2.7,5,2.3),(0,0,.76),1.95),('scan','look_scan',(2.7,5,2.6),(0,.19,1.44),1.10)]
views += [('shoulder_side','aim_idle',(5,.3,2.35),(.1,.22,1.46),.90),('ready_profile','ready_idle',(4,.3,2.35),(0,.28,1.40),1.18)]
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
if args:views=[v for v in views if v[0] in args]
for label,clip,position,target,scale in views:
 frame={'finger_closed':25,'walk_step':7,'crouch_step':8,'scan':13}.get(label,1)
 arm.animation_data.action=bpy.data.actions[clip];scene.frame_set(frame);bpy.context.view_layer.update()
 bpy.data.objects['TrainingRifle'].hide_render=clip in ['kneel_hands_up','cuffed_idle','finger_articulation']
 bpy.data.objects['Cuffs'].hide_render=clip!='cuffed_idle'
 cam.location=position;cam.rotation_euler=(Vector(target)-cam.location).to_track_quat('-Z','Y').to_euler();d.ortho_scale=scale
 scene.render.filepath=str(ROOT/'captures'/(label+'.png'));bpy.ops.render.render(write_still=True)
 print('VISUAL_FRAME_DONE',label,flush=True)
