"""Build an original realistic service pistol exterior for CQB Villa Breach.
Blender 4.5.3 LTS. No third-party meshes, textures, logos, or manufacturing data.
Runtime coordinates: +X right, +Y up, -Z muzzle; metres; identity roots.
Run: blender -b --factory-startup --python tools/art/build_realistic_smg.py -- PROJECT_ROOT DELIVERY_DIR
"""
import bpy, bmesh, base64, hashlib, json, math, os, re, sys
from pathlib import Path
from mathutils import Vector

args = sys.argv[sys.argv.index('--') + 1:]
ROOT = Path(args[0]).resolve()
DELIVERY = Path(args[1]).resolve() if len(args) > 1 else ROOT / '_pistol_delivery'
OUT = ROOT / 'assets/models/weapons/realism_v1/pistol'
OUT.mkdir(parents=True, exist_ok=True); DELIVERY.mkdir(parents=True, exist_ok=True)

bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
for c in list(bpy.data.collections):
    if c.name != 'Collection': bpy.data.collections.remove(c)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'; scene.unit_settings.scale_length = 1.0
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'; scene.cycles.samples = 16; scene.cycles.use_denoising = True
scene.render.resolution_x = 1280; scene.render.resolution_y = 720; scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = 'PNG'
scene.world.use_nodes = True
bg = scene.world.node_tree.nodes.get('Background'); bg.inputs['Color'].default_value = (.018,.023,.029,1); bg.inputs['Strength'].default_value = .35
scene.view_settings.look = 'AgX - Medium High Contrast'

# Runtime (Godot) xyz -> Blender xyz (+Z up, -Y is runtime -Z).
def cv(p): return Vector((p[0], -p[2], p[1]))
def clean(name): return re.sub(r'\.\d+$', '', name)

def make_tex(name, base, grain=0.035):
    img = bpy.data.images.new(name, width=64, height=64, alpha=True)
    px=[]
    for y in range(64):
        for x in range(64):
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
STAMPED=mat('Stamped phosphate steel',(.22,.235,.25),.78,.34,.028)
EDGE=mat('Machined steel edges',(.34,.36,.38),.88,.25,.022)
POLY=mat('Moulded charcoal polymer',(.14,.155,.16),.08,.57,.033)
RUBBER=mat('Rubber butt and grip inlay',(.075,.08,.08),.0,.78,.026)
BLACK=mat('Deep mechanical recess',(.025,.03,.035),.2,.83,.016)
PIN=mat('Pins and controls',(.22,.24,.25),.82,.29,.018)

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

# Original exterior only. The proportions/animation travel are art parameters,
# not dimensions for manufacturing. No chamber, firing mechanism or internals.

def cut(obj, cutter):
    bpy.context.view_layer.objects.active=obj
    m=obj.modifiers.new('Exterior opening','BOOLEAN'); m.operation='DIFFERENCE'; m.solver='EXACT'; m.object=cutter
    # Boolean before bevel, so aperture edges receive the same chamfer.
    bpy.ops.object.modifier_move_up(modifier=m.name)
    bpy.ops.object.modifier_move_up(modifier=m.name)
    bpy.ops.object.modifier_apply(modifier=m.name)
    bpy.data.objects.remove(cutter,do_unlink=True)

def guard(name, outer, inner, width, material):
    # A true open ring, not a filled trigger-guard polygon.
    n=len(outer); vs=[]
    for x in [-width/2,width/2]:
        for loop in [outer,inner]: vs.extend(cv((x,y,z)) for y,z in loop)
    fs=[]
    for i in range(n):
        j=(i+1)%n
        fs.extend([(i,j,n+j,n+i),(2*n+i,3*n+i,3*n+j,2*n+j),
                   (i,2*n+i,2*n+j,j),(n+i,n+j,3*n+j,3*n+i)])
    me=bpy.data.meshes.new(name); me.from_pydata(vs,[],fs); me.update()
    bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(me);bm.free()
    o=bpy.data.objects.new(name,me);COLL.objects.link(o);return finish(o,name,material,.0008)

begin_collection('Pistol')
root=empty('Pistol_Realistic_v1'); body=empty('WPN_Body',parent=root)
frame=empty('ART_frame',parent=body); PARENT=frame
frame_shell=prism('PolymerFrame',[(.021,.042),(.021,-.140),(.006,-.146),(-.005,-.140),(-.006,-.076),(-.015,-.030),(-.036,-.015),(-.038,.019),(-.020,.033)],.031,POLY,.0022)
for side in [-1,1]:
    cut(frame_shell,cylinder('CUT_ThumbRest',(side*.020,-.017,.010),.013,.012,'X',BLACK,32,0))
grip=prism('SculptedGrip',[(-.010,.034),(-.041,.029),(-.111,.061),(-.121,.050),(-.117,.014),(-.047,-.010),(-.012,-.008)],.030,POLY,.003)
# Visible hollow grip mouth; no internal operating geometry.
cut(grip,prism('CUT_Magwell',[(-.025,.010),(-.130,.057),(-.132,.025),(-.030,-.008)],.021,BLACK,0))
prism('Beavertail',[(.018,.040),(.017,.054),(.011,.059),(.005,.045),(.000,.027),(.009,.022)],.034,POLY,.001)
guard('OpenTriggerGuard',[(.007,-.076),(-.028,-.080),(-.041,-.064),(-.037,-.029),(-.008,-.021),(.006,-.030)],[(.000,-.068),(-.025,-.071),(-.032,-.060),(-.029,-.036),(-.009,-.030),(-.001,-.036)],.025,POLY)
# Bilateral thumb recess accent and grip pads, clean unbranded surfaces.
for side in [-1,1]:
    x=side*.0156
    p=box('GripInset_'+str(side),(x,-.073,.028),(.0014,.067,.028),RUBBER,.0003)
    p.rotation_euler.x=math.radians(-18)
    # Recessed micro checkering represented by low-relief geometric rows.
    dots=[]
    for r in range(12):
        for c in range(5):
            y=-.043-r*.0052; z=.013+r*.00155+c*.0042
            o=box('GripStipple',(side*.01635,y,z),(.0007,.0013,.0014),POLY,0); dots.append(o)
    bpy.ops.object.select_all(action='DESELECT')
    for o in dots:o.select_set(True)
    bpy.context.view_layer.objects.active=dots[0];bpy.ops.object.convert(target='MESH');bpy.ops.object.join();bpy.context.object.name='GripCheckering_'+str(side)
    for z,y in [(-.012,.003),(.024,-.018)]:cylinder('FramePin_'+str(side)+'_'+str(z),(side*.0162,y,z),.002,.001,'X',PIN,16,.0001)
# Integral underbarrel rail, not an optic rail duplicated by an attachment.
box('DustCoverRail',(0,-.002,-.116),(.029,.007,.055),POLY,.0005)
for z in [-.101,-.116,-.131]:box('AccessoryRailLand_'+str(z),(0,-.006,z),(.031,.003,.008),POLY,.0003)
# Trigger moves independently; no functional internal model.
trigger=empty('WPN_Trigger',(0,-.007,-.037),parent=body);PARENT=trigger
prism('CurvedTrigger',[(.000,0),(-.012,-.004),(-.023,.001),(-.025,.007),(-.014,.005),(-.001,.006)],.006,PIN,.0006)
box('TriggerSafetyFace',(0,-.014,-.003),(.002,.014,.002),BLACK,.0002)
PARENT=frame
release=empty('WPN_SlideRelease',(-.0167,.004,.003),parent=body);PARENT=release
box('SlideReleaseLever',(0,0,0),(.002,.005,.015),PIN,.0006)
for i in range(3):box('SlideReleaseGrip_'+str(i),(-.0012,.001,-.004+i*.003),(.001,.001,.001),EDGE,.0001)
PARENT=frame
box('MagazineRelease',(-.017,-.022,-.007),(.003,.008,.009),PIN,.0007)

slide=empty('WPN_Slide',parent=body); PARENT=slide
s=box('ChamferedSlideShell',(0,.036,-.050),(.028,.028,.190),STAMPED,.002)
# Right/top ejection opening and underside visual clearance.
cut(s,box('CUT_EjectionRight',(.011,.043,-.020),(.016,.019,.030),BLACK,0))
cut(s,box('CUT_EjectionTop',(.006,.052,-.020),(.023,.014,.030),BLACK,0))
cut(s,box('CUT_SlideUnderside',(0,.019,-.049),(.021,.012,.186),BLACK,0))
# Real shallow rear serrations cut into the steel, not floating stripes.
for side in [-1,1]:
    for i in range(8):
        cut(s,box('CUT_Serration',(side*.014,.034,.037-i*.0038),(.0018,.024,.0017),BLACK,0))
cut(s,cylinder('CUT_Muzzle',(0,.035,-.144),.009,.012,'Z',BLACK,40,0))
box('RearSlidePlate',(0,.035,.0456),(.020,.020,.001),BLACK,.001)
for i in range(5):box('RearPlateGroove_'+str(i),(0,.031+i*.002,.0463),(.015,.0007,.0005),PIN,.0001)
# Machined iron sights retain an actual notch; front dot stays unobscured.
for x in [-.006,.006]:box('RearNotchWing_'+str(x),(x,.055,.027),(.005,.010,.008),STAMPED,.0006)
box('RearSightFoot',(0,.050,.027),(.019,.003,.012),PIN,.0003)
for x in [-.006,.006]:box('RearWhiteDot_'+str(x),(x,.056,.0312),(.0014,.0014,.0004),EDGE,.0001)
box('FrontSightPost',(0,.055,-.128),(.0038,.009,.006),PIN,.0004)
GREEN=mat('Sight pale insert',(.52,.67,.36),.0,.48,.005)
box('FrontSightInsert',(0,.057,-.1248),(.0016,.002,.0004),GREEN,.0001)
# Low integrated slide optic shoe sized to the existing shared clamp family.
# Its root is the datum; the shared optic itself remains unmodified.
rail('SlideOpticRail',.052,-.002,.020,3)
optic=empty('WPN_OpticSocket',(0,.0555,.010),parent=slide)
empty('WPN_ChargeHandle',(0,.036,.033),parent=slide) # hand contact on slide, not a second moving writer
empty('WPN_EjectionPort',(.014,.044,-.020),parent=slide)
empty('WPN_SightRear',(0,.057,.027),parent=slide)
empty('WPN_SightFront',(0,.057,-.128),parent=slide)

barrel=empty('WPN_Barrel',parent=body);PARENT=barrel
cylinder('ExteriorBarrel',(0,.035,-.085),.0078,.128,'Z',EDGE,40,.0003)
# Visible dark endcap is not a modeled chamber or real bore specification.
cylinder('MuzzleRecess',(0,.035,-.1493),.0058,.0008,'Z',BLACK,40,.0001)
box('BarrelTopHood',(0,.043,-.020),(.019,.010,.027),EDGE,.0007)
empty('WPN_Muzzle',(0,.035,-.150),parent=barrel)
mag=empty('WPN_Magazine',(0,-.034,.003),parent=root);PARENT=mag
prism('MagazineShell',[(.005,.012),(-.070,.042),(-.084,.040),(-.085,.016),(-.004,-.013)],.021,STAMPED,.001)
prism('MagazineBasePad',[(-.078,.046),(-.090,.048),(-.094,.011),(-.084,.009)],.030,POLY,.0015)
for side in [-1,1]:
    for i in range(5):cylinder('MagazineWitness_'+str(side)+'_'+str(i),(side*.0107,-.023-i*.010,.011+i*.0035),.0008,.0006,'X',BLACK,12,.00005)
empty('WPN_MagazineGrip',(-.015,-.065,.025),parent=mag)
PARENT=None
anchors={
'WPN_Grip_R':('WPN_Body',[.016,-.045,.023]),
'WPN_Support_L':('WPN_Body',[-.020,-.043,.013]),
'WPN_Magwell':('WPN_Body',[0,-.112,.035]),
'WPN_MagazineSeated':('WPN_Body',[0,-.034,.003]),
'WPN_MagazineOut':('WPN_Body',[0,-.184,.060]),
'WPN_Muzzle':('WPN_Barrel',[0,.035,-.150]),
'WPN_ChargeHandle':('WPN_Slide',[0,.036,.033]),
'WPN_EjectionPort':('WPN_Slide',[.014,.044,-.020]),
'WPN_OpticSocket':('WPN_Slide',[0,.0555,.010]),
'WPN_SightRear':('WPN_Slide',[0,.057,.027]),
'WPN_SightFront':('WPN_Slide',[0,.057,-.128]),
'WPN_MagazineGrip':('WPN_Magazine',[-.015,-.065,.025])}
for n,(par,p) in anchors.items():
    if n not in bpy.data.objects:empty(n,p,parent=bpy.data.objects[par])

# Apply export modifiers to editable generated meshes and clean Boolean/bevel
# degeneracies before triangulation. No change to the validation tolerance.
cleanup_faces = 0
for o in list(COLL.all_objects):
    if o.type != 'MESH':continue
    bpy.context.view_layer.objects.active=o
    for modifier in list(o.modifiers):bpy.ops.object.modifier_apply(modifier=modifier.name)
    bm=bmesh.new();bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=1e-7)
    bmesh.ops.dissolve_degenerate(bm,edges=list(bm.edges),dist=1e-7)
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    tiny=[f for f in bm.faces if f.calc_area()<=1e-12]
    cleanup_faces+=len(tiny)
    bmesh.ops.delete(bm,geom=tiny,context='FACES')
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(o.data);bm.free();o.data.update()
    # Boolean topology must not smear normals across broad machined planes.
    # Flat triangle normals keep planar panels planar; bevel geometry is retained.
    for polygon in o.data.polygons:polygon.use_smooth=False
    o.data.normals_split_custom_set([(0,0,0)] * len(o.data.loops))
# Five semantic modules in four self-contained glTF resources; core owns anchors.
# All geometry and named empties exported; no fallback-generated anchors.
module_roots={'slide':slide,'barrel':barrel,'magazine':mag}
moving_meshes={o for r in module_roots.values() for o in r.children_recursive if o.type=='MESH'}
report_modules={}
def export_subset(stem, objects):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objects:o.select_set(True)
    bpy.context.view_layer.objects.active=objects[0]
    path=OUT/(stem+'.gltf')
    bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLTF_SEPARATE',use_selection=True,export_yup=True,export_animations=False,export_extras=True,export_apply=True,export_cameras=False,export_lights=False)
    doc=json.loads(path.read_text(encoding="utf-8"))
    for kind in ['buffers','images']:
        for item in doc.get(kind,[]):
            uri=item.get('uri','')
            if uri and not uri.startswith('data:'):
                p=OUT/uri;mime='application/octet-stream' if kind=='buffers' else 'image/png'
                item['uri']='data:'+mime+';base64,'+base64.b64encode(p.read_bytes()).decode();p.unlink()
    for node in doc.get('nodes',[]):
        if 'name' in node:node['name']=clean(node['name'])
    path.write_text(json.dumps(doc,separators=(',',':')))
    tris=sum(doc['accessors'][p['indices']]['count']//3 for m in doc.get('meshes',[]) for p in m['primitives'])
    report_modules[stem]={'meshes':len(doc.get('meshes',[])),'triangles':tris,'bytes':path.stat().st_size,'sha256':hashlib.sha256(path.read_bytes()).hexdigest()}
export_subset('core',[o for o in COLL.all_objects if o not in moving_meshes])
for stem,r in module_roots.items():
    # Selected mesh local transforms are already relative to semantic root.
    # Temporarily detach from nonselected semantic parent without changing locals.
    objects=[o for o in r.children_recursive if o.type=='MESH']
    parents={o:o.parent for o in objects}
    for o in objects:o.parent=None
    export_subset(stem,objects)
    for o in objects:o.parent=parents[o]
triangles=sum(m['triangles'] for m in report_modules.values())
mesh_count=sum(m['meshes'] for m in report_modules.values())
interface={
'interface_version':'realism-pistol-v1','unit':'metre','family':'pistol','root_transform':'identity / scale 1',
'axes':{'source':'+X right, +Y forward, +Z up','runtime':'+X right, +Y up, -Z muzzle'},
'anchors':{n:{'parent':par,'position':p,'rotation_quaternion_xyzw':[0,0,0,1]} for n,(par,p) in anchors.items()},
'magazine_installed':[0,-.034,.003],
'modules':{'frame':'ART_frame','slide':'WPN_Slide','barrel':'WPN_Barrel','magazine':'WPN_Magazine','controls':['WPN_Trigger','WPN_SlideRelease']},
'capabilities':{'detachable_magazine':'supported','casing_ejection':'supported','optic_mount':'supported','slide_reciprocation':'supported','empty_slide_lock':'supported','support_hand':'supported','iron_sights':'supported','stock_contact':'not_applicable: no stock','selector':'not_applicable: no visible selector'},
'attachment_slots':{'optic':{'anchor':'WPN_OpticSocket','default':'none','compatible':['none','sq01_frameless','sq02_thinframe'],'embedded':'not_applicable: no authored optic','mount':'integral slide rail, no duplicated shared rail'}},
'effects':{'muzzle':'WPN_Muzzle','ejection':'WPN_EjectionPort','ejection_local_direction':[1,0,0]},
'motion':{'slide_axis':[0,0,1],'slide_travel_m':.032,'cycle_s':.105,'barrel_visual_retraction_m':.004,'barrel_visual_drop_m':.0015,'scope':'exterior game animation only, no functional internals'},
'fps_candidate':{'status':'asset and component-motion preparation, not production integration','fov_deg':68,'ads_time_s':.13,'eye_relief_m':.30,'hand_pose':'pistol two-hand; V4 hand fitting pending','reload_type':'detachable_magazine_pistol','reload_commit':'mag_seat by authoritative Weapon','empty_action':'explicit slide_release after committed reload','whole_body_writer':'existing pose pipeline only'},
'mesh_count':mesh_count,'triangles':triangles,
'reference_rights':'user-provided game screenshots for visual direction only; not redistributed; no third-party mesh, texture, trademark or inscription copied'}
(OUT/'interface.json').write_text(json.dumps(interface,indent=2)+'\n')
report={'blender':bpy.app.version_string,'meshes':mesh_count,'triangles':triangles,'semantic_modules':5,'removed_zero_area_faces':cleanup_faces,'files':report_modules,'engine_import':'pending','visual_acceptance':'pending'}
(OUT/'build-report.json').write_text(json.dumps(report,indent=2)+'\n')
bpy.ops.wm.save_as_mainfile(filepath=str(DELIVERY/'CQB_Pistol_v1.generated.blend'))
print('PISTOL_BUILD_DONE',json.dumps(report))
