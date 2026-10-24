"""BR-01: original external game-art candidate, inspired by two user screenshots.
No logos, traced meshes, proprietary textures, functional internals or fabrication plans.
"""
import bpy,bmesh,math,json,pathlib,sys
from mathutils import Vector
sys.path.insert(0,str(pathlib.Path(__file__).resolve().parent))
import weapon_art_primitives as a
ROOT=pathlib.Path(__file__).resolve().parents[4];a.initialize('br01',ROOT)
box,profile,loft,grip_loft,cylinder,tube,cut,line,screw,empty=(getattr(a,n) for n in ('box','profile','loft','grip_loft','cylinder','tube','cut','line','screw','empty'))
a.mats['Graphite']=a.material('BRMetal',(.055,.063,.072),.55,.48,'metal')
a.mats['BlackPolymer']=a.material('BRPolymer',(.026,.030,.034),0,.63,'polymer')
a.mats['Edge']=a.material('BRSoftEdge',(.06,.068,.076),.45,.53)
def rail_box(name,p,s):
 bpy.ops.mesh.primitive_cube_add(size=1,location=p);o=bpy.context.object;o.name=name;o.dimensions=s
 bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 return a.finalize(o,'Graphite',.0004,N=1)
def pivot_part(node,object_,position):
 # Author meshes in weapon coordinates, then rebase to their semantic pivot.
 for v in object_.data.vertices:v.co-=Vector(position)
 object_.parent=node

a.active='receiver'
loft('RoundedUpper',[(-.095,.020,.068,.026),(-.081,.028,.071,.031),(.120,.028,.071,.031),(.163,.025,.070,.029),(.175,.022,.067,.025)],n=24,shape=2.6,bev=.001)
profile('LowerHousing',[(-.086,.040),(.168,.040),(.165,.003),(.066,-.002),(.048,.016),(-.020,.013),(-.086,.022)],.048,bev=.0015)
cut(bpy.data.objects['LowerHousing'],(0,.110,.009),(.040,.077,.066),'Open detachable magazine well')
for x in (-.025,.025):box('MagwellWall',(x,.110,.012),(.007,.077,.037),bev=.001)
for y in (.068,.152):box('MagwellBridge',(0,y,.012),(.055,.007,.037),bev=.001)
# Right-side cosmetic window, separate bolt surface and cover; not a functional mechanism.
cut(bpy.data.objects['RoundedUpper'],(.027,.084,.073),(.019,.086,.024),'Visible side opening')
box('PortRecess',(.020,.084,.073),(.002,.081,.021),'BlackPolymer',.0004)
bolt=empty('WPN_Bolt',a.body,(0,.077,.073))
o=box('BoltVisibleSurface',(.022,.084,.073),(.002,.073,.017),'Steel',.0004);pivot_part(bolt,o,(0,.077,.073))
cover=empty('WPN_DustCover',a.body,(.029,.083,.053))
o=box('SideCover',(.029,.083,.055),(.004,.084,.014),bev=.0008);pivot_part(cover,o,(.029,.083,.053))
d=profile('RightDeflector',[(.130,.058),(.151,.067),(.142,.089),(.132,.085)],.009,bev=.001)
for v in d.data.vertices:v.co.x+=.031
# Visible guide seats connect the exterior charging bar to the receiver shell.
for y in (.012,.099):box('ChargeBarGuide',(-.028,y,.083),(.009,.009,.012),'Graphite',.0007)
# Distinct left-side exposed charging bar seen in the reference's side silhouette.
charge_pos=(-.032,.032,.083);charge=empty('WPN_ChargeHandle',a.body,charge_pos)
o=cylinder('ExternalChargeBar',(-.032,.055,.083),.0035,.096,'Steel','Y',20,.0003);pivot_part(charge,o,charge_pos)
o=box('ChargeHandleKnob',(-.037,.008,.083),(.013,.018,.016),'Graphite',.0015);pivot_part(charge,o,charge_pos)
for x in (-.026,.026):
 for y,z in [(-.066,.028),(.141,.026),(.061,.030)]:screw('HousingPin',x,y,z,.0032)
selector_pos=(0,-.027,.032);selector=empty('WPN_Selector',a.body,selector_pos)
for x in (-.027,.027):
 screw('SelectorPivot',x,-.027,.032,.0045)
 o=profile('SelectorTab',[(-.030,.034),(-.012,.023),(-.009,.028),(-.025,.038)],.004,'Steel',.0006)
 for v in o.data.vertices:v.co.x+=x
 pivot_part(selector,o,selector_pos)
box('MagazineRelease',(-.028,.074,.015),(.005,.018,.012),bev=.001)
line('TriggerGuard',[(0,.001,.011),(0,.009,-.022),(0,.020,-.030),(0,.049,-.030),(0,.063,-.017),(0,.065,.008)],.003,'Graphite',12)
line('Trigger',[(0,.032,.014),(0,.034,-.001),(0,.028,-.016)],.0028,'Steel',10)
# Top rail is owned by the receiver/foreend, never the optic.
rail_box('ReceiverRailSpine',(0,.035,.107),(.026,.258,.008))
for j in range(24):rail_box('ReceiverRailLug',(0,-.087+j*.0107,.113),(.031,.0062,.004))
# Raised rear sight support with a genuine forward-facing rectangular aperture.
loft('RearSightSaddle',[(-.098,.022,.086,.016),(-.079,.031,.103,.026),(-.058,.025,.108,.022)],n=16,shape=3,bev=.001)
box('RearSightBase',(0,-.074,.132),(.032,.029,.009),'Steel',.0008)
for x in (-.011,.011):box('RearSightEar',(x,-.074,.148),(.004,.011,.027),bev=.0006)
box('RearSightBridge',(0,-.074,.163),(.026,.011,.004),bev=.0005)

a.active='furniture'
loft('StockNeck',[(-.177,.019,.075,.019),(-.110,.019,.075,.019),(-.093,.021,.075,.020)],'Graphite',16,3,.001)
# Open triangular fixed stock assembled as load-bearing silhouette beams, no hidden cut slabs.
loft('FixedStockTop',[(-.360,.027,.086,.023),(-.332,.027,.086,.025),(-.230,.024,.083,.023),(-.173,.019,.075,.018)],'BlackPolymer',20,4,.002)
profile('FixedStockButt',[(-.366,-.038),(-.367,.101),(-.345,.107),(-.332,.071),(-.333,-.031)],.052,'BlackPolymer',.002)
profile('StockDiagonalBrace',[(-.345,-.034),(-.213,.044),(-.211,.061),(-.341,-.009)],.045,'BlackPolymer',.002)
loft('Buttpad',[(-.376,.028,.033,.071),(-.366,.028,.033,.070)],'Rubber',20,4,.0012)
for z in [-.020+j*.014 for j in range(9)]:box('ButtpadTread',(0,-.378,z),(.048,.002,.003),'Rubber',.0005)
for x in (-.026,.026):screw('StockMountPin',x,-.111,.076,.004)
grip_loft('PistolGrip',[(-.126,.015,-.043,.018),(-.119,.020,-.041,.025),(-.077,.020,-.027,.024),(-.030,.018,-.013,.022),(.013,.016,-.003,.018)],'BlackPolymer')
for x in (-.0198,.0198):
 panel=profile('GripInset',[(-.057,-.109),(-.026,-.107),(.001,-.032),(-.004,-.009),(-.018,-.016),(-.044,-.078)],.0015,'Rubber',.0003)
 for v in panel.data.vertices:v.co.x+=x
grip_sections=[(-.126,.015,-.043,.018),(-.119,.020,-.041,.025),(-.077,.020,-.027,.024),(-.030,.018,-.013,.022),(.013,.016,-.003,.018)]
for j in range(7):
 z=-.030-j*.011
 for low,high in zip(grip_sections,grip_sections[1:]):
  if low[0]<=z<=high[0]:
   t=(z-low[0])/(high[0]-low[0]);w,y,h=[low[k]+t*(high[k]-low[k]) for k in (1,2,3)];break
 pts=[(x,y+h*(1-(abs(x)/w)**(2/.6))**.25-.0004,z) for x in (-.012,-.006,0,.006,.012)]
 line('GripFingerRidge',pts,.0007,'BlackPolymer',8)

a.active='foreend'
# Rounded short-to-medium ribbed handguard, not the previous quad-rail AR.
hand=loft('RoundedHandguard',[(.169,.025,.064,.034),(.184,.033,.063,.038),(.360,.033,.063,.038),(.397,.028,.065,.033)],'BlackPolymer',24,2.9,.0012)
cut(hand,(0,.285,.065),(.044,.255,.043),'Hollow handguard exterior')
for y in (.204,.244,.284,.324,.364):
 # Side windows pass through X, leaving a solid upper rail platform.
 cut(hand,(0,y,.086),(.100,.027,.007),'Upper side ventilation')
# Surface ribs follow the lower rounded body, stop below the side vents.
for y in [.190+j*.0185 for j in range(11)]:
 line('HandguardMouldedRib',[(-.030,y,.070),(-.034,y,.052),(-.025,y,.029),(0,y,.024),(.025,y,.029),(.034,y,.052),(.030,y,.070)],.0013,'BlackPolymer',10)
for y in (.176,.386):
 loft('HandguardEndBand',[(y-.004,.032,.064,.038),(y+.004,.032,.064,.038)],'Graphite',16,3,.0005)
rail_box('HandguardTopRailSpine',(0,.286,.107),(.026,.244,.008))
for j in range(23):rail_box('HandguardTopRailLug',(0,.1698+j*.0107,.113),(.031,.0062,.004))
# Short optional mounting rail segment on each side, owned by the handguard.
for x in (-.035,.035):
 rail_box('SideMountRailSpine',(x,.362,.059),(.005,.055,.020))
 for j in range(5):rail_box('SideMountRailLug',(x,.340+j*.0105,.059),(.008,.006,.026))
 for y in (.338,.386):screw('SideMountFastener',x,y,.063,.0025)
cylinder('BarrelExterior',(0,.487,.068),.0085,.190,'Steel','Y',32,.0004)
tube('FrontBarrelCollar',.408,.017,.014,.007,.068,'Graphite',32)
# Narrow front sight with central post and open space along the actual sight axis.
profile('FrontSightPedestal',[(.390,.067),(.416,.067),(.414,.111),(.398,.122),(.389,.109)],.020,'Steel',.0008)
box('FrontSightPedestalCap',(0,.402,.119),(.020,.024,.008),'Steel',.0006)
box('FrontSightBase',(0,.402,.1255),(.029,.024,.009),'Steel',.0008)
for x in (-.011,.011):box('FrontSightEar',(x,.402,.1465),(.004,.013,.033),'Graphite',.0007)
cylinder('FrontSightPost',(0,.402,.1415),.0016,.023,'Steel','Z',12,.0002)
tube('MuzzleDevice',.601,.034,.012,.0048,.068,'Steel',32)
for y in (.594,.603,.612):cut(bpy.data.objects['MuzzleDevice'],(0,y,.078),(.009,.003,.010),'Generic cosmetic muzzle port')

a.active='optic'
box('ReflexMount',(0,.029,.122),(.033,.046,.014),bev=.001)
box('ReflexWindowBase',(0,.040,.133),(.041,.025,.008),bev=.001)
for x in (-.020,.020):box('ReflexWindowSide',(x,.045,.152),(.004,.012,.035),bev=.0008)
box('ReflexWindowTop',(0,.045,.171),(.042,.012,.004),bev=.0007)
box('ReflexLens',(0,.046,.152),(.036,.0007,.031),'Lens',.0003)
lens=a.mats['Lens'];lens.node_tree.nodes.get('Principled BSDF').inputs['Alpha'].default_value=.16;lens.surface_render_method='DITHERED'
# No physical glowing dot masquerading as a real optical reticle.

a.active='magazine'
levels=18;n=16;vs=[];fs=[]
def section(t):return (.074-.210*t,.019*(1-.07*t),.085*t*t,.033)
for j in range(levels):
 z,w,y,h=section(j/(levels-1))
 for i in range(n):
  ang=math.tau*i/n;cs=math.cos(ang);sn=math.sin(ang);vs.append((w*math.copysign(abs(cs)**.36,cs),y+h*math.copysign(abs(sn)**.28,sn),z))
fs=[tuple(range(n-1,-1,-1)),tuple(range((levels-1)*n,levels*n))]
for j in range(levels-1):
 for i in range(n):fs.append((j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i))
a.finalize(a.raw('CurvedPolymerMagazine',vs,fs),'BlackPolymer',.0008)
for j in range(7):
 t=.20+j*.115;z,w,y,h=section(t)
 grip_loft('MagazineTransverseRib',[(z-.0012,w+.0006,y,h+.0006),(z+.0012,w+.0006,y,h+.0006)],'BlackPolymer')
for x in (-.019,.019):
 for k in (-1,1):
  pts=[]
  for j in range(13):
   t=.18+j*.062;z,w,y,h=section(t);pts.append((math.copysign(w+.0003,x),y+k*.020,z))
  line('MagazineLongitudinalRib',pts,.0007,'BlackPolymer',8)
box('MagazineFloorplate',(0,.085,-.140),(.039,.070,.007),'Rubber',.001)

# Shared semantic contract, only for capabilities this candidate actually has.
anchors={'WPN_Grip_R':((.022,-.018,-.006),a.body),'WPN_Support_L':((-.032,.275,.026),a.body),'WPN_Magwell':((0,.110,.020),a.body),'WPN_MagazineSeated':(tuple(a.mag.location),a.body),'WPN_MagazineOut':((0,.110,-.300),a.body),'WPN_Muzzle':((0,.618,.068),a.body),'WPN_StockContact':((0,-.378,.033),a.body),'WPN_SightRear':((0,-.074,.153),a.body),'WPN_SightFront':((0,.402,.153),a.body),'WPN_MagazineGrip':((-.024,.035,-.050),a.mag),'WPN_OpticSocket':((0,.025,.115),a.body),'WPN_EjectionPort':((.032,.084,.073),a.body)}
for name,(p,parent) in anchors.items():empty(name,parent,p)['interface_version']='realism-br01-v1'
a.root['interface_version']='realism-br01-v1';a.root['scope']='Original external game art candidate, not production';bpy.context.view_layer.update()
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
meta={'interface_version':'realism-br01-v1','family':'br01','unit':'metre','axes':{'source':'+X right, +Y forward, +Z up','runtime':'+X right, -Z forward, +Y up'},'origin':'grip-region origin; independent art candidate','root_transform':'identity / scale 1','anchors':{k:{'parent':p.name,'position':cv(v),'rotation_quaternion_xyzw':[0,0,0,1]} for k,(v,p) in anchors.items()},'magazine_installed':cv(a.mag.location),'display_pull_vector':[0,-1,0],'display_pull_distance':.26,'display_path_scope':'game art separation preview only','mesh_count':len(a.objects),'triangles':sum(len(o.data.polygons) for o in a.objects),'modules':['core.gltf','foreend.gltf','furniture.gltf','magazine.gltf','optic.gltf'],'source_bounds':{'body':bounds([o for o in a.objects if o.parent!=a.groups['magazine']]),'magazine_seated':bounds([o for o in a.objects if o.parent==a.groups['magazine']])},'attachment_slots':{'optic':{'anchor':'WPN_OpticSocket','default':'embedded','compatible':['none','embedded','sq01_frameless','sq02_thinframe']}},'effects':{'casing_ejection_anchor':'WPN_EjectionPort','ejection_local_direction':[1,0,0]},'appearance_notes':'Original black fixed-open-stock rifle with rounded ribbed handguard, long exposed barrel and curved polymer magazine. No copied marks or source textures.'}
(a.DEST/'interface.json').write_text(json.dumps(meta,indent=2)+'\n');bpy.ops.wm.save_as_mainfile(filepath=str(a.SRC/'source/br01.generated.blend'))
bpy.ops.object.select_all(action='SELECT');bpy.ops.export_scene.gltf(filepath=str(a.DEST/'whole.gltf'),export_format='GLTF_SEPARATE',use_selection=True,export_yup=True,export_extras=True,export_animations=False,export_image_format='AUTO')
print('BR01_BUILD_DONE',meta['mesh_count'],meta['triangles'])
