"""Author the furnished villa wing in Blender and export reusable text glTF assets.

blender --background --python tools/art/build_villa_living.py -- \
  --project /path/to/repo --textures /path/outside/project/processed

Only villa_living.generated.blend is overwritten. Hand-edited .blend files are
not inputs to this generator and are never touched. Runtime geometry and shared
PBR libraries are exported separately to avoid duplicating images per chair.
"""
from __future__ import annotations
import argparse
import hashlib
import importlib.util
import json
import math
import random
import sys
from pathlib import Path
import bpy
from mathutils import Vector, Matrix

ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--project', type=Path, default=Path(__file__).resolve().parents[2])
parser.add_argument('--textures', required=True, type=Path)
args = parser.parse_args(ARGS)
ROOT = args.project.resolve()
TEX = args.textures.resolve()
sys.path.insert(0, str(ROOT / 'tools/art'))
from villa_book_layout import blender_uv as bind_book_uv
from villa_cushion_panels import blender_mesh as build_scatter_panels
from villa_bentwood_uv import author_uv as bentwood_uv
from villa_wood_rod_uv import author_uv as wood_rod_uv
SPEC_PATH = ROOT / 'data/levels/villa_living_wing.json'
SPEC = json.loads(SPEC_PATH.read_text(encoding="utf-8"))
OUT = ROOT / 'assets/environment/villa_living'
SOURCE = ROOT / 'art_sources'
OUT.mkdir(parents=True, exist_ok=True)
SOURCE.mkdir(parents=True, exist_ok=True)
random.seed(20261014)
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
for collection in list(bpy.data.collections):
    if collection.name != 'Collection':
        bpy.data.collections.remove(collection)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
scene.unit_settings.scale_length = 1.0
scene['authoring_unit'] = 'metre'
scene['runtime_up'] = 'Y'
scene['runtime_north'] = '-Z'
scene['stage'] = 'furnished_playable_slice_not_full_mission'
scene['generated_source'] = True
PROTOTYPES = {}
CURRENT = []
CURRENT_NAME = ''
MAT = {}
TILE = {'VL_FloorOak': 3.2, 'VL_Walnut': 1.3, 'VL_Plaster': 2.4,
        'VL_Stone': 3.2, 'VL_FabricOat': .65, 'VL_FabricOlive': .65,
        'VL_FabricRust': .65, 'VL_Rug': .65, 'VL_Curtain': .65}


def point(p):
    return Vector((p[0], -p[2], p[1]))


def begin(name):
    global CURRENT, CURRENT_NAME
    CURRENT = []
    CURRENT_NAME = name
    PROTOTYPES[name] = CURRENT


def register(ob, name, material):
    ob.name = CURRENT_NAME + '__' + name
    ob['source_id'] = name
    if material:
        ob.data.materials.append(MAT[material])
        ob['material_binding'] = material
    CURRENT.append(ob)
    return ob


def flat_material(name, color, roughness=.65, metallic=0, alpha=1, emission=0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes.get('Principled BSDF')
    p.inputs['Base Color'].default_value = (*color, alpha)
    p.inputs['Alpha'].default_value = alpha
    p.inputs['Roughness'].default_value = roughness
    p.inputs['Metallic'].default_value = metallic
    if emission:
        p.inputs['Emission Color'].default_value = (*color, 1)
        p.inputs['Emission Strength'].default_value = emission
    if alpha < 1:
        m.surface_render_method = 'DITHERED'
    m.use_backface_culling = False
    return m


def pbr_material(name, family, tint=(1, 1, 1), normal=.3):
    m = flat_material(name, tint)
    nodes, links = m.node_tree.nodes, m.node_tree.links
    shader = nodes.get('Principled BSDF')
    for role in ['color', 'normal', 'orm']:
        path = TEX / f'{family}_{role}.jpg'
        if not path.is_file():
            raise FileNotFoundError(path)
        image = bpy.data.images.load(str(path), check_existing=True)
        image.colorspace_settings.name = 'sRGB' if role == 'color' else 'Non-Color'
        tex = nodes.new('ShaderNodeTexImage')
        tex.name = role
        tex.image = image
        if role == 'color':
            if tint == (1, 1, 1):
                links.new(tex.outputs['Color'], shader.inputs['Base Color'])
            else:
                multiply = nodes.new('ShaderNodeMixRGB')
                multiply.blend_type = 'MULTIPLY'
                multiply.inputs[0].default_value = 1
                multiply.inputs[2].default_value = (*tint, 1)
                links.new(tex.outputs['Color'], multiply.inputs[1])
                links.new(multiply.outputs[0], shader.inputs['Base Color'])
        elif role == 'normal':
            n = nodes.new('ShaderNodeNormalMap')
            n.inputs['Strength'].default_value = normal
            links.new(tex.outputs['Color'], n.inputs['Color'])
            links.new(n.outputs['Normal'], shader.inputs['Normal'])
        else:
            separate = nodes.new('ShaderNodeSeparateColor')
            links.new(tex.outputs['Color'], separate.inputs['Color'])
            links.new(separate.outputs['Green'], shader.inputs['Roughness'])
            links.new(separate.outputs['Blue'], shader.inputs['Metallic'])
            # glTF exporter-recognized ambient-occlusion socket; retain ARM channels.
            group = bpy.data.node_groups.get('glTF Material Output')
            if group is None:
                group = bpy.data.node_groups.new('glTF Material Output', 'ShaderNodeTree')
                group.interface.new_socket(name='Occlusion', in_out='INPUT', socket_type='NodeSocketFloat')
            ao = nodes.new('ShaderNodeGroup')
            ao.node_tree = group
            links.new(separate.outputs['Red'], ao.inputs['Occlusion'])
    return m


CATALOG = {}
for family in ['oak', 'walnut', 'linen', 'stone', 'plaster']:
    CATALOG[family] = pbr_material('VL_Catalog_' + family, family)
for name, binding in SPEC['material_bindings'].items():
    # Editable source displays the same real textures; runtime tint is centralized.
    MAT[name] = pbr_material(name, binding['family'], tuple(binding['tint']), binding['normal_scale'])
for name, color, rough, metal, alpha, glow in [
    ('VL_BlackMetal',(.023,.028,.032),.34,.78,1,0),
    ('VL_Brass',(.39,.27,.115),.32,.78,1,0),
    ('VL_Glass',(.68,.77,.80),.065,0,.13,0),
    ('VL_TVGlass',(.012,.022,.027),.10,.22,1,0),
    ('VL_Ceramic',(.77,.735,.67),.34,0,1,0),
    ('VL_CeramicDark',(.115,.15,.155),.30,0,1,0),
    ('VL_Leaf',(.07,.17,.10),.68,0,1,0),
    ('VL_LeafLight',(.12,.23,.12),.68,0,1,0),
    ('VL_Soil',(.034,.027,.018),1,0,1,0),
    ('VL_Paper',(.78,.73,.62),.9,0,1,0),
    ('VL_Ink',(.045,.065,.070),.9,0,1,0),
    ('VL_Clay',(.46,.225,.13),.9,0,1,0),
    ('VL_BookGreen',(.145,.21,.17),.9,0,1,0),
    ('VL_BookOchre',(.37,.25,.13),.9,0,1,0),
    ('VL_BookBlue',(.09,.15,.19),.9,0,1,0),
    ('VL_Practical',(1,.77,.48),.4,0,1,2.2),
    ('VL_Seam',(.50,.46,.37),.95,0,1,0)]:
    MAT[name] = flat_material(name,color,rough,metal,alpha,glow)


def activate(ob):
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def finish(ob, bevel=0, segments=3, smooth=True):
    activate(ob)
    if bevel:
        m = ob.modifiers.new('Real edge radius', 'BEVEL')
        m.width, m.segments = bevel, segments
        m.affect = 'EDGES'
        bpy.ops.object.modifier_apply(modifier=m.name)
    for polygon in ob.data.polygons:
        polygon.use_smooth = smooth
    if smooth:
        normal = ob.modifiers.new('Weighted broad-face normals', 'WEIGHTED_NORMAL')
        normal.keep_sharp = True
        normal.weight = 50
        bpy.ops.object.modifier_apply(modifier=normal.name)
    return ob


def uv_project(ob, metres):
    uv = ob.data.uv_layers.active or ob.data.uv_layers.new(name='UVMap')
    for face in ob.data.polygons:
        axis = max(range(3), key=lambda a: abs(face.normal[a]))
        axes = (1,2) if axis == 0 else ((0,2) if axis == 1 else (0,1))
        for i in face.loop_indices:
            co = ob.data.vertices[ob.data.loops[i].vertex_index].co
            uv.data[i].uv = (co[axes[0]] / metres, co[axes[1]] / metres)


# Each connected floor installation is laid as one continuous chart. Keep
# the existing appearance of the living room, entry and upper gallery as
# its phase reference; adjacent room pieces use those same origins.
FLOOR_INSTALL_ORIGINS = {
    'FloorLiving': (-4, 1), 'FloorDining': (-4, 1),
    'FloorEntry': (-2, 6.5), 'FloorGallery': (-2, 6.5), 'FloorLower': (-2, 6.5),
    'FloorUpperGallery': (3, -3.9), 'FloorUpper': (3, -3.9),
}


def floor_top_chart(ob, name, metres):
    anchor_x, anchor_z = FLOOR_INSTALL_ORIGINS[name]
    mesh = ob.data
    uv = mesh.uv_layers.active.data
    # Preserve the original side/bottom chart and loop normals. The actual
    # top of this unbevelled slab is perfectly flat; smoothing its vertical
    # side faces into that plane manufactures a lighting seam at every joint.
    normals = [tuple(n.vector) for n in mesh.corner_normals]
    for face in mesh.polygons:
        if face.normal.z < .9999:
            continue
        for i in face.loop_indices:
            co = mesh.vertices[mesh.loops[i].vertex_index].co + ob.location
            uv[i].uv = ((co.x-anchor_x)/metres, (co.y+anchor_z)/metres)
            normals[i] = (0, 0, 1)
    mesh.normals_split_custom_set(normals)
    mesh.update()


def box(name, center, size, mat='VL_Walnut', bevel=.01, segments=3):
    bpy.ops.mesh.primitive_cube_add(size=1, location=point(center))
    ob = bpy.context.object
    ob.dimensions = (size[0],size[2],size[1])
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    register(ob,name,mat)
    uv_project(ob,TILE.get(mat,1))
    ob = finish(ob,min(bevel,min(size)*.45),segments)
    if CURRENT_NAME == 'surfaces' and name in FLOOR_INSTALL_ORIGINS and bevel == 0:
        floor_top_chart(ob,name,TILE[mat])
    return ob


def rounded(name, center, size, mat, radius=.16, corners=8):
    # Rounded footprint is independent of top thickness, unlike a beveled cube.
    w,h,d = size
    r = min(radius,w*.48,d*.48)
    outline = []
    for cx,cz,angle in [(w/2-r,d/2-r,0),(-w/2+r,d/2-r,90),(-w/2+r,-d/2+r,180),(w/2-r,-d/2+r,270)]:
        for i in range(corners+1):
            a=math.radians(angle+i*90/corners)
            outline.append((cx+r*math.cos(a),cz+r*math.sin(a)))
    n=len(outline)
    vertices=[tuple(point((x,y,z))) for y in [-h/2,h/2] for x,z in outline]
    faces=[tuple(range(n)),tuple(reversed(range(n,2*n)))]
    faces += [(i+n,(i+1)%n+n,(i+1)%n,i) for i in range(n)]
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(vertices,[],faces);mesh.update()
    ob=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(ob)
    ob.location=point(center)
    register(ob,name,mat);uv_project(ob,TILE.get(mat,1))
    return finish(ob,min(.005,h*.16),2)


def rod(name,a,b,radius,mat='VL_BlackMetal',vertices=12):
    va,vb=point(a),point(b)
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices,radius=radius,depth=(vb-va).length,location=(va+vb)*.5)
    ob=bpy.context.object
    ob.rotation_mode='QUATERNION';ob.rotation_quaternion=(vb-va).to_track_quat('Z','Y')
    register(ob,name,mat)
    for poly in ob.data.polygons:poly.use_smooth=len(poly.vertices)==4
    if mat == 'VL_Walnut' and CURRENT_NAME in {'armchair','dining_chair'} and name in {'SplayedLeg','ArmUpright','TaperedLeg','BackSupport'}:
        wood_rod_uv(ob,a,b,radius,vertices)
    return ob


def lathe(name,center,profile,mat,segments=32,arc_uv=False):
    vertices=[]
    for y,r in profile:
        for i in range(segments):
            a=math.tau*i/segments
            vertices.append(tuple(point((r*math.cos(a),y,r*math.sin(a)))))
    faces=[]
    for ring in range(len(profile)-1):
        for i in range(segments):
            j=(i+1)%segments
            faces.append((ring*segments+i,ring*segments+j,(ring+1)*segments+j,(ring+1)*segments+i))
    if profile[0] != profile[-1]:
        faces.append(tuple(reversed(range(segments))))
        faces.append(tuple((len(profile)-1)*segments+i for i in range(segments)))
    faces = [tuple(reversed(face)) for face in faces]  # outward winding in Blender XY
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(vertices,[],faces);mesh.update()
    ob=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(ob);ob.location=point(center)
    register(ob,name,mat)
    for poly in mesh.polygons:poly.use_smooth=len(poly.vertices)==4
    # Cylindrical metre UVs preserve believable wood/fabric scale.
    layer=mesh.uv_layers.new(name='UVMap')
    profile_arc=[0.0]
    if arc_uv:
        for a,b in zip(profile,profile[1:]):
            profile_arc.append(profile_arc[-1]+math.dist(a,b))
    for face in mesh.polygons:
        sectors={v % segments for v in face.vertices}
        # Only these textured lathe finishes need separate planar cap UVs
        # and a split angular seam. Flat ceramics/metal keep their old contract.
        textured=mat in {'VL_Walnut','VL_Stone','VL_FabricOat'}
        cap=textured and len({v // segments for v in face.vertices})==1
        seam=textured and 0 in sectors and segments-1 in sectors
        tile=TILE.get(mat,1)
        for loop in face.loop_indices:
            i=mesh.loops[loop].vertex_index;ring=i//segments
            if arc_uv:
                sector=i%segments
                u=1.0 if sector==0 and segments-1 in sectors else sector/segments
                # glTF flips V; keep turning marks continuous from rim over
                # the outer wall, the rolled opening and the inner surface.
                layer.data[loop].uv=(u,1-profile_arc[ring]/profile_arc[-1])
            elif cap:
                co=mesh.vertices[i].co
                layer.data[loop].uv=(co.x/tile,co.y/tile)
            else:
                sector=i%segments
                u=1.0 if seam and sector==0 else sector/segments
                layer.data[loop].uv=(u,profile[ring][0]/tile)
    return ob


def ball(name,center,size,mat,segments=20,rings=12):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments,ring_count=rings,radius=1,location=point(center))
    ob=bpy.context.object;ob.scale=(size[0]*.5,size[2]*.5,size[1]*.5)
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    register(ob,name,mat)
    for p in ob.data.polygons:p.use_smooth=True
    return ob


def tube(name,points,radius,mat,closed=False):
    data=bpy.data.curves.new(name,'CURVE');data.dimensions='3D';data.resolution_u=1
    data.bevel_depth=radius;data.bevel_resolution=1
    spline=data.splines.new('POLY');spline.points.add(len(points)-1);spline.use_cyclic_u=closed
    for i,p in enumerate(points):spline.points[i].co=(*point(p),1)
    ob=bpy.data.objects.new(name,data);bpy.context.collection.objects.link(ob)
    activate(ob);bpy.ops.object.convert(target='MESH');ob=bpy.context.object
    register(ob,name,mat)
    for p in ob.data.polygons:p.use_smooth=True
    return ob


def turn(ob, degrees):
    ob.rotation_mode='XYZ';ob.rotation_euler.z=math.radians(degrees)
    return ob


def cushion(name,center,size,mat):
    ob=box(name,center,size,mat,min(size)*.38,6)
    # Slightly irregular upholstered silhouette, not a hard furniture collision box.
    for v in ob.data.vertices:
        c=v.co
        c.z += .004*math.sin(c.x*17.0+1.4)*math.cos(c.y*19.0)
    return ob


def seam(name,center,w,d,y,mat='VL_Seam',r=.055):
    pts=[]
    for cx,cz,angle in [(w/2-r,d/2-r,0),(-w/2+r,d/2-r,90),(-w/2+r,-d/2+r,180),(w/2-r,-d/2+r,270)]:
        for i in range(7):
            a=math.radians(angle+90*i/6)
            pts.append([center[0]+cx+r*math.cos(a),y,center[2]+cz+r*math.sin(a)])
    tube(name,pts,.0019,mat,True)


# Architectural shells retain individually named bounds for the Godot contract.
for group in ['shell','surfaces','joinery']:
    begin(group)
    for row in SPEC['geometry']:
        if row['group']!=group or row.get('visual')=='guard_pickets':continue
        box(row['id'],row['center'],row['size'],row['material'],bevel=0)
    if group=='joinery':
        # Skirting and a narrow ceiling reveal, not arbitrary deco everywhere.
        for x,z,w,d in [(-4,-2.84,7.68,.045),(-5.45,4.84,5.0,.045),(-.85,4.84,1.55,.045),(-7.84,1,.045,7.7),(3,-2.84,5.7,.045),(5.84,.5,.045,6.7),(3,7.84,5.7,.045)]:
            box('Skirting',[x,.075,z],[w,.15,d],'VL_Walnut',.006)
        for z in [-1.8,2.8]:box('WestJamb',[-7.88,1.55,z],[.085,2.66,.055],'VL_BlackMetal',.004)
        for y in [.27,2.85]:box('WestTrack',[-7.88,y,.5],[.085,.055,4.65],'VL_BlackMetal',.004)
        for z in [-.26,1.27]:box('WestMullion',[-7.86,1.55,z],[.065,2.58,.032],'VL_BlackMetal',.003)
        for x in [-6.8,-2.2]:box('NorthJamb',[x,1.55,-2.88],[.055,2.66,.085],'VL_BlackMetal',.004)
        for y in [.27,2.85]:box('NorthTrack',[-4.5,y,-2.88],[4.65,.055,.085],'VL_BlackMetal',.004)
        for x in [-5.27,-3.73]:box('NorthMullion',[x,1.55,-2.86],[.032,2.58,.065],'VL_BlackMetal',.003)
        for x in [-2.97,-1.63]:box('DoorJamb',[x,1.12,4.87],[.10,2.24,.075],'VL_Walnut',.008)
        box('DoorArchitrave',[-2.3,2.25,4.87],[1.44,.11,.075],'VL_Walnut',.008)
        for x in [-2.97,-1.63]:box('DoorJambBack',[x,1.12,5.13],[.10,2.24,.075],'VL_Walnut',.008)
        box('DoorArchitraveBack',[-2.3,2.25,5.13],[1.44,.11,.075],'VL_Walnut',.008)
        # Fluted media wall runs behind the console, with believable grain/detail.
        for i in range(47):box('WalnutSlat',[-.127,1.49,1.89+i*.063],[.042,2.70,.030],'VL_Walnut',.004)
        # Continuous visible glass matches the safety collider; no invisible bullet
        # wall between pickets. Slim posts/handrail frame the glazing.
        for x in [0,2,4,6]:rod('GuardPost',[x,3.4,-2.8],[x,4.49,-2.8],.012)
        rod('GuardHandrail',[0,4.49,-2.8],[6,4.49,-2.8],.022,'VL_Walnut',16)
        for row in SPEC['lighting']:
            if 'Sconce' not in row['id'] and row['id']!='UpperGallery':continue
            x,y,z=row['position']
            if row['id'].startswith('Stair'):
                box('SconceBack',[8.86,y,z],[.04,.46,.16],'VL_Brass',.014)
                lathe('SconceTube',[8.77,y-.18,z],[(0,.045),(.015,.056),(.34,.056),(.36,.045)],'VL_Practical',24)
            else:
                box('SconceBack',[x,y,z+.025],[.18,.38,.04],'VL_Brass',.014)
                lathe('SconceTube',[x,y-.16,z-.015],[(0,.045),(.015,.055),(.30,.055),(.32,.045)],'VL_Practical',24)

begin('staircase')
r=next(r for r in SPEC['geometry'] if r['type']=='stairs')
run=r['start'][2]-r['end'][2];rise=r['end'][1]-r['start'][1]
for i in range(r['steps']):
    top=rise*(i+1)/r['steps'];depth=run/r['steps'];z=r['start'][2]-depth*(i+.5)
    box('Tread_%02d'%i,[r['start'][0],top*.5-.05,z],[r['width'],top+.1,depth],'VL_Stone',.004)
    box('TreadNose',[r['start'][0],top-.016,z+depth*.5-.012],[r['width'],.025,.025],'VL_Walnut',.004)
for side in [-1,1]:
    x=7.5+side*.91
    guard=SPEC['stair_guard'];x=7.5+side*(r['width']/2-guard['inset'])
    for i in range(5):
        z=4-run*i/4;top=rise*i/4
        rod('GuardPost',[x,top+.035,z],[x,top+guard['height']+.035,z],.012)
    # One transparent modeled slab per side, sloping exactly with the authored ramp.
    thick=guard['thickness'];lo=guard['bottom_offset'];height=guard['height']
    verts=[tuple(point((xx,yy,zz))) for xx in [x-thick/2,x+thick/2]
        for yy,zz in [(lo,4),(lo+height,4),(rise+lo+height,-2.8),(rise+lo,-2.8)]]
    faces=[(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]
    mesh=bpy.data.meshes.new('GlassGuard');mesh.from_pydata(verts,[],faces);mesh.update()
    ob=bpy.data.objects.new('GlassGuard',mesh);bpy.context.collection.objects.link(ob);register(ob,'GlassGuard','VL_Glass')
    tube('Handrail',[[x,1.10,4.25],[x,1.10,4],[x,4.50,-2.8],[x,4.50,-3.18]],.023,'VL_Walnut')
    tube('GuardLowerRail',[[x,.04,4],[x,3.44,-2.8]],.013,'VL_BlackMetal')

begin('sofa')
rounded('WalnutPlinth',[0,.16,0],[3.19,.11,1.04],'VL_Walnut',.12)
for x in [-1.37,1.37]:
    for z in [-.39,.39]:lathe('Foot',[x,0,z],[(0,.029),(.10,.025),(.12,.034)],'VL_Brass',16)
cushion('UpholsteredBase',[0,.29,0],[3.35,.23,1.12],'VL_FabricOat')
for x in [-1.49,1.49]:cushion('Arm',[x,.54,.015],[.32,.45,1.10],'VL_FabricOat')
cushion('BackFrame',[0,.64,.45],[2.73,.50,.23],'VL_FabricOat')
for i,x in enumerate([-.915,0,.915]):
    cushion('Seat_%d'%i,[x,.45,-.055],[.885,.16,.84],'VL_FabricOat')
    seam('SeatPiping_%d'%i,[x,0,-.055],.874,.829,.493)
    back=cushion('Back_%d'%i,[x,.71,.32],[.88,.47,.20],'VL_FabricOat')
    back.rotation_euler.x=math.radians(-9)
for i,(x,z,mat,a) in enumerate([(-1.1,.07,'VL_FabricOlive',-11),(.98,.09,'VL_FabricRust',13)]):
    label='Scatter_%d'%i
    pillow=bpy.data.objects.new(label,build_scatter_panels(label,i))
    bpy.context.collection.objects.link(pillow);pillow.location=point((x,.72,z))
    register(pillow,label,mat)
    pillow.rotation_euler.x=math.radians(-12);pillow.rotation_euler.y=math.radians(a)

begin('armchair')
for x in [-.31,.31]:
    for z in [-.30,.28]:rod('SplayedLeg',[x*1.1,0,z*1.12],[x,.44,z],.023,'VL_Walnut',16)
rounded('SeatShell',[0,.40,0],[.78,.09,.78],'VL_Walnut',.13)
cushion('Seat',[0,.49,-.05],[.67,.14,.63],'VL_FabricOlive')
cushion('Back',[0,.76,.28],[.74,.46,.17],'VL_FabricOlive')
for x in [-.38,.38]:
    rod('ArmUpright',[x,.41,.19],[x,.71,.23],.025,'VL_Walnut',16)
    rounded('ArmRest',[x,.70,.0],[.085,.06,.66],'VL_Walnut',.037)

begin('dining_chair')
for x in [-.20,.20]:
    for z in [-.20,.20]:
        rod('TaperedLeg',[x*1.15,0,z*1.20],[x,.46,z],.018,'VL_Walnut',16)
        lathe('BrassFoot',[x*1.15,0,z*1.20],[(0,.020),(.035,.019)],'VL_Brass',12)
rounded('BentwoodSeat',[0,.45,0],[.55,.055,.53],'VL_Walnut',.10)
cushion('SeatPad',[0,.493,-.014],[.475,.067,.44],'VL_FabricOlive')
# Curved plywood back: continuous modeled surface, not a cuboid chair silhouette.
vertices=[];faces=[]
for iy in range(5):
    y=.64+.055*iy
    for ix in range(21):
        a=-.96+1.92*ix/20
        x=math.sin(a)*.325;z=.10+math.cos(a)*.235 + (y-.64)*.22
        vertices.append(tuple(point((x,y,z))))
for iy in range(4):
    for ix in range(20):
        a=iy*21+ix;faces.append((a,a+1,a+22,a+21))
mesh=bpy.data.meshes.new('CurvedPlywood');mesh.from_pydata(vertices,[],faces);mesh.update()
ob=bpy.data.objects.new('CurvedPlywood',mesh);bpy.context.collection.objects.link(ob);register(ob,'CurvedPlywood','VL_Walnut')
uv_project(ob,1.3);activate(ob);mod=ob.modifiers.new('Plywood thickness','SOLIDIFY');mod.thickness=.012;bpy.ops.object.modifier_apply(modifier=mod.name);finish(ob,.004,2)
bentwood_uv(ob)
for x in [-.22,.22]:rod('BackSupport',[x,.45,.19],[x,.74,.25],.014,'VL_Walnut',12)

begin('coffee_table')
rounded('StoneTop',[0,.345,0],[1.55,.065,.9],'VL_Stone',.29)
for x in [-.45,.45]:lathe('FlutedBase',[x,.01,0],[(0,.155),(.035,.163),(.295,.137),(.312,.16)],'VL_Walnut',28)
for x in [-.45,.45]:
    for i in range(18):
        a=math.tau*i/18;rod('BaseReed',[x+math.cos(a)*.146,.05,math.sin(a)*.146],[x+math.cos(a)*.127,.28,math.sin(a)*.127],.005,'VL_Walnut',8)

begin('dining_table')
rounded('WalnutTop',[0,.758,0],[2.52,.084,1.24],'VL_Walnut',.21)
for x in [-.73,.73]:
    rounded('Pedestal',[x,.36,0],[.36,.69,.73],'VL_Walnut',.13)
    rounded('BrassPlinth',[x,.018,0],[.38,.036,.75],'VL_Brass',.12)

begin('side_table')
lathe('Pedestal',[0,0,0],[(0,.20),(.035,.21),(.055,.13),(.44,.085),(.50,.16)],'VL_Walnut',32)
lathe('StoneTop',[0,.50,0],[(0,.235),(.008,.26),(.036,.26),(.045,.235)],'VL_Stone',40)
lathe('CeramicCup',[0,.547,0],[(0,.037),(.008,.044),(.080,.044),(.086,.039),(.076,.032),(.015,.031)],'VL_Ceramic',24)
tube('CupHandle',[[.039,.615,0],[.066,.610,0],[.070,.585,0],[.047,.573,0]],.005,'VL_Ceramic')


def small_vase(name,position,mat='VL_Ceramic'):
    lathe(name,position,[(0,.075),(.012,.094),(.15,.10),(.25,.071),(.31,.043),(.32,.046),(.33,.041),(.32,.033),(.29,.035)],mat,32)


def books(x,y,z,n=5):
    palette=['VL_Paper','VL_BookGreen','VL_BookOchre','VL_BookBlue']
    for i in range(n):
        w=.028+(i%3)*.012;h=.23+(i%4)*.026
        book=box('Book_%02d'%i,[x+i*.044,y+h/2,z],[w,h,.17],palette[i%4],.002)
        bind_book_uv(book,i%4)
        box('SpineBand',[x+i*.044,y+h*.78,z-.087],[w*.7,.009,.003],'VL_Brass',0)

begin('sideboard')
for x in [-1.12,1.12]:
    for z in [-.15,.15]:rod('Leg',[x,0,z],[x,.18,z],.017,'VL_Brass',16)
box('CabinetBody',[0,.59,0],[2.65,.86,.48],'VL_Walnut',.018)
box('StoneCounter',[0,1.037,0],[2.69,.04,.51],'VL_Stone',.005)
for i,x in enumerate([-.865,0,.865]):
    box('InsetDoor_%d'%i,[x,.59,-.251],[.846,.81,.024],'VL_Walnut',.006)
    rod('Handle',[x+.25,.57,-.285],[x+.25,.72,-.285],.0045,'VL_Brass',12)
small_vase('DisplayVase',[-.83,1.06,.02],'VL_CeramicDark')
books(.58,1.06,.02,5)
lathe('Dish',[.04,1.06,0],[(0,.11),(.010,.145),(.024,.165),(.036,.172),(.043,.166),(.029,.135),(.022,.02)],'VL_Ceramic',32)

begin('media_console')
box('Console',[0,.29,0],[2.95,.48,.51],'VL_Walnut',.018)
for x in [-.96,0,.96]:box('DrawerFront',[x,.30,-.267],[.94,.425,.018],'VL_Walnut',.003)
rod('BaseFoot',[-1.30,.045,.17],[1.30,.045,.17],.02,'VL_BlackMetal',16)
box('TVFrame',[0,1.58,.12],[2.36,1.34,.05],'VL_BlackMetal',.014)
box('TVScreen',[0,1.585,.090],[2.30,1.28,.009],'VL_TVGlass',.009)
rod('TVStand',[0,.55,.15],[0,.91,.15],.018,'VL_BlackMetal')
rounded('TVBase',[0,.56,.0],[.60,.012,.28],'VL_BlackMetal',.06)
books(-1.10,.537,.02,4)

begin('bookcase')
box('Backing',[0,1.24,.16],[2.65,2.4,.06],'VL_Walnut',.004)
for x in [-1.29,1.29]:box('SidePanel',[x,1.24,0],[.055,2.4,.42],'VL_Walnut',.005)
for y in [.08,.64,1.21,1.78,2.41]:box('Shelf',[0,y,0],[2.65,.045,.42],'VL_Walnut',.004)
for x in [-.41,.44]:box('Divider',[x,1.24,0],[.032,2.3,.38],'VL_Walnut',.003)
for x,y,n in [(-1.12,.67,6),(-.29,1.23,8),(.6,.11,8),(-1.10,1.80,6),(.60,1.80,5)]:books(x,y,-.07,n)
small_vase('Vase',[-.85,1.23,-.02],'VL_Ceramic')
small_vase('VaseTall',[.86,.67,-.02],'VL_CeramicDark')
ball('Sculpture',[.03,1.89,0],[.25,.18,.17],'VL_Brass')

begin('rug')
rounded('WovenRug',[0,.009,0],[3.65,.018,3.90],'VL_Rug',.045)
for z in [-1.91,1.91]:
    for i in range(55):rod('Fringe',[-1.74+i*.064,.010,z],[-1.74+i*.064,.010,z+( .045 if z>0 else -.045)],.0016,'VL_Seam',6)
# Narrow border provides shape/readability without a low-resolution fake pattern.
for z in [-1.78,1.78]:box('BoundEdge',[0,.019,z],[3.47,.003,.028],'VL_FabricOat',0)
for x in [-1.68,1.68]:box('BoundEdge',[x,.019,0],[.028,.003,3.56],'VL_FabricOat',0)

begin('curtain')
vertices=[];faces=[]
for iy in range(25):
    y=.045+2.99*iy/24
    for ix in range(41):
        t=ix/40;x=(t-.5)*.72
        z=.07*math.sin(t*math.tau*6)+.012*math.sin(y*1.7+t*8)
        vertices.append(tuple(point((x,y,z))))
for iy in range(24):
    for ix in range(40):
        a=iy*41+ix;faces.append((a,a+1,a+42,a+41))
mesh=bpy.data.meshes.new('PleatedCloth');mesh.from_pydata(vertices,[],faces);mesh.update()
ob=bpy.data.objects.new('PleatedCloth',mesh);bpy.context.collection.objects.link(ob);register(ob,'PleatedCloth','VL_Curtain')
uv_project(ob,.65)
for p in mesh.polygons:p.use_smooth=True
rod('CurtainTrack',[-.42,3.08,.04],[.42,3.08,.04],.011,'VL_BlackMetal')
for i in range(10):ball('Runner',[-.34+i*.075,3.04,.04],[.026,.024,.026],'VL_Brass',12,8)

begin('floor_lamp')
lathe('WeightedBase',[0,0,0],[(0,.18),(.015,.20),(.042,.20),(.054,.17)],'VL_BlackMetal',32)
rod('Stem',[0,.045,0],[0,1.83,0],.012,'VL_Brass',20)
# Hollow fabric shade with inside/outside and rolled edges.
lathe('Shade',[0,1.61,0],[(0,.255),(.012,.26),(.36,.185),(.372,.178),(.365,.172),(.018,.245),(0,.255)],'VL_FabricOat',40)
lathe('Bulb',[0,1.69,0],[(0,.058),(.035,.065),(.12,.06),(.135,.042)],'VL_Practical',24)
rod('ShadeSupport',[-.17,1.82,0],[.17,1.82,0],.0025,'VL_BlackMetal')

begin('pendant_round')
for x in [-.20,.20]:rod('Suspension',[x,3.18,0],[x,2.67,0],.0018,'VL_BlackMetal',8)
lathe('CeilingRose',[0,3.15,0],[(0,.10),(.03,.10),(.045,.087)],'VL_BlackMetal',24)
lathe('Shade',[0,2.51,0],[(0,.34),(.025,.35),(.23,.26),(.31,.095),(.32,.04),(.308,.037),(.302,.087),(.22,.249),(.025,.338),(0,.328),(0,.34)],'VL_Brass',48,arc_uv=True)
lathe('OpalDiffuser',[0,2.51,0],[(0,.31),(.015,.325),(.024,.31)],'VL_Practical',40)

begin('pendant_linear')
for x in [-.77,.77]:rod('Cable',[x,3.18,0],[x,2.65,0],.0018,'VL_BlackMetal',8)
rod('Beam',[-1.05,2.69,0],[1.05,2.69,0],.024,'VL_Brass',20)
for x in [-.82,0,.82]:ball('OpalGlobe',[x,2.57,0],[.24,.24,.24],'VL_Practical',24,16)

begin('door_leaf')
box('SolidWalnutLeaf',[.6,1.099,0],[1.2,2.162,.055],'VL_Walnut',.007)
for x in [.115,1.085]:box('EdgeRebate',[x,1.099,-.031],[.014,1.93,.005],'VL_BlackMetal',.001)
for y in [.135,2.06]:box('HorizontalRebate',[.6,y,-.031],[.974,.014,.005],'VL_BlackMetal',.001)
for z in [-.045,.045]:
    lathe('HandleRose',[1.07,.99,z],[(0,.026),(.012,.026)],'VL_Brass',20)
    rod('HandleStem',[1.07,1.02,z],[1.07,1.02,z+(-.02 if z<0 else .02)],.010,'VL_Brass',16)
    rod('Lever',[1.07,1.02,z+(-.02 if z<0 else .02)],[.965,1.02,z+(-.02 if z<0 else .02)],.009,'VL_Brass',16)
for y in [.28,1.11,1.95]:rod('Hinge',[.008,y-.055,0],[.008,y+.055,0],.012,'VL_Brass',16)

begin('entry_panel')
box('EntryLeaf',[0,1.12,0],[1.45,2.24,.08],'VL_Walnut',.005)
for i in range(24):box('EntryReed',[-.69+i*.06,1.12,-.045],[.032,2.15,.014],'VL_Walnut',.003)
rod('LongPull',[.53,.67,-.083],[.53,1.53,-.083],.010,'VL_Brass',20)

begin('relief_art')
box('Frame',[0,0,0],[1.74,1.06,.048],'VL_Walnut',.007)
box('PaperField',[0,0,-.028],[1.65,.97,.007],'VL_Paper',.002)
# Original plaster/brass relief: no scraped artwork or illegible fake lettering.
ball('ClayRelief',[-.34,.12,-.038],[.48,.51,.014],'VL_Clay',32,20)
ball('InkRelief',[.33,-.17,-.038],[.59,.27,.014],'VL_Ink',32,16)
for i in range(5):
    pts=[]
    for k in range(50):
        x=-.66+1.30*k/49;y=.075*math.sin(k/49*math.tau*.7)+.31-i*.052
        pts.append([x,y,-.046])
    tube('BrassContour',pts,.0018,'VL_Brass')


def leaf(name,base,direction,length,width,mat):
    a=Vector(base);d=Vector(direction).normalized()
    side=d.cross(Vector((0,1,0)))
    if side.length<.01:side=Vector((1,0,0))
    side.normalize();up=side.cross(d).normalized()
    verts=[];uvs=[];rows=[]
    for i in range(9):
        t=i/8;mid=a+d*length*t+up*.032*math.sin(math.pi*t)
        spread=width*.5*(math.sin(math.pi*t)**.7)
        if i in (0,8):
            # Each pointed end needs only one vertex, not three coincident
            # vertices and the zero-area triangles they create.
            rows.append([len(verts)]*3)
            verts.append(tuple(point(mid)));uvs.append((.5,t))
        else:
            row=[]
            for j in [-1,0,1]:
                p=mid+side*j*spread-up*(abs(j)*.010*math.sin(math.pi*t))
                row.append(len(verts));verts.append(tuple(point(p)));uvs.append((.5+.5*j,t))
            rows.append(row)
    faces=[]
    for i in range(8):
        lo,hi=rows[i],rows[i+1]
        for face in [(lo[0],lo[1],hi[1],hi[0]),(lo[1],lo[2],hi[2],hi[1])]:
            faces.append(tuple(dict.fromkeys(face))) # pointed ends become triangles
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(verts,[],faces);mesh.update()
    ob=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(ob);register(ob,name,mat)
    layer=mesh.uv_layers.new(name='UVMap')
    for p in mesh.polygons:
        p.use_smooth=True
        for loop in p.loop_indices:layer.data[loop].uv=uvs[mesh.loops[loop].vertex_index]

begin('plant_large')
lathe('Planter',[0,0,0],[(0,.245),(.025,.267),(.52,.318),(.58,.32),(.595,.309),(.578,.291),(.55,.294)],'VL_CeramicDark',40)
lathe('Soil',[0,.555,0],[(0,.288),(.009,.288)],'VL_Soil',32)
tube('Trunk',[[0,.56,0],[.025,1.12,.015],[-.01,1.68,0],[.09,2.27,.01]],.018,'VL_Walnut')
for i in range(14):
    a=i*2.39996;y=.93+i*.084
    end=[math.cos(a)*(.36+.12*(i%3)),y+.19,math.sin(a)*(.36+.12*(i%3))]
    tube('Branch',[[0,y-.11,0],[end[0]*.5,y+.03,end[2]*.5],end],.005,'VL_Walnut')
    for j in range(7):
        t=.20+j*.115;p=[end[0]*t,y+.13*t,end[2]*t]
        for side in [-1,1]:
            ang=a+side*.85
            leaf('LanceolateLeaf',p,[math.cos(ang),.30+.06*(j%2),math.sin(ang)],.18+.04*(j%2),.079,'VL_LeafLight' if (i+j)%3==0 else 'VL_Leaf')

begin('garden_tree')
for original in PROTOTYPES['plant_large']:
    copy=original.copy();copy.data=original.data.copy()
    bpy.context.collection.objects.link(copy)
    copy.matrix_world=Matrix.Scale(1.55,4) @ original.matrix_world
    copy.name='garden_tree__'+str(original.get('source_id','detail'))
    CURRENT.append(copy)

begin('coffee_props')
box('Hardcover',[.22,.025,.12],[.28,.05,.22],'VL_BookGreen',.004)
box('Pages',[.22,.029,.119],[.265,.031,.212],'VL_Paper',.002)
box('SecondBook',[.19,.058,.13],[.26,.025,.20],'VL_BookOchre',.003)
small_vase('SmallVase',[-.35,0,-.10],'VL_Ceramic')
lathe('Bowl',[.15,0,-.22],[(0,.057),(.007,.07),(.042,.103),(.063,.108),(.065,.098),(.05,.079),(.018,.03)],'VL_CeramicDark',32)
for i in range(3):ball('Fruit',[.11+.032*i,.035,-.21],[.045,.04,.045],'VL_Clay',16,10)

begin('dining_props')
small_vase('Centerpiece',[0,0,0],'VL_CeramicDark')
for i in range(4):
    a=i*1.6;end=[math.cos(a)*.10,.65+(.1 if i%2 else 0),math.sin(a)*.10]
    tube('Stem',[[0,.28,0],end],.002,'VL_Leaf')
    for t in [.5,.7,.85]:leaf('Sprig',[end[0]*t,end[1]*t,end[2]*t],[math.cos(a+.8),.3,math.sin(a+.8)],.13,.044,'VL_LeafLight')
for side,z in [(-1,-.42),(1,.42)]:
    for x in [-.93,0,.93]:
        lathe('Plate',[x,.005,z],[(0,.087),(.004,.106),(.012,.131),(.022,.13),(.026,.12),(.014,.09),(.012,.012)],'VL_Ceramic',32)
        box('FoldedNapkin',[x,.035,z],[.115,.018,.135],'VL_FabricOat',.003)
        rod('Knife',[x+.17,.028,z-.06],[x+.17,.028,z+.065],.0025,'VL_Brass',10)
        rod('ForkStem',[x-.17,.028,z-.06],[x-.17,.028,z+.04],.0025,'VL_Brass',10)
        for j in range(3):rod('ForkTine',[x-.177+j*.007,.028,z+.038],[x-.177+j*.007,.028,z+.078],.0014,'VL_Brass',6)
        lathe('WaterGlass',[x+.22,.006,z-.14*side],[(0,.037),(.004,.04),(.125,.039),(.130,.036),(.125,.032),(.012,.032)],'VL_Glass',24)

begin('garden')
box('Courtyard',[-9.45,-.13,.3],[2.70,.20,10.8],'VL_Stone',.01)
box('ExteriorNorth',[-4.7,-.13,-4.08],[8.6,.20,1.95],'VL_Stone',.01)
box('PerimeterWest',[-10.80,.85,.2],[.16,1.8,11.2],'VL_Plaster',.005)
box('PerimeterNorth',[-6.7,.85,-5.33],[8.2,1.8,.16],'VL_Plaster',.005)
for z in [-1.9,2.9]:
    box('RaisedPlanter',[-10.25,.22,z],[.74,.55,2.0],'VL_Stone',.03)
    box('SoilBed',[-10.25,.502,z],[.65,.016,1.88],'VL_Soil',.0)
    for i in range(35):
        base=[-10.25+random.uniform(-.22,.22),.52,z+random.uniform(-.85,.85)]
        ang=random.random()*math.tau
        leaf('GardenLeaf',base,[math.cos(ang),1,math.sin(ang)],random.uniform(.32,.55),.10,'VL_Leaf' if i%3 else 'VL_LeafLight')
for i in range(45):
    x=-10.15+random.uniform(-.30,.30);z=-3.9+random.uniform(-.28,.28)
    ball('Pebble',[x,.008,z],[.075,.047,.055],'VL_Stone',12,8)
# A low exterior pool/bench lends depth without adding an entire fake skyline.
box('StoneBench',[-9.57,.32,4.48],[1.28,.08,.42],'VL_Stone',.02)
for x in [-10.0,-9.15]:box('BenchLeg',[x,.15,4.48],[.11,.3,.36],'VL_BlackMetal',.004)

# Authoring layout is complete and individually editable; library geometry is hidden.
layout=bpy.data.collections.new('PLAYABLE_WING_LAYOUT');scene.collection.children.link(layout)
source_collection=bpy.data.collections.new('EDITABLE_ASSET_LIBRARY');scene.collection.children.link(source_collection)
for items in PROTOTYPES.values():
    for ob in items:
        for c in list(ob.users_collection):c.objects.unlink(ob)
        source_collection.objects.link(ob)
source_collection.hide_render=True
source_collection.hide_viewport=True

def place_source(asset,pos=(0,0,0),yaw=0,label=None):
    parent=bpy.data.objects.new(label or asset,None);layout.objects.link(parent)
    parent.location=point(pos);parent.rotation_euler.z=math.radians(yaw)
    parent['asset_id']=asset
    for original in PROTOTYPES[asset]:
        copy=original.copy();copy.data=original.data
        layout.objects.link(copy);copy.parent=parent
        copy.matrix_parent_inverse=Matrix.Identity(4)
        copy.matrix_basis=original.matrix_world.copy()
    return parent
for group in SPEC['visual_groups']:place_source(group)
for row in SPEC['instances']:place_source(row['asset'],row['position'],row['yaw_degrees'],row['id'])
place_source('door_leaf',SPEC['dynamic_door']['hinge'],0,'p.entry_leaf')
# Pack real material maps so the generated .blend can be opened outside the cache.
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'villa_living.generated.blend'),compress=True)

helper_spec=importlib.util.spec_from_file_location('embed_gltf',ROOT/'tools/art/embed_gltf.py')
helper=importlib.util.module_from_spec(helper_spec);helper_spec.loader.exec_module(helper)
entries=[]

def export(name,items,material_library=False):
    temp=bpy.data.collections.new('EXPORT_'+name);scene.collection.children.link(temp)
    copies=[]
    for original in items:
        copy=original.copy();copy.data=original.data.copy();copy.parent=None
        copy.matrix_world=original.matrix_world.copy();temp.objects.link(copy)
        if not material_library:
            for i,m in enumerate(copy.data.materials):
                if m and m.name in SPEC['material_bindings']:
                    binding=SPEC['material_bindings'][m.name]
                    placeholder=bpy.data.materials.get('PLACEHOLDER__'+m.name)
                    if placeholder is None:
                        placeholder=flat_material('PLACEHOLDER__'+m.name,tuple(binding['tint']),binding['roughness'])
                        placeholder['runtime_material_binding']=m.name
                    copy.data.materials[i]=placeholder
        copies.append(copy)
    # Preserve shell/floor names for dimensional checks; merge reusable props by material.
    if name not in ['shell','surfaces']:
        grouped={}
        for ob in copies:grouped.setdefault(ob.data.materials[0].name,[]).append(ob)
        copies=[]
        for mat,group in grouped.items():
            bpy.ops.object.select_all(action='DESELECT')
            for ob in group:ob.select_set(True)
            bpy.context.view_layer.objects.active=group[0]
            if len(group)>1:bpy.ops.object.join()
            joined=bpy.context.object;joined.name=name+'__'+mat.replace('PLACEHOLDER__','')
            copies.append(joined)
    bpy.ops.object.select_all(action='DESELECT')
    for ob in copies:ob.select_set(True)
    glb=SOURCE/(name+'.glb')
    bpy.ops.export_scene.gltf(filepath=str(glb),export_format='GLB',use_selection=True,
        export_animations=False,export_extras=True,export_apply=True,
        export_image_format='AUTO',export_jpeg_quality=87,export_cameras=False,export_lights=False)
    output=OUT/(name+'.gltf');doc=helper.write(glb,output)
    # Exporter keeps placeholder names disambiguated internally. Canonical binding names
    # are serialized back so Godot can replace them with the shared PBR resources.
    if not material_library:
        if name in ['shell', 'surfaces']:
            expected = {r['id'] for r in SPEC['geometry'] if r['group'] == name}
            for node in doc.get('nodes', []):
                source_id = node.get('extras', {}).get('source_id')
                if 'mesh' in node and source_id in expected:
                    node['name'] = name + '__' + source_id
        for m in doc.get('materials',[]):
            if m.get('name','').startswith('PLACEHOLDER__'):m['name']=m['name'][len('PLACEHOLDER__'):]
        output.write_text(json.dumps(doc,ensure_ascii=False,separators=(',',':'),sort_keys=True)+'\n')
    triangles=0
    for mesh in doc.get('meshes',[]):
        for p in mesh['primitives']:
            if p.get('mode',4)!=4:raise ValueError('nontriangle primitive '+name)
            triangles+=doc['accessors'][p.get('indices',p['attributes']['POSITION'])]['count']//3
    entries.append({'id':name,'file':output.name,'type':'material_library' if material_library else 'geometry',
        'sha256':hashlib.sha256(output.read_bytes()).hexdigest(),'bytes':output.stat().st_size,
        'meshes':len(doc.get('meshes',[])),'nodes':len(doc.get('nodes',[])),
        'primitives':sum(len(m['primitives']) for m in doc.get('meshes',[])),
        'triangles':triangles,'embedded_images':len(doc.get('images',[])),
        'material_names':[m.get('name','') for m in doc.get('materials',[])]})
    print('VILLA_EXPORT',name,'bytes',output.stat().st_size,'triangles',triangles,'meshes',len(doc.get('meshes',[])),flush=True)
    for ob in list(temp.objects):bpy.data.objects.remove(ob,do_unlink=True)
    bpy.data.collections.remove(temp)
    if output.stat().st_size>SPEC['budget']['gltf_file_bytes']:
        raise ValueError('asset exceeds text delivery/budget limit: '+name)

for name,items in PROTOTYPES.items():export(name,items)
# Tiny planes retain the physically based material; never instance them in the map.
for family,mat in CATALOG.items():
    bpy.ops.mesh.primitive_plane_add(size=1)
    plane=bpy.context.object;plane.data.materials.append(mat)
    export('material_'+family,[plane],True)
    bpy.data.objects.remove(plane,do_unlink=True)
source_paths=[SPEC_PATH,ROOT/'tools/art/build_villa_living.py',ROOT/'tools/art/villa_book_layout.py',ROOT/'tools/art/villa_cushion_panels.py',ROOT/'tools/art/villa_bentwood_uv.py',ROOT/'tools/art/villa_wood_rod_uv.py',ROOT/'tools/art/prepare_villa_textures.py',ROOT/'tools/art/embed_gltf.py',ROOT/'data/art/villa_texture_sources.json']
manifest={'version':1,'stage':SPEC['art_stage'],'units':'metre','runtime_up':'Y','runtime_north':'-Z',
 'blender_version':bpy.app.version_string,'generated_blend':'art_sources/villa_living.generated.blend',
 'binary_source_versioning':'not_yet_configured; generated source rebuildable; hand-edited files not overwritten',
 'source_sha256':{str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in source_paths},
 'texture_provenance':'data/art/villa_texture_sources.json','assets':entries,
 'geometry_origin':'Original project Blender authoring; no downloaded furniture/character model.',
 'layout_origin':'Redesigned for furnished sightlines and circulation, not an obligatory copy of old box maps.'}
(OUT/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
print('VILLA_BUILD_OK assets=%d runtime_bytes=%d'%(len(entries),sum(e['bytes'] for e in entries)),flush=True)
