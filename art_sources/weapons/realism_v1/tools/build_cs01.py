"""CS-01: original fixed-stock compact SMG external game art.
Reference direction only; no marks, extracted meshes, functional internals or fabrication plans.
"""
import bpy,bmesh,math,json,pathlib,sys
from mathutils import Vector
sys.path.insert(0,str(pathlib.Path(__file__).resolve().parent))
import cs01_authoring_primitives as a
ROOT=pathlib.Path(__file__).resolve().parents[4];a.initialize('cs01',ROOT);a.mag.location=(0,.090,-.035)
box,profile,loft,grip_loft,cylinder,tube,cut,line,screw,empty=(getattr(a,n) for n in ('box','profile','loft','grip_loft','cylinder','tube','cut','line','screw','empty'))
a.mats['Graphite']=a.material('CSMetal',(.047,.054,.062),.53,.49,'metal')
a.mats['BlackPolymer']=a.material('CSPolymer',(.022,.026,.030),0,.67,'polymer')
a.mats['Edge']=a.material('CSSoftEdge',(.055,.063,.071),.42,.55)
def rail_box(name,p,s):
 bpy.ops.mesh.primitive_cube_add(size=1,location=p);o=bpy.context.object;o.name=name;o.dimensions=s
 bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 return a.finalize(o,'Graphite',.0004,N=1)
def pivot_part(node,object_,position):
 for v in object_.data.vertices:v.co-=Vector(position)
 object_.parent=node

a.active='receiver'
loft('RolledUpper',[(-.093,.021,.065,.024),(-.078,.024,.066,.026),(.108,.024,.066,.026),(.144,.022,.064,.024),(.154,.020,.061,.021)],n=24,shape=2.5,bev=.0008)
profile('CompactLower',[(-.081,.038),(.132,.038),(.131,-.010),(.060,-.014),(.037,-.001),(-.004,-.001),(-.034,.009),(-.081,.018)],.043,'Graphite',.0012)
cut(bpy.data.objects['CompactLower'],(0,.090,.008),(.027,.049,.060),'Open narrow magazine well')
for x in (-.017,.017):box('MagwellSide',(x,.090,.006),(.007,.052,.034),bev=.0009)
for y in (.061,.119):box('MagwellEnd',(0,y,.006),(.040,.007,.034),bev=.0009)
# Cosmetic right-side ejection recess and independently animated visible bolt surface.
cut(bpy.data.objects['RolledUpper'],(.024,.048,.066),(.014,.062,.019),'Visible ejection recess')
box('PortInterior',(.018,.048,.066),(.002,.058,.016),'BlackPolymer',.0003)
boltpos=(0,.048,.066);bolt=empty('WPN_Bolt',a.body,boltpos)
o=box('VisibleBoltSurface',(.020,.048,.066),(.002,.053,.013),'Steel',.0004);pivot_part(bolt,o,boltpos)
box('PortLowerLip',(.025,.048,.055),(.003,.064,.004),'Graphite',.0004)
for x in (-.023,.023):
 box('ReceiverPressedSeam',(x,.020,.046),(.002,.165,.004),'Graphite',.0004)
 for y,z in [(-.064,.025),(.036,.023),(.114,.025)]:screw('ReceiverPin',x,y,z,.0028)
selectorpos=(0,-.023,.024);selector=empty('WPN_Selector',a.body,selectorpos)
for x in (-.023,.023):
 screw('SelectorHub',x,-.023,.024,.004)
 o=profile('SelectorTab',[(-.026,.026),(-.015,.010),(-.009,.012),(-.020,.030)],.0035,'Steel',.0006)
 for v in o.data.vertices:v.co.x+=x
 pivot_part(selector,o,selectorpos)
box('MagazineReleaseButton',(.024,.069,.008),(.005,.013,.012),'Steel',.0008)
profile('MagazineReleasePaddle',[(.049,.006),(.061,.006),(.062,-.017),(.054,-.019)],.013,'Graphite',.0008)
line('TriggerGuard',[(0,.003,.008),(0,.006,-.022),(0,.017,-.032),(0,.042,-.032),(0,.055,-.020),(0,.057,.004)],.0027,'Graphite',12)
line('Trigger',[(0,.029,.010),(0,.029,-.006),(0,.035,-.020)],.0025,'Steel',10)
# Receiver-owned claw-style rail with visible seats. No rail is in the optic module.
for y in (-.046,.127):
 for x in (-.026,.026):box('RailClawSeat',(x,y,.097),(.007,.020,.038),'Graphite',.001)
 box('RailCrossSeat',(0,y,.110),(.057,.022,.011),'Graphite',.0008)
rail_box('ReceiverRailSpine',(0,.040,.115),(.029,.222,.008))
for j in range(21):rail_box('ReceiverRailLug',(0,-.065+j*.0105,.121),(.034,.006,.004))
# Drum-style rear aperture, deliberately distinct from the earlier tall rifle sight frames.
box('RearSightBase',(0,-.076,.102),(.029,.028,.018),'Steel',.0008)
tube('RearSightDrum',-.076,.017,.0125,.0060,.132,'Graphite',40)
for x in (-.016,.016):screw('RearSightPivot',x,-.076,.104,.0025)

a.active='furniture'
loft('FixedSolidStock',[(-.330,.023,.010,.068),(-.312,.027,.011,.069),(-.238,.024,.022,.052),(-.173,.019,.040,.032),(-.130,.019,.070,.035),(-.100,.023,.070,.035),(-.088,.024,.064,.024)],'BlackPolymer',24,3.6,.0018)
loft('StockButtpad',[(-.339,.024,.010,.069),(-.329,.024,.010,.069)],'Rubber',24,3.6,.001)
for z in [-.042+j*.012 for j in range(10)]:box('ButtpadTread',(0,-.341,z),(.040,.002,.0025),'Rubber',.0004)
for x in (-.021,.021):screw('StockInterfacePin',x,-.112,.038,.003)
# A generic sling loop on the right; no copied proprietary plate outline.
plate=profile('SlingPlate',[(-.282,-.005),(-.282,.020),(-.248,.020),(-.248,-.005)],.002,'Graphite',.0008)
for v in plate.data.vertices:v.co.x+=.026
line('SlingLoop',[(.027,-.272,.015),(.034,-.272,.015),(.034,-.258,.015),(.027,-.258,.015)],.0018,'Steel',10)
for y in (-.277,-.253):screw('SlingPlateScrew',.028,y,.007,.002)
for y in (-.288,-.243):screw('StockLeftPin',-.025,y,.018,.002)
grip_loft('CompactPistolGrip',[(-.125,.014,-.063,.018),(-.119,.018,-.061,.022),(-.070,.019,-.036,.024),(-.020,.018,-.008,.022),(.016,.014,.005,.019)],'BlackPolymer')
# Grip surface detail stays in deterministic material texture, avoiding floating decoration.

a.active='foreend'
hand=loft('ShortRibbedHandguard',[(.133,.028,.045,.029),(.153,.030,.045,.029),(.260,.026,.048,.026),(.290,.023,.053,.023)],'BlackPolymer',24,3.8,.0011)
cut(hand,(0,.215,.052),(.034,.183,.032),'Hollow handguard exterior')
for x in (-.030,.030):
 for z in (.034,.044,.054):cut(hand,(x,.200,z),(.007,.105,.0032),'Long recessed grip groove')
for y,w,z,h in [(.139,.030,.045,.031),(.287,.025,.053,.025)]:
 loft('HandguardCollar',[(y-.003,w,z,h),(y+.003,w,z,h)],'Graphite',20,3.5,.0005)
# Upper cocking tube and a side handle with a connected external stem.
cylinder('UpperCockingTube',(0,.207,.094),.009,.218,'Graphite','Y',28,.0004)
chargepos=(-.023,.164,.094);charge=empty('WPN_ChargeHandle',a.body,chargepos)
o=cylinder('ChargeHandleStem',(-.013,.164,.094),.003,.022,'Steel','X',16,.0003);pivot_part(charge,o,chargepos)
o=box('ChargeHandleKnob',(-.026,.164,.094),(.011,.020,.012),'Graphite',.0011);pivot_part(charge,o,chargepos)
cylinder('ShortBarrelExterior',(0,.328,.052),.0085,.102,'Steel','Y',28,.0004)
tube('FrontBarrelCollar',.307,.018,.012,.007,.052,'Graphite',28)
# Ring hood and central post: the aperture is genuinely open along +Y, not a side-facing cut.
profile('FrontSightPedestal',[(.296,.052),(.318,.052),(.316,.107),(.307,.123),(.297,.114)],.014,'Graphite',.0007)
tube('FrontSightHood',.307,.012,.0155,.0125,.132,'Steel',48)
cylinder('FrontSightPost',(0,.307,.125),.0014,.014,'Steel','Z',12,.0002)
tube('MuzzleCollar',.365,.010,.0105,.006,.052,'Graphite',28)
tube('MuzzleDevice',.379,.021,.0105,.0044,.052,'Steel',32)
for y in (.374,.382):cut(bpy.data.objects['MuzzleDevice'],(0,y,.060),(.007,.003,.006),'Generic cosmetic muzzle cut')

a.active='optic'
box('ReflexMount',(0,.035,.130),(.033,.048,.014),bev=.001)
box('ReflexWindowBase',(0,.046,.143),(.041,.025,.008),bev=.0009)
for x in (-.020,.020):box('ReflexWindowSide',(x,.050,.163),(.004,.012,.036),bev=.0008)
box('ReflexWindowTop',(0,.050,.182),(.042,.012,.004),bev=.0006)
box('ReflexLens',(0,.051,.164),(.036,.0007,.032),'Lens',.0003)
lens=a.mats['Lens'];lens.node_tree.nodes.get('Principled BSDF').inputs['Alpha'].default_value=.16;lens.surface_render_method='DITHERED'

a.active='magazine'
levels=18;n=16;vs=[];fs=[]
def section(t):return (.064-.235*t,.012*(1-.04*t),.0405*t*t,.019)
for j in range(levels):
 z,w,y,h=section(j/(levels-1))
 for i in range(n):
  ang=math.tau*i/n;cs=math.cos(ang);sn=math.sin(ang);vs.append((w*math.copysign(abs(cs)**.33,cs),y+h*math.copysign(abs(sn)**.28,sn),z))
fs=[tuple(range(n-1,-1,-1)),tuple(range((levels-1)*n,levels*n))]
for j in range(levels-1):
 for i in range(n):fs.append((j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i))
a.finalize(a.raw('NarrowCurvedMagazine',vs,fs),'Graphite',.0006)
for x in (-.012,.012):
 for k in (-1,1):
  pts=[]
  for j in range(14):
   t=.18+j*.058;z,w,y,h=section(t);pts.append((math.copysign(w+.0001,x),y+k*.010,z))
  line('MagazinePressedSeam',pts,.00045,'Graphite',8)
box('MagazineFloorplate',(0,.0405,-.174),(.027,.043,.005),'BlackPolymer',.0008)

anchors={'WPN_Grip_R':((.019,-.020,-.010),a.body),'WPN_Support_L':((-.025,.215,.025),a.body),'WPN_Magwell':((0,.090,.017),a.body),'WPN_MagazineSeated':(tuple(a.mag.location),a.body),'WPN_MagazineOut':((0,.090,-.300),a.body),'WPN_Muzzle':((0,.3895,.052),a.body),'WPN_StockContact':((0,-.341,.010),a.body),'WPN_SightRear':((0,-.076,.132),a.body),'WPN_SightFront':((0,.307,.132),a.body),'WPN_MagazineGrip':((-.017,.020,-.060),a.mag),'WPN_OpticSocket':((0,.025,.123),a.body),'WPN_EjectionPort':((.027,.048,.066),a.body)}
for name,(p,parent) in anchors.items():empty(name,parent,p)['interface_version']='realism-cs01-v1'
a.root['interface_version']='realism-cs01-v1';a.root['scope']='Original external game art candidate, not production';bpy.context.view_layer.update()
# Same triangulation strategy as the existing asset pipeline, with an explicit failure on degenerate output.
for o in a.objects:
 bm=bmesh.new();bm.from_mesh(o.data);bmesh.ops.triangulate(bm,faces=list(bm.faces),quad_method='BEAUTY',ngon_method='EAR_CLIP');bmesh.ops.dissolve_degenerate(bm,dist=1e-7,edges=list(bm.edges));bmesh.ops.triangulate(bm,faces=list(bm.faces),quad_method='BEAUTY',ngon_method='EAR_CLIP')
 for attempt in range(6):
  bad=[f for f in bm.faces if f.calc_area()<1e-12]
  if not bad:break
  for f in bad:
   if not f.is_valid or len(f.verts)!=3:continue
   verts=list(f.verts);mid=[v for v in verts if (verts[(verts.index(v)+1)%3].co-v.co).dot(verts[(verts.index(v)+2)%3].co-v.co)<0]
   if mid:bmesh.ops.dissolve_verts(bm,verts=[mid[0]],use_face_split=False,use_boundary_tear=False)
  bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=1e-7);bmesh.ops.triangulate(bm,faces=list(bm.faces),quad_method='BEAUTY',ngon_method='EAR_CLIP')
 if any(f.calc_area()<1e-12 for f in bm.faces):raise RuntimeError('Degenerate triangles '+o.name)
 bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(o.data);bm.free()
def cv(v):return [round(v[0],7),round(v[2],7),round(-v[1],7)]
def bounds(obs):
 pts=[o.matrix_world@v.co for o in obs for v in o.data.vertices];lo=[min(v[k] for v in pts) for k in range(3)];hi=[max(v[k] for v in pts) for k in range(3)];return {'min':lo,'max':hi,'size':[hi[k]-lo[k] for k in range(3)]}
meta={'interface_version':'realism-cs01-v1','family':'cs01','unit':'metre','axes':{'source':'+X right, +Y forward, +Z up','runtime':'+X right, -Z forward, +Y up'},'origin':'grip-region origin; independent art candidate','root_transform':'identity / scale 1','anchors':{k:{'parent':p.name,'position':cv(v),'rotation_quaternion_xyzw':[0,0,0,1]} for k,(v,p) in anchors.items()},'magazine_installed':cv(a.mag.location),'display_pull_vector':[0,-1,0],'display_pull_distance':.265,'display_path_scope':'game art separation preview only','mesh_count':len(a.objects),'triangles':sum(len(o.data.polygons) for o in a.objects),'modules':['core.gltf','foreend.gltf','furniture.gltf','magazine.gltf','optic.gltf'],'source_bounds':{'body':bounds([o for o in a.objects if o.parent!=a.groups['magazine']]),'magazine_seated':bounds([o for o in a.objects if o.parent==a.groups['magazine']])},'attachment_slots':{'optic':{'anchor':'WPN_OpticSocket','default':'none','compatible':['none','embedded','sq01_frameless','sq02_thinframe']}},'effects':{'casing_ejection_anchor':'WPN_EjectionPort','ejection_local_direction':[1,0,0]},'appearance_notes':'Original compact fixed-solid-stock SMG with short grooved handguard, ring front sight and narrow curved magazine. No copied marks or source textures.'}
(a.DEST/'interface.json').write_text(json.dumps(meta,indent=2)+'\n');
bpy.ops.wm.save_as_mainfile(filepath=str(a.SRC/'source/cs01.generated.blend'))
bpy.ops.object.select_all(action='SELECT');bpy.ops.export_scene.gltf(filepath=str(a.DEST/'whole.gltf'),export_format='GLTF_SEPARATE',use_selection=True,export_yup=True,export_extras=True,export_animations=False,export_image_format='AUTO')
print('CS01_BUILD_DONE',meta['mesh_count'],meta['triangles'])

# Convenience single-file import: no embedded optic; retain semantic hierarchy.
for o in bpy.context.selected_objects:
 if o.parent==a.groups['optic']:o.select_set(False)
bpy.ops.export_scene.gltf(filepath=str(a.DEST/'CS01-no-optic.glb'),export_format='GLB',use_selection=True,export_yup=True,export_extras=True,export_animations=False)

for o in a.objects:
 if o.parent==a.groups['optic']:o.hide_render=True;o.hide_set(True)
bpy.ops.wm.save_as_mainfile(filepath=str(a.SRC/'source/cs01.generated.blend'))
