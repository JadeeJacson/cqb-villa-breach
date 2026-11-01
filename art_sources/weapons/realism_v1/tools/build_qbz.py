"""QBZ-191-generation conventional rifle: original external game art.
Zone dimensions were measured off the producer's two reference screenshots
and transcribed into the constants below; the measurement record lives outside
this repository at F:/Dev/Projects/game-lab/blender/projects/qbz-rifle/ref/
(dimensions.json + silhouette.json) and is not a runtime input of this script.
No traced meshes, logos, proprietary textures, functional internals or
fabrication drawings.
"""
import bpy,bmesh,math,json,pathlib,sys
from mathutils import Vector
sys.path.insert(0,str(pathlib.Path(__file__).resolve().parent))
import weapon_art_primitives as a
ROOT=pathlib.Path(__file__).resolve().parents[4];a.initialize('qbz',ROOT)
box,profile,loft,grip_loft,cylinder,tube,cut,line,screw,empty=(getattr(a,n) for n in ('box','profile','loft','grip_loft','cylinder','tube','cut','line','screw','empty'))
a.mats['Graphite']=a.material('QBMetal',(.048,.054,.061),.58,.45,'metal')
a.mats['Steel']=a.material('QBSteel',(.105,.112,.120),.80,.36,'metal')
a.mats['BlackPolymer']=a.material('QBPolymer',(.0235,.0265,.0285),0,.64,'polymer')
a.mats['Rubber']=a.material('QBRubber',(.014,.0155,.016),0,.88)
a.mats['Edge']=a.material('QBSoftEdge',(.055,.061,.068),.45,.50)

RAIL_TOP=.0360
def rail_box(name,p,s):
 bpy.ops.mesh.primitive_cube_add(size=1,location=p);o=bpy.context.object;o.name=name;o.dimensions=s
 bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 return a.finalize(o,'Graphite',.0004,N=1)
def rail(name,y0,y1,width=RAIL_TOP,pitch=.0100,lugs=True):
 # Three-layer MIL-STD-1913 style spine: base pad, spine, cross lugs.
 rail_box(name+'Base',(0,(y0+y1)/2,width-.0155),(.030,y1-y0,.007))
 rail_box(name+'Spine',(0,(y0+y1)/2,width-.0090),(.024,y1-y0,.008))
 if lugs:
  n=int(round((y1-y0)/pitch))
  for j in range(n+1):rail_box(name+'Lug',(0,y0+j*pitch,width-.0025),(.0305,.0062,.005))
def pivot_part(node,object_,position):
 for v in object_.data.vertices:v.co-=Vector(position)
 object_.parent=node

# ---------------------------------------------------------------- receiver
a.active='receiver'
tube_body=loft('UpperReceiverTube',[(-.244,.0200,.0055,.0165),(-.232,.0215,.0050,.0170),(-.150,.0218,.0040,.0175),(-.030,.0218,.0040,.0175),(.020,.0205,.0050,.0160),(.034,.0190,.0055,.0150)],n=28,shape=2.9,bev=.0012)
# Right-side ejection/feed window with a recessed insert and a hinged cover.
cut(tube_body,(.027,-.028,.006),(.020,.086,.026),'Right side aperture')
box('PortRecess',(.0195,-.028,.006),(.0022,.082,.0225),'BlackPolymer',.0004)
cover=empty('WPN_DustCover',a.body,(.030,-.028,-.010))
o=box('SideCover',(.030,-.028,-.004),(.004,.086,.016),'Graphite',.0007);pivot_part(cover,o,(.030,-.028,-.010))
bolt=empty('WPN_Bolt',a.body,(.0,-.060,.006))
o=box('BoltVisibleSurface',(.0205,-.060,.006),(.0022,.070,.016),'Steel',.0004);pivot_part(bolt,o,(0,-.060,.006))
# Non-reciprocating side charging handle on the right.
charge_pos=(.030,-.100,.010);charge=empty('WPN_ChargeHandle',a.body,charge_pos)
o=box('ChargeHandleKnob',(.036,-.100,.010),(.016,.020,.017),'Graphite',.0015);pivot_part(charge,o,charge_pos)
o=cylinder('ChargeHandleShaft',(.027,-.100,.010),.0045,.020,'Steel','X',16,.0003);pivot_part(charge,o,charge_pos)
# Lower housing: grip frame, trigger group, integrated magwell.
lower=profile('LowerHousing',[(-.242,-.006),(.036,-.006),(.036,-.030),(.024,-.070),(-.040,-.073),(-.050,-.056),(-.140,-.058),(-.152,-.068),(-.228,-.064),(-.242,-.040)],.048,bev=.0016)
cut(lower,(0,-.008,-.040),(.056,.090,.090),'Open detachable magazine well')
for x in (-.0245,.0245):box('MagwellWall',(x,-.008,-.036),(.006,.090,.062),bev=.0012)
box('MagwellBridgeRear',(0,-.055,-.040),(.048,.014,.055),bev=.001)
box('MagwellBridgeFront',(0,.042,-.040),(.048,.012,.050),bev=.001)
box('MagazineRelease',(-.027,-.050,-.026),(.006,.020,.014),bev=.001)
box('MagazineReleasePaddle',(-.030,-.060,-.026),(.004,.012,.009),'BlackPolymer',.0006)
for x in (-.0265,.0265):
 box('MagwellCheekPin',(x,-.008,-.062),(.004,.014,.006),'Steel',.0004)
# Trigger guard and trigger: cosmetic silhouettes only.
# Trigger guard: broad flat strap loop built from three solid beams.
box('TriggerGuardFront',(0,-.068,-.066),(.020,.012,.032),'Graphite',.0016)
box('TriggerGuardBottom',(0,-.110,-.082),(.019,.086,.007),'Graphite',.0016)
box('TriggerGuardRear',(0,-.152,-.067),(.020,.012,.036),'Graphite',.0016)
line('Trigger',[(0,-.098,-.052),(0,-.096,-.064),(0,-.090,-.070)],.0026,'Steel',10)
# Ambidextrous selector above the grip.
selector_pos=(0,-.182,-.020);selector=empty('WPN_Selector',a.body,selector_pos)
for x in (-.0245,.0245):
 o=profile('SelectorLever',[(-.204,-.028),(-.196,-.014),(-.176,-.010),(-.172,-.018),(-.190,-.024)],.0045,'Steel',.0006)
 for v in o.data.vertices:v.co.x+=x
 pivot_part(selector,o,selector_pos)
 screw('SelectorPivot',x,-.182,-.020,.0042)
# Top rail, raised rear sight housing and the receiver shell.
rail('ReceiverRail',-.176,.030)
# Raised flip-up rear sight measured at y -54..-30 mm, apex z +70 mm.
box('RearSightBase',(0,-.042,RAIL_TOP+.0055),(.030,.040,.009),'Graphite',.0008)
for x in (-.0115,.0115):
 box('RearSightEar',(x,-.042,RAIL_TOP+.0145),(.0045,.034,.010),'Graphite',.0005)
profile('RearApertureBlade',[(-.0535,.0480),(-.0295,.0480),(-.0300,.0700),(-.0390,.0700),(-.0470,.0680),(-.0535,.0570)],.0026,'Graphite',.0004)
cut(bpy.data.objects['RearApertureBlade'],(0,-.0400,.0620),(.020,.0090,.0060),'Rear aperture ring')
cylinder('RearSightHinge',(0,-.052,RAIL_TOP+.0085),.0032,.026,'Steel','X',16,.0003)
box('RearSightLatch',(0,-.026,RAIL_TOP+.0090),(.012,.010,.0075),'Steel',.0004)
# Housing pins and a rear sling mount.
for x in (-.0245,.0245):
 for y,z in ((-.226,.000),(-.100,-.012),(.020,-.006)):screw('HousingPin',x,y,z,.0030)
for x in (-.020,.020):screw('RailClampScrew',x,-.150,.0245,.0032)
# Takedown hardware, bolt catch, brass deflector and the stock attachment collar.
for x in (-.0245,.0245):
 screw('TakedownPinFront',x,.016,-.030,.0050)
 screw('TakedownPinRear',x,-.232,-.030,.0050)
 screw('BoltCatchPin',x,-.052,-.022,.0030)
 box('BoltCatchLever',(x,-.048,-.030),(.006,.022,.012),'Graphite',.0006)
d=profile('BrassDeflector',[(-.062,.014),(-.050,.004),(-.046,.020),(-.058,.026)],.009,bev=.0008)
for v in d.data.vertices:v.co.x+=.028
tube('StockAttachmentCollar',-.249,.016,.0202,.0158,.0055,'Graphite',28)
box('CollarClampLug',(0,-.256,.0225),(.014,.010,.008),'Graphite',.0006)
for x in (-.0235,.0235):
 box('MagwellFeederGuide',(x,-.048,-.010),(.005,.010,.014),'Steel',.0004)
 screw('ReceiverShellScrew',x,-.128,.016,.0026)
 screw('ReceiverShellScrew',x,.004,.014,.0026)

# --------------------------------------------------------------- furniture
a.active='furniture'
# Skeleton stock assembled as load-bearing beams: the measured open window is
# the gap between the cheek beam underside and the diagonal brace, never a slab cut.
loft('StockBody',[(-.457,.0235,-.0085,.0280),(-.446,.0245,-.0080,.0282),(-.380,.0245,-.0075,.0285),(-.300,.0235,-.0070,.0285),(-.252,.0215,-.0050,.0270),(-.236,.0195,-.0020,.0250)],n=24,shape=4.2,bev=.0018)
profile('StockLowerBrace',[(-.452,-.090),(-.438,-.097),(-.386,-.092),(-.300,-.064),(-.248,-.036),(-.240,-.014),(-.292,-.034),(-.360,-.054),(-.424,-.062),(-.452,-.054)],.046,'BlackPolymer',.002)
loft('Buttpad',[(-.4710,.0245,-.0570,.0765),(-.4570,.0245,-.0560,.0755)],'Rubber',20,4.4,.0018)
for z in [-.128+j*.0155 for j in range(10)]:box('ButtpadTread',(0,-.4715,z),(.046,.0022,.004),'Rubber',.0004)
box('ButtpadHeel',(0,-.4665,-.1305),(.048,.012,.006),'Rubber',.001)
# Cheek rest and stock comb detail.
loft('CheekRest',[(-.420,.0215,.0170,.0035),(-.300,.0215,.0175,.0035),(-.256,.0195,.0155,.0030)],'BlackPolymer',16,3.2,.0006)
for x in (-.0245,.0245):screw('StockMountPin',x,-.234,.004,.0038)
box('StockQD',(-.026,-.330,.003),(.006,.020,.005),'Steel',.0004)
# Pistol grip, raked aft, with panels and finger ridges.
gs=[(-.150,.0155,-.222,.0170),(-.137,.0185,-.215,.0230),(-.097,.0190,-.196,.0240),(-.062,.0175,-.178,.0220),(-.035,.0150,-.166,.0170)]
grip_loft('PistolGrip',gs,'BlackPolymer')
for x in (-.0192,.0192):
 panel=profile('GripInset',[(-.198,-.144),(-.186,-.128),(-.168,-.094),(-.152,-.060),(-.144,-.040),(-.176,-.038),(-.198,-.062),(-.214,-.098),(-.228,-.134),(-.230,-.146)],.0015,'Rubber',.0003)
 for v in panel.data.vertices:v.co.x+=x
for j in range(6):
 z=-.058-j*.017
 for low,high in zip(gs,gs[1:]):
  if low[0]<=z<=high[0]:
   t=(z-low[0])/(high[0]-low[0]);w,y,h=[low[k]+t*(high[k]-low[k]) for k in (1,2,3)];break
 pts=[(x,y-h*(1-(abs(x)/w)**(2/.6))**.25+.0005,z) for x in (-.0125,-.0063,0,.0063,.0125)]
 line('GripFingerRidge',pts,.0007,'BlackPolymer',8)
# Rear sling loop (open rectangular lug).
box('SlingLoopRear',(0,-.416,-.0925),(.013,.016,.024),'Steel',.0008)
cut(bpy.data.objects['SlingLoopRear'],(0,-.416,-.0945),(.020,.008,.012),'Sling loop opening')
# Grip base cap and the through-pin at the stock/receiver joint.
box('GripCap',(0,-.2215,-.1525),(.0300,.0430,.0055),'BlackPolymer',.0012)
cylinder('StockHingePin',(0,-.244,.0055),.0032,.0530,'Steel','X',16,.0003)

# ---------------------------------------------------------------- foreend
a.active='foreend'
hand=loft('RoundedHandguard',[(.026,.0210,-.0020,.0260),(.052,.0228,-.0030,.0270),(.150,.0228,-.0010,.0262),(.240,.0220,.0015,.0230),(.270,.0190,.0030,.0200)],n=28,shape=3.1,bev=.0012)
cut(hand,(0,.150,-.002),(.060,.240,.040),'Hollow handguard shell')
for y in (.070,.112,.154,.196,.238):a.cut_capsule(hand,(0,y,-.0035),.038,.0145,.10,'M-LOK slot')
for y in (.040,.098,.156,.214,.258):
 line('HandguardMouldedRib',[(-.0195,y,-.026),(-.0225,y,-.014),(-.0205,y,.004),(0,y,.010),(.0205,y,.004),(.0225,y,-.014),(.0195,y,-.026)],.0011,'BlackPolymer',10)
for y in (.032,.266):loft('HandguardEndBand',[(y-.005,.0232,-.002,.0268),(y+.005,.0232,-.002,.0268)],'Graphite',20,3.1,.0006)
rail('HandguardRail',.034,.262)
# Folded flip-up front sight lying on the handguard rail (backup irons).
box('FrontSightFoot',(0,.196,RAIL_TOP+.004),(.026,.070,.008),'Graphite',.0008)
box('FrontSightHinge',(0,.166,RAIL_TOP+.009),(.022,.010,.0055),'Steel',.0006)
loft('FrontSightBlade',[(.176,.0105,RAIL_TOP+.0085,.0030),(.230,.0105,RAIL_TOP+.0080,.0028),(.242,.0095,RAIL_TOP+.0072,.0022)],'Graphite',14,3,.0004)
for x in (-.0095,.0095):box('FrontSightEar',(x,.208,RAIL_TOP+.0125),(.0035,.030,.0055),'Graphite',.0005)
box('FrontSightPost',(0,.216,RAIL_TOP+.0145),(.0022,.008,.0045),'Steel',.0003)
cylinder('FrontSightRelease',(0,.166,RAIL_TOP+.0145),.0028,.020,'Steel','X',14,.0003)
# Short accessory rail on the handguard underside and QD swivel cups.
rail_box('HandguardBottomRailSpine',(0,.222,-.0285),(.020,.100,.006))
for j in range(9):rail_box('HandguardBottomRailLug',(0,.177+j*.0112,-.0285),(.026,.006,.004))
for x in (-.0225,.0225):box('QDSwivelCup',(x,.058,-.0225),(.005,.018,.009),'Steel',.0005)
# Gas block with sling loop and a short side rail.
box('GasBlock',(0,.282,.0015),(.026,.044,.043),'Graphite',.0012)
box('GasBlockCap',(0,.282,.0245),(.023,.030,.006),'Graphite',.0006)
for x in (-.016,.016):box('GasBlockWing',(x,.282,.012),(.006,.024,.014),'Graphite',.0008)
for x in (-.0155,.0155):
 rail_box('GasSideRailSpine',(x,.282,-.012),(.005,.032,.014))
 for j in range(3):rail_box('GasSideRailLug',(x,.268+j*.010,-.012),(.008,.006,.018))
box('SlingLoopFront',(0,.282,-.026),(.012,.016,.020),'Steel',.0008)
cut(bpy.data.objects['SlingLoopFront'],(0,.282,-.028),(.020,.008,.010),'Sling loop opening')
# Barrel and muzzle device.
cylinder('BarrelExterior',(0,.336,.002),.0054,.140,'Steel','Y',24,.0004)
tube('BarrelRearCollar',.276,.014,.0092,.0052,.002,'Graphite',28)
tube('MuzzleBrake',.4405,.079,.0081,.0046,0,'Steel',32)
tube('BrakeRearCollar',.4055,.015,.0112,.0050,0,'Graphite',32)
for y in (.427,.445,.463):
 cut(bpy.data.objects['MuzzleBrake'],(0,y,.0072),(.020,.0062,.0062),'Brake upper port')
 cut(bpy.data.objects['MuzzleBrake'],(0,y,-.0072),(.020,.0062,.0062),'Brake lower port')
cut(bpy.data.objects['MuzzleBrake'],(0,.4775,0),(.020,.0055,.0125),'Brake crown relief')

# ------------------------------------------------------------------ optic
a.active='optic'
box('OpticFoot',(0,-.072,RAIL_TOP+.0040),(.028,.044,.008),'Graphite',.0008)
box('OpticFootClamp',(0,-.072,RAIL_TOP+.0010),(.032,.012,.004),'Graphite',.0005)
for x in (-.013,.013):screw('OpticFootScrew',x,-.072,RAIL_TOP+.002,.0026)
loft('OpticHousing',[(-.100,.0130,.0450,.0050),(-.094,.0146,.0475,.0078),(-.070,.0146,.0475,.0078),(-.046,.0146,.0475,.0078),(-.042,.0134,.0465,.0068)],n=20,shape=3.0,bev=.0007)
tube('OpticFrontRim',-.0435,.0030,.0146,.0104,.0474,'Graphite',22)
tube('OpticRearRim',-.0985,.0030,.0146,.0104,.0474,'Graphite',22)
box('CoatedOpticLens',(0,-.0985,.0474),(.0256,.0012,.0110),'Lens',.0002)
lens=a.mats['Lens'];lens.node_tree.nodes.get('Principled BSDF').inputs['Alpha'].default_value=.18;lens.surface_render_method='DITHERED'
cylinder('OpticTurret',(.0155,-.070,.0430),.0046,.009,'Graphite','X',16,.0004)
cylinder('OpticTurretBatteryCap',(.0210,-.070,.0430),.0040,.0036,'Steel','X',14,.0004)
cylinder('OpticTopDial',(0,-.086,.0555),.0044,.0060,'Graphite','Z',16,.0004)
box('OpticHousingFin',(0,-.076,.0540),(.010,.026,.0030),'Graphite',.0004)
for x in (-.0120,.0120):box('OpticHousingGuard',(x,-.072,.0480),(.0030,.052,.0075),'Graphite',.0004)
# Rubber armour ring ahead of the front rim; stays inside the measured optic envelope.
tube('OpticFrontRimCover',-.0415,.0040,.0158,.0126,.0474,'Rubber',22)

# --------------------------------------------------------------- magazine
a.active='magazine'
levels=22;n=18;vs=[];fs=[]
def section(t):
 z=.005-.186*t;w=.0160+.0006*math.sin(math.pi*t);y=.028*t+.004*math.sin(math.pi*t);h=.0305-.0008*t;return z,w,y,h
for j in range(levels):
 z,w,y,h=section(j/(levels-1))
 for i in range(n):
  ang=math.tau*i/n;cs=math.cos(ang);sn=math.sin(ang);vs.append((w*math.copysign(abs(cs)**.34,cs),y+h*math.copysign(abs(sn)**.26,sn),z))
fs=[tuple(range(n-1,-1,-1)),tuple(range((levels-1)*n,levels*n))]
for j in range(levels-1):
 for i in range(n):fs.append((j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i))
a.finalize(a.raw('CurvedPolymerMagazine',vs,fs),'BlackPolymer',.0008)
for j in range(7):
 t=.16+j*.115;z,w,y,h=section(t)
 grip_loft('MagazineTransverseRib',[(z-.0012,w+.0007,y,h+.0007),(z+.0012,w+.0007,y,h+.0007)],'BlackPolymer')
for x in (-.0150,.0150):
 for k in (-1,1):
  pts=[]
  for j in range(14):
   t=.14+j*.062;z,w,y,h=section(t);pts.append((math.copysign(w+.0002,x),y+k*(h-.005),z))
  line('MagazineLongitudinalRib',pts,.0006,'BlackPolymer',8)
box('MagazineTopLip',(0,.0020,.0075),(.034,.062,.008),'Steel',.0006)
box('MagazineFloorplate',(0,.0280,-.1850),(.034,.062,.0075),'Rubber',.0008)
box('MagazineFloorTab',(0,.0560,-.1845),(.028,.008,.005),'Rubber',.0004)

# ------------------------------------------------------- semantic contract
a.mag.location=(0,-.014,-.035)
anchors={'WPN_Grip_R':((.0205,-.192,-.080),a.body),'WPN_Support_L':((-.0305,.152,-.004),a.body),'WPN_Magwell':((0,-.008,-.034),a.body),'WPN_MagazineSeated':(tuple(a.mag.location),a.body),'WPN_MagazineOut':((0,-.008,-.300),a.body),'WPN_Muzzle':((0,.4800,0),a.body),'WPN_StockContact':((0,-.4710,.0),a.body),'WPN_SightRear':((0,-.042,RAIL_TOP+.034),a.body),'WPN_SightFront':((0,.214,RAIL_TOP+.0145),a.body),'WPN_MagazineGrip':((-.0172,.020,-.070),a.mag),'WPN_OpticSocket':((0,-.072,RAIL_TOP),a.body),'WPN_EjectionPort':((.028,-.028,.006),a.body)}
for name,(p,parent) in anchors.items():empty(name,parent,p)['interface_version']='realism-qbz-v1'
a.root['interface_version']='realism-qbz-v1';a.root['scope']='Original external game art candidate, not production'
bpy.context.view_layer.update()
# Same triangulation strategy as the shared pipeline, explicit failure on degenerate output.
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
meta={'interface_version':'realism-qbz-v1','family':'qbz','unit':'metre','axes':{'source':'+X right, +Y forward, +Z up','runtime':'+X right, -Z forward, +Y up'},'origin':'bore axis at Z=0, origin at the receiver band measured from the reference photo','root_transform':'identity / scale 1','anchors':{k:{'parent':p.name,'position':cv(v),'rotation_quaternion_xyzw':[0,0,0,1]} for k,(v,p) in anchors.items()},'magazine_installed':cv(a.mag.location),'display_pull_vector':[0,-1,0],'display_pull_distance':.26,'display_path_scope':'game art separation preview only','mesh_count':len(a.objects),'triangles':sum(len(o.data.polygons) for o in a.objects),'modules':['core.gltf','foreend.gltf','furniture.gltf','magazine.gltf','optic.gltf'],'source_bounds':{'body':bounds([o for o in a.objects if o.parent!=a.groups['magazine']]),'magazine_seated':bounds([o for o in a.objects if o.parent==a.groups['magazine']])},'attachment_slots':{'optic':{'anchor':'WPN_OpticSocket','default':'embedded','compatible':['none','embedded','sq01_frameless','sq02_thinframe']}},'effects':{'casing_ejection_anchor':'WPN_EjectionPort','ejection_local_direction':[1,0,0]},'appearance_notes':'Original dark conventional-layout rifle: skeleton fixed stock, wide forward-raked curved polymer magazine, ribbed M-LOK handguard with continuous top rail, raised flip-up rear aperture with a low compact reflex housing clamped behind it, slim barrel and slotted muzzle device. Dimensions measured from the producer reference screenshots; no copied marks or textures.'}
(a.DEST/'interface.json').write_text(json.dumps(meta,indent=2)+'\n');bpy.ops.wm.save_as_mainfile(filepath=str(a.SRC/'source/qbz.generated.blend'))
bpy.ops.object.select_all(action='SELECT');bpy.ops.export_scene.gltf(filepath=str(a.DEST/'whole.gltf'),export_format='GLTF_SEPARATE',use_selection=True,export_yup=True,export_extras=True,export_animations=False,export_image_format='AUTO')
print('QBZ_BUILD_DONE',meta['mesh_count'],meta['triangles'])
