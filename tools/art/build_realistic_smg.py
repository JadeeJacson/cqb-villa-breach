"""Build an original realistic compact SMG exterior for CQB Villa Breach.
Blender 4.5.3 LTS. No third-party meshes, textures, logos, or manufacturing data.
Runtime coordinates: +X right, +Y up, -Z muzzle; metres; identity roots.
Run: blender -b --factory-startup --python tools/art/build_realistic_smg.py -- PROJECT_ROOT DELIVERY_DIR
"""
import bpy, bmesh, base64, hashlib, json, math, os, re, sys
from pathlib import Path
from mathutils import Vector

args = sys.argv[sys.argv.index('--') + 1:]
ROOT = Path(args[0]).resolve()
DELIVERY = Path(args[1]).resolve() if len(args) > 1 else ROOT / '_smg_delivery'
OUT = ROOT / 'assets/models/weapons/realism_v1/smg'
OUT.mkdir(parents=True, exist_ok=True); DELIVERY.mkdir(parents=True, exist_ok=True)

bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
for c in list(bpy.data.collections):
    if c.name != 'Collection': bpy.data.collections.remove(c)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'; scene.unit_settings.scale_length = 1.0
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'; scene.cycles.samples = 24; scene.cycles.use_denoising = True
scene.render.resolution_x = 1280; scene.render.resolution_y = 720; scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = 'PNG'
scene.world.use_nodes = True
bg = scene.world.node_tree.nodes.get('Background'); bg.inputs['Color'].default_value = (.018,.023,.029,1); bg.inputs['Strength'].default_value = .35
scene.view_settings.look = 'AgX - Medium High Contrast'

# Runtime (Godot) xyz -> Blender xyz (+Z up, -Y is runtime -Z).
def cv(p): return Vector((p[0], -p[2], p[1]))
def clean(name): return re.sub(r'\.\d+$', '', name)

def make_tex(name, base, grain=0.035):
    img = bpy.data.images.new(name, width=256, height=256, alpha=True)
    px=[]
    for y in range(256):
        for x in range(256):
            n = (((x*37 + y*17 + (x*y)%31) % 97) / 96.0 - .5) * grain
            band = math.sin((x*0.19 + y*0.035))*grain*.22
            px.extend((max(0,min(1,base[0]+n+band)), max(0,min(1,base[1]+n+band)), max(0,min(1,base[2]+n+band)), 1))
    img.pixels = px
    path = DELIVERY / (name + '.png'); img.filepath_raw = str(path); img.file_format='PNG'; img.save()
    return img

def mat(name, color, metal=0, rough=.45, grain=.025):
    m=bpy.data.materials.new(name); m.use_nodes=True
    p=m.node_tree.nodes.get('Principled BSDF'); p.inputs['Metallic'].default_value=metal; p.inputs['Roughness'].default_value=rough
    img=make_tex(name.replace(' ','_'), color, grain)
    node=m.node_tree.nodes.new('ShaderNodeTexImage'); node.image=img
    m.node_tree.links.new(node.outputs['Color'], p.inputs['Base Color'])
    return m
STAMPED=mat('Stamped phosphate steel',(.075,.082,.086),.78,.34,.028)
EDGE=mat('Machined steel edges',(.19,.205,.215),.88,.25,.022)
POLY=mat('Moulded charcoal polymer',(.042,.048,.050),.08,.57,.033)
RUBBER=mat('Rubber butt and grip inlay',(.018,.021,.021),.0,.78,.026)
BLACK=mat('Deep mechanical recess',(.008,.010,.011),.2,.83,.016)
PIN=mat('Pins and controls',(.12,.13,.135),.82,.29,.018)

COLL=None; PARENT=None

def begin_collection(name):
    global COLL, PARENT
    COLL=bpy.data.collections.new(name); scene.collection.children.link(COLL); PARENT=None
    return COLL

def move_to_coll(o):
    for c in list(o.users_collection): c.objects.unlink(o)
    COLL.objects.link(o)
    if PARENT is not None: o.parent=PARENT
    return o

def finish(o,name,material=None,bevel=.001):
    o.name=name; move_to_coll(o)
    if material: o.data.materials.append(material)
    if bevel and o.type=='MESH':
        b=o.modifiers.new('Edge chamfer','BEVEL'); b.width=min(bevel,max(.00005,min(o.dimensions)*.18)); b.segments=2
        n=o.modifiers.new('Weighted normals','WEIGHTED_NORMAL'); n.keep_sharp=True; n.weight=40
    if o.type=='MESH':
        uv=o.data.uv_layers.new(name='UVMap') if not o.data.uv_layers else o.data.uv_layers.active
        # deterministic triplanar-like planar UV sufficient for microtexture breakup
        for poly in o.data.polygons:
            for li in poly.loop_indices:
                co=o.data.vertices[o.data.loops[li].vertex_index].co
                uv.data[li].uv=(co.x*5+0.5, co.z*5+0.5)
    return o

def empty(name,pos=(0,0,0),parent=None):
    o=bpy.data.objects.new(name,None); COLL.objects.link(o); o.location=cv(pos); o.empty_display_size=.012
    if parent is not None: o.parent=parent
    elif PARENT is not None: o.parent=PARENT
    return o

def box(name,pos,size,material=STAMPED,bevel=.001):
    bpy.ops.mesh.primitive_cube_add(size=1,location=cv(pos)); o=bpy.context.object
    o.dimensions=(size[0],size[2],size[1]); bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    return finish(o,name,material,bevel)

def cylinder(name,pos,r,depth,axis='Z',material=EDGE,n=24,bevel=.0004):
    bpy.ops.mesh.primitive_cylinder_add(vertices=n,radius=r,depth=depth,location=cv(pos)); o=bpy.context.object
    direction={'X':Vector((1,0,0)),'Y':Vector((0,0,1)),'Z':Vector((0,-1,0))}[axis]
    o.rotation_mode='QUATERNION'; o.rotation_quaternion=Vector((0,0,1)).rotation_difference(direction)
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    return finish(o,name,material,bevel)

def torus(name,pos,major,minor,axis='Z',material=STAMPED,major_segments=32,minor_segments=10):
    bpy.ops.mesh.primitive_torus_add(major_radius=major,minor_radius=minor,major_segments=major_segments,minor_segments=minor_segments,location=cv(pos))
    o=bpy.context.object
    direction={'X':Vector((1,0,0)),'Y':Vector((0,0,1)),'Z':Vector((0,-1,0))}[axis]
    o.rotation_mode='QUATERNION'; o.rotation_quaternion=Vector((0,0,1)).rotation_difference(direction)
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    return finish(o,name,material,.00015)

def prism(name,outline,xdepth,material=STAMPED,bevel=.001):
    # outline is [(y,z)] runtime side profile, extruded across X.
    n=len(outline); verts=[]
    for x in [-xdepth/2,xdepth/2]: verts.extend(cv((x,y,z)) for y,z in outline)
    faces=[tuple(range(n-1,-1,-1)),tuple(range(n,2*n))]
    faces += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    me=bpy.data.meshes.new(name+'_mesh'); me.from_pydata(verts,[],faces); me.update()
    bm=bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces)); bm.to_mesh(me); bm.free()
    o=bpy.data.objects.new(name,me); COLL.objects.link(o)
    return finish(o,name,material,bevel)

def rail(name, y, z0, z1, teeth=16):
    box(name+'_spine',(0,y-.002,(z0+z1)/2),(.020,.004,z1-z0),STAMPED,.00035)
    step=(z1-z0)/teeth
    for i in range(teeth):
        z=z0+(i+.5)*step
        box(f'{name}_tooth_{i:02d}',(0,y,z),(.030,.007,step*.56),EDGE,.00025)

def screw(name,pos,axis='X',r=.003):
    cylinder(name,pos,r,.0012,axis,PIN,12,.00015)
    cylinder(name+'_socket',tuple(a+b for a,b in zip(pos,{'X':(.0007,0,0),'Y':(0,.0007,0),'Z':(0,0,.0007)}[axis])),r*.42,.0015,axis,BLACK,6,.00005)

# ---------- core / semantic hierarchy ----------
begin_collection('SMG_core')
root=empty('SMG_Realistic_v1'); root['unit']='metre'; root['runtime_axes']='+X right, +Y up, -Z forward'; root['original_asset']=True
body=empty('WPN_Body',parent=root); body['role']='weapon body semantic root'
magroot=empty('WPN_Magazine',(0,-.045,-.075),parent=root); magroot['role']='detachable magazine root'
art_core=empty('ART_core',parent=body); art_fore=empty('ART_foreend',parent=body); art_furn=empty('ART_furniture',parent=body); art_optic=empty('ART_optic',parent=body); art_mag=empty('ART_magazine',parent=magroot)
PARENT=art_core
# stamped upper/lower receiver with stepped MP5-inspired but original outline
prism('StampedReceiverShell',[(.020,.150),(.095,.150),(.112,.115),(.112,-.095),(.088,-.132),(.025,-.132),(.010,-.090),(.010,.100)],.058,STAMPED,.0022)
cylinder('UpperTube',(0,.108,-.012),.034,.310,'Z',STAMPED,32,.0012)
box('LowerHousing',(0,.010,-.030),(.062,.105,.205),POLY,.003)
box('EjectionPortCut',(0.0305,.112,-.060),(.0015,.035,.083),BLACK,.0002)
box('EjectionPortBolt',(0.0314,.112,-.061),(.0010,.025,.050),EDGE,.0002)
for z in [-.105,-.050,.015,.072]: screw('ReceiverPin_'+str(z),(.032,.020,z),'X',.0032)
# selector and trigger guard as exterior game-readable details
cylinder('SelectorAxis',(0.033,.020,.010),.006,.002,'X',PIN,20)
box('SelectorLever',(0.034,.020,-.004),(.0025,.006,.027),PIN,.0004)
prism('TriggerGuard',[(-.005,-.022),(-.055,-.024),(-.073,-.005),(-.055,.014),(-.005,.014)],.009,PIN,.001)
prism('Trigger',[(-.010,-.003),(-.050,-.008),(-.056,.001),(-.018,.010)],.006,BLACK,.0005)
# charging handle is semantically movable and first-person visible
charge=empty('WPN_ChargeHandle',(0,.116,-.205),parent=body); PARENT=charge
cylinder('ChargingStem',(-.034,0,0),.0045,.050,'X',PIN,20)
cylinder('ChargingKnob',(-.060,0,0),.008,.017,'X',POLY,20)
# semantic anchors
PARENT=None
anchors={
'WPN_Grip_R':(0.018,-.010,.058),'WPN_Support_L':(-.022,.045,-.245),'WPN_Magwell':(0,.010,-.075),
'WPN_MagazineSeated':(0,-.045,-.075),'WPN_MagazineOut':(0,-.295,-.075),'WPN_Muzzle':(0,.100,-.405),
'WPN_StockContact':(0,.055,.305),'WPN_SightRear':(0,.172,.045),'WPN_SightFront':(0,.172,-.340),
'WPN_OpticSocket':(0,.158,-.025),'WPN_EjectionPort':(.031,.112,-.060)}
for n,p in anchors.items(): empty(n,p,parent=body)
empty('WPN_MagazineGrip',(-.023,-.065,-.010),parent=magroot)

# ---------- fore-end ----------
begin_collection('SMG_foreend'); PARENT=empty('SMG_foreend_module')
box('ForeendCore',(0,.072,-.260),(.072,.083,.180),POLY,.004)
for x in [-.037,.037]:
    box('ForeendRail_'+('L' if x<0 else 'R'),(x,.076,-.255),(.006,.052,.155),POLY,.001)
for i in range(5): box(f'ForeendRib_{i}',(0,.062,-.202-i*.027),(.076,.012,.010),RUBBER,.001)
cylinder('Barrel',(0,.102,-.345),.009,.135,'Z',EDGE,32)
cylinder('MuzzleCollar',(0,.102,-.392),.014,.030,'Z',STAMPED,32)
cylinder('MuzzleOpening',(0,.102,-.408),.0055,.003,'Z',BLACK,24,.0001)
# front sight hood and post
torus('FrontSightHood',(0,.157,-.338),.020,.0038,'Z',STAMPED,36,10)
box('FrontSightPost',(0,.150,-.338),(.004,.026,.004),PIN,.0003)
for x in [-.025,.025]: box('SightBrace_'+str(x),(x,.138,-.338),(.005,.045,.010),STAMPED,.0006)

# ---------- furniture ----------
begin_collection('SMG_furniture'); PARENT=empty('SMG_furniture_module')
# fixed polymer stock with strong top line and softened shoulder pad
prism('FixedStock',[(.060,.115),(.112,.145),(.118,.300),(-.042,.305),(-.095,.240),(-.085,.120),(-.030,.085)],.070,POLY,.005)
box('ButtPad',(0,.035,.309),(.074,.165,.018),RUBBER,.004)
# grip, finger swell and base cap
prism('PistolGrip',[(.005,.070),(-.150,.105),(-.188,.073),(-.172,.030),(-.020,.012)],.052,POLY,.004)
for i in range(4): box(f'GripGroove_{i}',(0,-.040-i*.026,.060+i*.006),(.054,.005,.035),RUBBER,.001)
box('GripBase',(0,-.175,.076),(.055,.014,.050),RUBBER,.002)
# stock reinforcement pins
for z in [.145,.255]: screw('StockPin_'+str(z),(.036,.065,z),'X',.0032)

# ---------- magazine ----------
begin_collection('SMG_magazine'); PARENT=empty('SMG_magazine_module')
# curved 30-round-style game magazine, exterior only
prism('CurvedMagazine',[(.000,.020),(-.020,.018),(-.205,-.004),(-.218,.020),(-.205,.052),(-.032,.055)],.034,STAMPED,.0025)
box('MagazineFeedBlock',(0,.012,.036),(.036,.030,.040),EDGE,.0012)
box('MagazineFloorplate',(0,-.212,.020),(.040,.012,.065),EDGE,.001)
for i in range(6): box(f'MagazineRib_{i}',(0,-.038-i*.026,.035-i*.003),(.035,.007,.045),PIN,.0005)

# ---------- iron sight + top rail module (not a duplicated reflex) ----------
begin_collection('SMG_optic'); PARENT=empty('SMG_iron_sight_module')
rail('ReceiverTopRail',.151,-.135,.110,18)
torus('RearApertureRing',(0,.173,.044),.012,.0035,'Z',STAMPED,36,10)
box('RearSightBase',(0,.151,.044),(.035,.020,.052),STAMPED,.001)
# low adapter shoe aligns shared optic identity root with WPN_OpticSocket
box('OpticDatumPad',(0,.155,-.025),(.026,.006,.040),EDGE,.0005)

collections=list(bpy.data.collections)
export_map={'core':'SMG_core','foreend':'SMG_foreend','furniture':'SMG_furniture','magazine':'SMG_magazine','optic':'SMG_optic'}
report={'schema':1,'blender':bpy.app.version_string,'unit':'metre','runtime_axes':'+X right, +Y up, -Z forward','source':'original procedural exterior; reference used only for silhouette direction','modules':{}}

def export_collection(stem, cname):
    coll=bpy.data.collections[cname]
    bpy.ops.object.select_all(action='DESELECT')
    for o in coll.all_objects: o.select_set(True)
    roots=[o for o in coll.all_objects if o.parent is None]
    if roots: bpy.context.view_layer.objects.active=roots[0]
    path=OUT/(stem+'.gltf')
    bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLTF_SEPARATE',use_selection=True,export_yup=True,export_animations=False,export_extras=True,export_apply=True,export_cameras=False,export_lights=False)
    doc=json.loads(path.read_text(encoding="utf-8"))
    for kind in ['buffers','images']:
        for item in doc.get(kind,[]):
            uri=item.get('uri','')
            if uri and not uri.startswith('data:'):
                p=OUT/uri; mime='application/octet-stream' if kind=='buffers' else 'image/png'
                item['uri']='data:'+mime+';base64,'+base64.b64encode(p.read_bytes()).decode(); p.unlink()
    for node in doc.get('nodes',[]):
        if 'name' in node: node['name']=clean(node['name'])
    path.write_text(json.dumps(doc,separators=(',',':')))
    tris=0
    for mesh in doc.get('meshes',[]):
        for prim in mesh.get('primitives',[]):
            acc=doc['accessors'][prim['indices']]; tris += acc['count']//3
    report['modules'][stem]={'mesh_count':len(doc.get('meshes',[])),'triangles':tris,'bytes':path.stat().st_size,'sha256':hashlib.sha256(path.read_bytes()).hexdigest()}

for stem,cname in export_map.items(): export_collection(stem,cname)
mesh_count=sum(v['mesh_count'] for v in report['modules'].values()); triangles=sum(v['triangles'] for v in report['modules'].values())
interface={
  'interface_version':'realism-smg-v1','unit':'metre','axes':{'source':'+X right, +Y forward, +Z up','runtime':'+X right, -Z forward, +Y up'},
  'origin':'original compact-SMG grip-region origin; not interchangeable with AK/AR','root_transform':'identity / scale 1','family':'smg',
  'anchors':{n:{'parent':'WPN_Body','position':list(p),'rotation_quaternion_xyzw':[0,0,0,1]} for n,p in anchors.items()},
  'magazine_installed':[0,-.045,-.075],'display_pull_vector':[0,-1,0],'display_pull_distance':.25,
  'display_path_scope':'art separation only; not assembly or real-world operating instruction',
  'mesh_count':mesh_count,'triangles':triangles,'modules':[k+'.gltf' for k in export_map],
  'appearance_notes':'original realistic compact SMG exterior: stamped receiver, fixed polymer stock, short ribbed fore-end, curved detachable magazine; no trademarks',
  'capabilities':{'detachable_magazine':'supported','casing_ejection':'supported','optic_mount':'supported','visible_charge_handle':'supported','stock_contact':'supported','support_hand':'supported','iron_sights':'supported'},
  'attachment_slots':{'optic':{'anchor':'WPN_OpticSocket','default':'none','compatible':['none','sq01_frameless','sq02_thinframe']}},
  'effects':{'casing_ejection_anchor':'WPN_EjectionPort','ejection_local_direction':[1,0,0]},
  'fps_candidate':{'fov_deg':72.0,'ads_time_s':.145,'eye_relief_m':.120,'reload_type':'detachable_box_straight_insert','reload_commit_marker':'mag_seat','empty_action':'charge_handle','status':'adapter-preparation; visual hand fit pending'},
  'reference_rights':'user-provided third-party game screenshots used only as visual direction; screenshots, logos, markings and extracted assets are not redistributed'
}
interface['anchors']['WPN_MagazineGrip']={'parent':'WPN_Magazine','position':[-.023,-.065,-.010],'rotation_quaternion_xyzw':[0,0,0,1]}
(OUT/'interface.json').write_text(json.dumps(interface,indent=2))
(OUT/'build-report.json').write_text(json.dumps(report,indent=2))

# Editable native source outside repo, plus restrained real-geometry QA renders.
bpy.ops.wm.save_as_mainfile(filepath=str(DELIVERY/'CQB_Realistic_SMG_v1.generated.blend'))
# Stage modules at runtime authored transforms, then render useful inspection angles.
for c in bpy.data.collections:
    c.hide_render = c.name not in export_map.values()
mag_preview_root=next(o for o in bpy.data.collections['SMG_magazine'].objects if o.parent is None)
mag_preview_root.location=cv((0,-.045,-.075))
scene.view_settings.look='AgX - Medium High Contrast'; scene.view_settings.exposure=-0.45
# floor and lights in a non-export preview collection
stage=bpy.data.collections.new('SMG_QA_stage_not_exported'); scene.collection.children.link(stage)
def relink(o):
    for c in list(o.users_collection): c.objects.unlink(o)
    stage.objects.link(o); return o
bpy.ops.mesh.primitive_plane_add(size=5,location=(0,0,-.222)); floor=relink(bpy.context.object)
fm=bpy.data.materials.new('QA slate'); fm.diffuse_color=(.035,.043,.050,1); floor.data.materials.append(fm)
for loc,energy,size in [((1.2,-1.4,1.4),95,1.6),((-1.0,.4,.8),70,1.2),((.2,1.0,1.8),55,1.0)]:
    bpy.ops.object.light_add(type='AREA',location=loc); l=relink(bpy.context.object); l.data.energy=energy; l.data.shape='DISK'; l.data.size=size
    l.rotation_euler=(Vector((0,0,0))-l.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.object.camera_add(); cam=relink(bpy.context.object); scene.camera=cam; cam.data.type='ORTHO'; cam.data.ortho_scale=.98; cam.data.clip_start=.02
views={'right':((1.10,-.02,.16),(0,0,.015)),'left':((-1.10,-.02,.16),(0,0,.015)),'top34':((.78,-.65,.62),(0,0,.02)),'fps':((.11,-.37,.25),(0,.24,.10))}
for name,(loc,target) in views.items():
    if name=='fps': cam.data.type='PERSP'; cam.data.lens=58
    else: cam.data.type='ORTHO'; cam.data.ortho_scale=.98
    cam.location=loc; cam.rotation_euler=(Vector(target)-cam.location).to_track_quat('-Z','Y').to_euler(); scene.render.filepath=str(DELIVERY/(name+'.png')); bpy.ops.render.render(write_still=True)
print('SMG_BUILD_DONE',json.dumps({'mesh_count':mesh_count,'triangles':triangles,'output':str(OUT),'delivery':str(DELIVERY)}))
