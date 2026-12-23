"""Photograph the exact same exported neutral actor, three real light rigs, and actual gallery camera."""
import json
import math
import sys
import struct
from pathlib import Path
import bpy
args=sys.argv[sys.argv.index("--")+1:]
if len(args)!=2:raise SystemExit("blender -b --python render_portrait_studio_lights.py -- native-directory photo-directory")
src,out=[Path(p).resolve() for p in args];out.mkdir(exist_ok=True,parents=True)
ledger=json.loads((src/'studio.json').read_bytes())
linear=lambda c:c/12.92 if c<=.04045 else ((c+.055)/1.055)**2.4
for i,name in enumerate(("original","window","side")):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(src/'figure.glb'))
    # Both engines' non-photometric settings: use Blender's documented
    # unitless compatibility import for KHR_lights_punctual, not added softboxes.
    bpy.ops.import_scene.gltf(filepath=str(src/(name+'.glb')),export_import_convert_lighting_mode='COMPAT')
    s=bpy.context.scene;cam=s.objects['PortraitLens'];s.camera=cam;mode=ledger['modes'][i]
    if sorted(o.name for o in s.objects if o.type=="LIGHT")!=["PortraitFill","PortraitKey","PortraitRim"] or 'PortraitBackdrop' not in s.objects:raise ValueError("expected only original lamp nodes and native studio floor")
    # Imported glTF cameras specify vertical FOV. Respect the original 16:9
    # framing, rather than letting Blender's auto sensor fit crop the face.
    raw=(src/(name+'.glb')).read_bytes();nd=json.loads(raw[20:20+struct.unpack_from('<I',raw,12)[0]])
    yfov=nd['cameras'][0]['perspective']['yfov'];cam.data.sensor_fit='VERTICAL';cam.data.lens=cam.data.sensor_height/(2*math.tan(yfov/2))
    s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.samples=72;s.cycles.seed=602;s.cycles.use_denoising=False
    s.render.threads_mode="FIXED";s.render.threads=4;s.render.resolution_x=704;s.render.resolution_y=396;s.render.resolution_percentage=100
    world=bpy.data.worlds.new("Native studio environment");world.use_nodes=True
    bg=world.node_tree.nodes["Background"];bg.inputs['Color'].default_value=(*[linear(x) for x in mode['ambient']],1)
    bg.inputs['Strength'].default_value=mode['ambient_energy'];s.world=world
    # Render the real neutral curved backing mesh. In case a ray misses it,
    # use the unchanged native background only for camera rays.
    nodes=world.node_tree.nodes;links=world.node_tree.links;lp=nodes.new("ShaderNodeLightPath");other=nodes.new("ShaderNodeBackground")
    other.inputs['Color'].default_value=(*[linear(x) for x in mode['background']],1);other.inputs['Strength'].default_value=1.
    mix=nodes.new("ShaderNodeMixShader");links.new(lp.outputs['Is Camera Ray'],mix.inputs[0]);links.new(bg.outputs[0],mix.inputs[1]);links.new(other.outputs[0],mix.inputs[2]);links.new(mix.outputs[0],nodes.get('World Output').inputs['Surface'])
    s.view_settings.exposure=0;s.render.image_settings.file_format="JPEG";s.render.image_settings.quality=95
    s.render.filepath=str(out/(name+".jpg"));bpy.ops.render.render(write_still=True)
