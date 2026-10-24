"""Rebuild M0 editable Blender source and runtime glTF from the authoring spec.

blender --background --python tools/art/build_m0_sample.py -- --project /path/to/repo

This replaces GENERATED outputs only. Do not use it to overwrite hand-edited final
art. Coordinates are authored as Godot metres/Y-up/-Z north, mapped into Blender
(X, -Z, Y), then checked after actual Godot import by verify_level_sample.
"""
from __future__ import annotations
import argparse
import hashlib
import importlib.util
import json
import math
import sys
from pathlib import Path
import bpy
from mathutils import Vector

ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--project', type=Path, default=Path(__file__).resolve().parents[2])
args = parser.parse_args(ARGS)
root = args.project.resolve()
spec_path = root / 'data/levels/m0_room_stair.json'
spec = json.loads(spec_path.read_text(encoding="utf-8"))
source_dir = root / 'art_sources'
output_dir = root / 'assets/environment/m0'
source_dir.mkdir(parents=True, exist_ok=True)
output_dir.mkdir(parents=True, exist_ok=True)
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
scene.unit_settings.scale_length = 1.0
scene['authoring_unit'] = 'metre'
scene['runtime_up'] = 'Y'
scene['runtime_north'] = '-Z'
scene['status'] = 'technical_sample_not_final_art'

COLORS = {'plaster':(.62,.59,.53),'stone':(.30,.33,.35),'oak':(.26,.14,.07),'walnut':(.15,.075,.036),'concrete':(.25,.27,.29),'metal':(.055,.065,.08),'glass':(.18,.26,.30),'trim':(.32,.29,.23)}
materials = {}
for key, color in COLORS.items():
    material = bpy.data.materials.new('M0_' + key)
    material.use_nodes = True
    shader = material.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value = (*color,1)
    shader.inputs['Roughness'].default_value = .72 if key != 'metal' else .35
    shader.inputs['Metallic'].default_value = .7 if key == 'metal' else 0
    if key == 'glass':
        shader.inputs['Alpha'].default_value = .27
        material.surface_render_method = 'DITHERED'
    materials[key] = material
lamp = bpy.data.materials.new('M0_practical')
lamp.use_nodes = True
shader = lamp.node_tree.nodes.get('Principled BSDF')
shader.inputs['Base Color'].default_value = (1,.75,.42,1)
shader.inputs['Emission Color'].default_value = (1,.66,.29,1)
shader.inputs['Emission Strength'].default_value = 1.5
materials['practical'] = lamp


def point(p):
    return Vector((p[0], -p[2], p[1]))


def cube(name, center, size, material, parent=None, bevel=.009):
    bpy.ops.mesh.primitive_cube_add(size=1, location=point(center))
    ob = bpy.context.object
    ob.name = name
    ob.dimensions = (size[0],size[2],size[1])
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    ob.data.materials.append(materials[material])
    if bevel:
        mod = ob.modifiers.new('Edge radius metres','BEVEL')
        mod.width = min(bevel,min(size)*.12)
        mod.segments = 1
        bpy.ops.object.modifier_apply(modifier=mod.name)
    # Flat broad surfaces with bevel geometry; avoid incompatible custom-normal APIs.
    for poly in ob.data.polygons:
        poly.use_smooth = False
    ob['source_id'] = name
    if parent:
        ob.parent = parent
    return ob


for row in spec['geometry']:
    if row['type'] == 'box':
        ob = cube(row['id'],row['center'],row['size'],row['material'])
        ob['collision_role'] = row['collision']
    elif row['type'] == 'stairs':
        empty = bpy.data.objects.new(row['id'],None)
        bpy.context.collection.objects.link(empty)
        empty['collision_role'] = 'separate_continuous_ramp'
        start,end = row['start'],row['end']
        count = row['steps']
        depth = (start[2]-end[2])/count
        rise = (end[1]-start[1])/count
        for i in range(count):
            top = start[1]+rise*(i+1)
            height = top-start[1]+.1
            cube(f'{row["id"]}_Step_{i+1:02}',[start[0],start[1]+height/2-.1,start[2]-depth*(i+.5)],[row['width'],height,depth],'concrete',empty,bevel=.007)
        # Guardrail is visual here, authoring its runtime collision is a later slice.
        for side in [-1,1]:
            x=start[0]+side*(row['width']/2+.015)
            for i in [0,5,10,15,19]:
                z=start[2]-depth*(i+.5)
                y=start[1]+rise*(i+1)
                cube(f'Rail_{side}_{i}',[x,y+.45,z],[.025,.9,.025],'metal',empty,bevel=.002)
            a=point([x,start[1]+.91,start[2]-.1])
            b=point([x,end[1]+.91,end[2]+.1])
            bpy.ops.mesh.primitive_cube_add(size=1,location=(a+b)/2)
            rail=bpy.context.object
            rail.name=f'Handrail_{side}'
            rail.dimensions=(.035,.035,(b-a).length)
            bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
            rail.rotation_mode='QUATERNION'
            rail.rotation_quaternion=(b-a).to_track_quat('Z','Y')
            rail.data.materials.append(materials['metal'])
            rail.parent=empty
    else:
        raise ValueError('unsupported geometry '+row['type'])

# Small authored details, not unvalidated collision or navigation sources.
for i in range(20):
    x=-3.86+i*.30
    cube(f'OakBoard_{i:02}',[x,.006,3],[.292,.012,5.96],'oak',bevel=.001)
for x in [-3.92,1.91]:
    cube('Skirting_' + str(x),[x,.055,3],[.035,.11,5.8],'trim',bevel=.002)
for z in [.14,5.85]:
    cube('SkirtingZ_' + str(z),[-1,.055,z],[5.7,.11,.035],'trim',bevel=.002)
for z in [.52,3.28]:
    cube('WindowJamb_' + str(z),[-3.86,1.5,z],[.07,1.38,.06],'metal',bevel=.002)
for y in [.87,2.13]:
    cube('WindowFrame_' + str(y),[-3.86,y,1.9],[.07,.05,2.8],'metal',bevel=.002)
cube('WindowGlass',[-3.89,1.5,1.9],[.018,1.25,2.72],'glass',bevel=0)
cube('WindowMullion',[-3.84,1.5,1.9],[.07,1.3,.04],'metal',bevel=.002)
for row in spec['lighting']:
    x,y,z=row['position']
    cube(row['id']+'_Housing',[x,y+.07,z],[.52,.07,.25],'metal',bevel=.012)
    cube(row['id']+'_Diffuser',[x,y+.025,z],[.46,.018,.20],'practical',bevel=.003)
# A concrete sill records scale and prevents the sample from being a bare cube.
cube('WindowLedge',[-3.73,.85,1.9],[.38,.065,2.94],'stone',bevel=.01)

bpy.ops.wm.save_as_mainfile(filepath=str(source_dir/'room_stair.blend'),compress=True)
# Source stays fully editable. Merge only runtime decorative/tread groups.
for prefix, name in [('OakBoard_', 'OakBoards'), ('StairFlight_Step_', 'StairFlight_Treads')]:
    members=[ob for ob in bpy.context.scene.objects if ob.type=='MESH' and ob.name.startswith(prefix)]
    if members:
        bpy.ops.object.select_all(action='DESELECT')
        for ob in members: ob.select_set(True)
        bpy.context.view_layer.objects.active=members[0]
        bpy.ops.object.join()
        bpy.context.object.name=name
glb=source_dir/'room_stair.glb'
bpy.ops.export_scene.gltf(filepath=str(glb),export_format='GLB',export_animations=False,export_extras=True,export_apply=True)
helper_spec=importlib.util.spec_from_file_location('embed_gltf',root/'tools/art/embed_gltf.py')
helper=importlib.util.module_from_spec(helper_spec)
helper_spec.loader.exec_module(helper)
out=output_dir/'room_stair.gltf'
doc=helper.write(glb,out)
manifest={'version':1,'status':'technical_sample_not_final_art','asset':'room_stair.gltf','sha256':hashlib.sha256(out.read_bytes()).hexdigest(),'blender_version':bpy.app.version_string,'units':'metre','runtime_up':'Y','runtime_north':'-Z','editable_source':'tools/art/build_m0_sample.py + data/levels/m0_room_stair.json','generated_blend':'art_sources/room_stair.blend (rebuildable, not binary-versioned yet)','source_sha256':{str(p.relative_to(root)):hashlib.sha256(p.read_bytes()).hexdigest() for p in [spec_path,root/'tools/art/build_m0_sample.py',root/'tools/art/embed_gltf.py']},'meshes':len(doc.get('meshes',[])),'nodes':len(doc.get('nodes',[])),'license_note':'Original project engineering geometry; no downloaded character, animation, texture or model assets.'}
(output_dir/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
print('M0_EXPORT_OK',len(doc['meshes']),'meshes',out.stat().st_size,'bytes')
