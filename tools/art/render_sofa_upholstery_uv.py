"""Render native GLB before/after sofa textile charts using fixed CPU studio lights."""
import bpy,sys
from pathlib import Path
from mathutils import Vector
src,dst=(Path(p).resolve() for p in sys.argv[sys.argv.index('--')+1:])
dst.mkdir(parents=True,exist_ok=True)
for n in ['parent','current']:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(src/(n+'.glb')))
    s=bpy.context.scene;s.render.engine='CYCLES';s.cycles.device='CPU'
    s.cycles.samples=24;s.cycles.seed=8801;s.cycles.use_denoising=False
    s.render.resolution_x=770;s.render.resolution_y=460;s.render.resolution_percentage=100
    s.world=bpy.data.worlds.new('Studio');s.world.use_nodes=True
    bg=s.world.node_tree.nodes['Background'];bg.inputs['Color'].default_value=(.24,.26,.30,1);bg.inputs['Strength'].default_value=.6
    target=Vector((0,0,.43))
    for i,(pos,energy,size) in enumerate([((-1.3,-1.2,2.2),145,1.4),((1,-.3,1.65),58,.8),((0,1.1,1.8),75,1.1)]):
        data=bpy.data.lights.new(str(i),'AREA');data.energy=energy;data.size=size
        o=bpy.data.objects.new(str(i),data);s.collection.objects.link(o);o.location=pos
        o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler()
    o=bpy.data.objects.new('Studio view',bpy.data.cameras.new('fixed'))
    s.collection.objects.link(o);s.camera=o;o.location=(2.25,-4.1,2.15)
    o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler()
    o.data.type='ORTHO';o.data.ortho_scale=3.18
    s.render.filepath=str(dst/(n+'.png'));bpy.ops.render.render(write_still=True)
