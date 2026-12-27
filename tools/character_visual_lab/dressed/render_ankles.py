import bpy,sys
from argparse import ArgumentParser
from mathutils import Vector
from pathlib import Path
parser=ArgumentParser();parser.add_argument('--asset-dir',type=Path,required=True);parser.add_argument('--variant',choices=['original','fitted'],default='original');parser.add_argument('--hide-shoes',action='store_true');args=parser.parse_args(sys.argv[sys.argv.index('--')+1:]);root=args.asset_dir
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(root/('human-fitted.glb' if args.variant=='fitted' else 'human-opaque.glb')))
rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE')
for o in bpy.context.scene.objects:
 if o.type=='MESH' and o.parent==rig:
  coords=[o.matrix_world@v.co for v in o.data.vertices]
  print(o.name,len(coords),tuple(min(v[i] for v in coords) for i in range(3)),tuple(max(v[i] for v in coords) for i in range(3)))
def mat(name,c):
 m=bpy.data.materials.new(name);m.use_nodes=True;m.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*c,1);return m
bpy.ops.mesh.primitive_plane_add(size=20,location=(0,0,-.018));bpy.context.object.data.materials.append(mat('floor',(.13,.15,.17)))
for pos,power in [((1,-3,2),170),((-2,-1,1),100),((0,2,2),180)]:
 bpy.ops.object.light_add(type='AREA',location=pos);l=bpy.context.object;l.data.energy=power;l.data.size=2;l.rotation_euler=(Vector((0,0,.25))-l.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.object.camera_add(location=(.2,-2,.6));c=bpy.context.object;c.data.type='ORTHO';c.data.ortho_scale=.6;c.rotation_euler=(Vector((0,0,.22))-c.location).to_track_quat('-Z','Y').to_euler()
s=bpy.context.scene;s.camera=c;s.render.engine='CYCLES';s.cycles.samples=24;s.cycles.use_denoising=False;s.render.resolution_x=600;s.render.resolution_y=500;s.render.resolution_percentage=100
s.world=bpy.data.worlds.new('world');s.world.color=(.12,.12,.12)
if args.hide_shoes:
    shoe=next(o for o in bpy.context.scene.objects if o.type=='MESH' and 'shoes02' in o.name)
    shoe.hide_render=True
s.render.filepath=str(root/("ankle-"+args.variant+("-without-shoe" if args.hide_shoes else "")+".png"))
bpy.ops.render.render(write_still=True)
