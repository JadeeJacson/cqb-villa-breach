"""Render native GLB before/after bed props using fixed CPU studio lights."""
import bpy,sys
from pathlib import Path
from mathutils import Vector
src,dst=(Path(p).resolve() for p in sys.argv[sys.argv.index('--')+1:])
dst.mkdir(parents=True,exist_ok=True)
for n in ['parent','current']:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(src/(n+'.glb')))
    s=bpy.context.scene;s.render.engine='CYCLES';s.cycles.device='CPU'
    s.cycles.samples=28;s.cycles.seed=8101;s.cycles.use_denoising=False
    s.render.resolution_x=640;s.render.resolution_y=460;s.render.resolution_percentage=100
    s.world=bpy.data.worlds.new('Studio');s.world.use_nodes=True
    bg=s.world.node_tree.nodes['Background'];bg.inputs['Color'].default_value=(.24,.26,.30,1);bg.inputs['Strength'].default_value=.6
    target=Vector((0,0,.52))
    for i,(pos,energy,size) in enumerate([((-2.1,-2.2,3.4),285,2.4),((2,-.8,2.4),75,1.4),((0,2.5,3.0),150,1.6)]):
        data=bpy.data.lights.new(str(i),'AREA');data.energy=energy;data.size=size
        o=bpy.data.objects.new(str(i),data);s.collection.objects.link(o);o.location=pos
        o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler()
    o=bpy.data.objects.new('Studio view',bpy.data.cameras.new('fixed'))
    s.collection.objects.link(o);s.camera=o;o.location=(1.8,-3.4,2.5)
    o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler()
    o.data.type='ORTHO';o.data.ortho_scale=3.65
    s.render.filepath=str(dst/(n+'.png'));bpy.ops.render.render(write_still=True)
