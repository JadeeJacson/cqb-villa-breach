"""External-only authored game art. Blender 4.5.4; no operational internals.
Writes only *.generated.blend. AR/AK are appearance-family labels, not brands.
"""
import bpy,bmesh,math,json,pathlib,base64,random,sys,struct,copy
from mathutils import Vector
ROOT=pathlib.Path(__file__).resolve().parents[4]
SRC=ROOT/'art_sources/weapons/realism_v1';OUT=ROOT/'assets/models/weapons/realism_v1'
assert bpy.app.version[:3]==(4,5,4)
FAMILY=sys.argv[sys.argv.index('--')+1] if '--' in sys.argv else 'ar'
assert FAMILY in ('ar','ak')
DEST=OUT/FAMILY;DEST.mkdir(parents=True,exist_ok=True);(SRC/'source').mkdir(exist_ok=True)
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
bpy.context.scene.unit_settings.system='METRIC';bpy.context.scene.unit_settings.scale_length=1
mats={};objects=[]
def material(name,c,metal,rough,texture=None):
 m=bpy.data.materials.new(name);m.use_nodes=True;p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(*c,1);p.inputs['Metallic'].default_value=metal;p.inputs['Roughness'].default_value=rough
 if texture:
  # Small original tiling images; no third-party photos projected onto meshes.
  N=256;im=bpy.data.images.new(name+'_Albedo',width=N,height=N,alpha=False);px=[];rng=random.Random(2718)
  for y in range(N):
   for x in range(N):
    u=x/N;v=y/N
    if texture=='wood':
     warp=math.sin(u*math.tau)*.85+math.sin(u*math.tau*3)*.18
     grain=math.sin(v*math.tau*36+warp*5+math.sin(v*math.tau*7+warp)*1.4)
     f=.83+.12*grain+.07*math.sin(v*math.tau*103+warp*8)+rng.uniform(-.025,.025)
    else:
     f=1+rng.uniform(-.05,.05)+.02*math.sin(y*math.tau/32)
    px.extend([min(.99,max(.001,k*f)) for k in c]+[1])
  im.pixels.foreach_set(px);im.pack();t=m.node_tree.nodes.new('ShaderNodeTexImage');t.image=im;m.node_tree.links.new(t.outputs['Color'],p.inputs['Base Color'])
  # Original tiling roughness is saved as a second standard texture.
  rm=bpy.data.images.new(name+'_Roughness',width=128,height=128,alpha=False);q=[];rng=random.Random(42)
  for y in range(128):
   for x in range(128):
    v=min(.98,max(.05,rough+rng.uniform(-.045,.045)));q.extend([v,v,v,1])
  rm.colorspace_settings.name='Non-Color';rm.pixels.foreach_set(q);rm.pack();t=m.node_tree.nodes.new('ShaderNodeTexImage');t.image=rm;m.node_tree.links.new(t.outputs['Color'],p.inputs['Roughness'])
 mats[name]=m;return m
material('Graphite',(0.12,.13,.14),.42,.43,'metal')
material('Steel',(0.14,.15,.16),.75,.38,'metal')
material('Edge',(0.10,.11,.12),.55,.45)
material('BlackPolymer',(.032,.034,.031),0,.7,'polymer')
material('SandPolymer',(.22,.16,.095),0,.69,'polymer')
material('Rubber',(.014,.016,.017),0,.9)
material('Walnut',(.34,.082,.018),0,.31,'wood')
material('DarkWalnut',(.115,.025,.009),0,.38,'wood')
material('Bakelite',(.10,.033,.018),0,.46,'polymer')
material('Lens',(.016,.095,.12),.52,.17)
material('Reticle',(.7,.012,.008),0,.5)
p=mats['Reticle'].node_tree.nodes.get('Principled BSDF');p.inputs['Emission Color'].default_value=(1,.02,.005,1);p.inputs['Emission Strength'].default_value=.6

def empty(name,parent=None,pos=(0,0,0)):
 o=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(o);o.parent=parent;o.location=pos;o.empty_display_type='ARROWS';o.empty_display_size=.03;return o
root=empty('WPN_Realistic_'+FAMILY.upper());body=empty('WPN_Body',root);mag=empty('WPN_Magazine',root,(0,.108,-.040))
groups={n:empty('ART_'+n,body if n!='magazine' else mag) for n in ('receiver','foreend','furniture','magazine','optic')}
active='receiver'
def raw(name,vs,fs):
 me=bpy.data.meshes.new(name);me.from_pydata(vs,[],fs);me.update();o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o);return o
def finalize(o,mat='Graphite',bev=.001,N=3):
 bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o;bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
 for v in o.data.vertices:v.co+=o.location
 o.location=(0,0,0)
 bm=bmesh.new();bm.from_mesh(o.data);bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=1e-7);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(o.data);bm.free()
 o.data.materials.clear();o.data.materials.append(mats[mat])
 if bev:
  o.data.materials.append(mats['Edge'] if mat in ('Graphite','Steel') else mats[mat]);b=o.modifiers.new('Authored edge radii','BEVEL');b.width=bev;b.segments=N;b.affect='EDGES';b.material=1;bpy.ops.object.modifier_apply(modifier=b.name)
 for f in o.data.polygons:f.use_smooth=True
 n=o.modifiers.new('Weighted corner normals','WEIGHTED_NORMAL');n.keep_sharp=True;bpy.ops.object.modifier_apply(modifier=n.name)
 # Project per-face UVs with metre-consistent grain direction. Preserved in glTF.
 uv=o.data.uv_layers.new(name='SurfaceUV') if not o.data.uv_layers else o.data.uv_layers[0]
 for p in o.data.polygons:
  axis=max(range(3),key=lambda j:abs(p.normal[j]))
  for li in p.loop_indices:
   v=o.data.vertices[o.data.loops[li].vertex_index].co
   uv.data[li].uv=(v.y*3,(v.z if axis==0 else v.x)*8) if axis!=1 else (v.x*8,v.z*8)
 o.parent=groups[active];objects.append(o);return o

def box(name,p,s,mat='Graphite',bev=.001):
 bpy.ops.mesh.primitive_cube_add(size=1,location=p);o=bpy.context.object;o.name=name;o.dimensions=s;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);return finalize(o,mat,bev)
def profile(name,yz,w,mat='Graphite',bev=.001):
 n=len(yz);vs=[(x,y,z) for x in (-w/2,w/2) for y,z in yz];fs=[tuple(range(n-1,-1,-1)),tuple(range(n,n*2))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)];return finalize(raw(name,vs,fs),mat,bev)
def loft(name,sections,mat='Graphite',n=16,shape=3,bev=.0006):
 # y, half-width, z-centre, half-height. Rounded rectangular section, variable silhouette.
 vs=[]
 for y,w,z,h in sections:
  for i in range(n):
   a=math.tau*i/n;cs=math.cos(a);sn=math.sin(a);vs.append((w*math.copysign(abs(cs)**(2/shape),cs),y,z+h*math.copysign(abs(sn)**(2/shape),sn)))
 fs=[tuple(range(n-1,-1,-1)),tuple(range((len(sections)-1)*n,len(sections)*n))]
 for j in range(len(sections)-1):
  for i in range(n):fs.append((j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i))
 return finalize(raw(name,vs,fs),mat,bev)
def grip_loft(name,sections,mat):
 # Cross sections along vertical axis, deliberately shaped contact volume.
 n=16;vs=[]
 for z,w,y,h in sections:
  for i in range(n):
   a=math.tau*i/n;cs=math.cos(a);sn=math.sin(a);vs.append((w*math.copysign(abs(cs)**.6,cs),y+h*math.copysign(abs(sn)**.5,sn),z))
 fs=[tuple(range(n-1,-1,-1)),tuple(range((len(sections)-1)*n,len(sections)*n))]
 for j in range(len(sections)-1):
  for i in range(n):fs.append((j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i))
 return finalize(raw(name,vs,fs),mat,.001)
def cylinder(name,p,r,length,mat='Steel',axis='Y',N=24,bev=.0005):
 bpy.ops.mesh.primitive_cylinder_add(vertices=N,radius=r,depth=length,location=p);o=bpy.context.object;o.name=name
 if axis=='Y':o.rotation_euler[0]=math.pi/2
 elif axis=='X':o.rotation_euler[1]=math.pi/2
 return finalize(o,mat,bev)
def tube(name,y,length,outer,inner,z,mat='Steel',N=32,x=0):
 vs=[(x+r*math.cos(math.tau*i/N),yp,z+r*math.sin(math.tau*i/N)) for yp in [y-length/2,y+length/2] for r in [outer,inner] for i in range(N)];fs=[]
 for i in range(N):
  j=(i+1)%N;fs.extend([(i,j,2*N+j,2*N+i),(N+j,N+i,3*N+i,3*N+j),(i,N+i,N+j,j),(2*N+j,3*N+j,3*N+i,2*N+i)])
 return finalize(raw(name,vs,fs),mat,.00025)
def cut(o,p,s,name='Exterior relief'):
 bpy.ops.mesh.primitive_cube_add(size=1,location=p);c=bpy.context.object;c.dimensions=s;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 bpy.context.view_layer.objects.active=o;b=o.modifiers.new(name,'BOOLEAN');b.operation='DIFFERENCE';b.solver='EXACT';b.object=c;bpy.ops.object.modifier_apply(modifier=b.name);bpy.data.objects.remove(c,do_unlink=True)
 bm=bmesh.new();bm.from_mesh(o.data);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(o.data);bm.free();return o
def cut_capsule(o,p,length,height,depth=.10,name='Rounded exterior relief'):
 # Through-cut with a rectangular middle and round ends, used for broad
 # stock/handguard reliefs that must read correctly from either side.
 cx,cy,cz=p
 cut(o,p,(depth,max(.001,length-height),height),name+' middle')
 for y in (cy-(length-height)/2,cy+(length-height)/2):
  bpy.ops.mesh.primitive_cylinder_add(vertices=32,radius=height/2,depth=depth,location=(cx,y,cz),rotation=(0,math.pi/2,0))
  c=bpy.context.object
  bpy.context.view_layer.objects.active=o
  b=o.modifiers.new(name+' round end','BOOLEAN');b.operation='DIFFERENCE';b.solver='EXACT';b.object=c
  bpy.ops.object.modifier_apply(modifier=b.name);bpy.data.objects.remove(c,do_unlink=True)
 bm=bmesh.new();bm.from_mesh(o.data);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(o.data);bm.free();return o
def line(name,points,r=.0014,mat='Steel',N=8):
 vs=[]
 for j,p in enumerate(points):
  p=Vector(p);d=Vector(points[min(j+1,len(points)-1)])-Vector(points[max(0,j-1)])
  d.normalize();t=d.cross(Vector((0,0,1)) if abs(d.x)>.9 else Vector((1,0,0)));t.normalize();s=d.cross(t)
  for i in range(N):vs.append(tuple(p+r*(math.cos(math.tau*i/N)*t+math.sin(math.tau*i/N)*s)))
 fs=[tuple(range(N-1,-1,-1)),tuple(range((len(points)-1)*N,len(points)*N))]
 for j in range(len(points)-1):
  for i in range(N):fs.append((j*N+i,j*N+(i+1)%N,(j+1)*N+(i+1)%N,(j+1)*N+i))
 return finalize(raw(name,vs,fs),mat,0)
def screw(name,x,y,z,r=.003):
 o=cylinder(name,(x,y,z),r,.002,'Steel','X',16,.0003)
 cut(o,(x,y,z),(.008,r*.30,r*1.4),'Cosmetic head slot');return o

def magazine(curve=.04,material_='Graphite'):
 global active
 active='magazine';levels=14;vs=[];n=12
 for j in range(levels):
  t=j/(levels-1);z=.077-t*.185;y=curve*t*t;w=.0185*(1-.08*t);h=.029
  # Rounded section in XY, gently curved side silhouette; no feed/internal detail.
  for i in range(n):
   a=math.tau*i/n;cs=math.cos(a);sn=math.sin(a);vs.append((w*math.copysign(abs(cs)**.35,cs),y+h*math.copysign(abs(sn)**.25,sn),z))
 fs=[tuple(range(n-1,-1,-1)),tuple(range((levels-1)*n,levels*n))]
 for j in range(levels-1):
  for i in range(n):fs.append((j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i))
 finalize(raw('CurvedMagazineShell',vs,fs),material_,.0007)
 for x in (-.0191,.0191):
  for k in range(3):
   pts=[]
   for j in range(10):
    t=.28+j*.066;pts.append((x,curve*t*t+(-.018+k*.018),.077-t*.185))
   line('PressedMagazineRib',pts,.0011,material_)
 box('MagazineFloorPlate',(0,curve,-.111),(.040,.063,.007),'BlackPolymer' if FAMILY=='ar' else 'Steel',.0015)
 for j in range(3):
  t=.33+j*.22;box('MagazineCrossBand',(0,curve*t*t,.077-t*.185),(.039,.058,.002),material_,.0004)

def ar():
 global active
 active='receiver'
 def rail_box(name,p,s,mat='Graphite',bev=.0003):
  bpy.ops.mesh.primitive_cube_add(size=1,location=p);o=bpy.context.object;o.name=name;o.dimensions=s
  bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
  return finalize(o,mat,bev,N=1)
 # Original, non-branded AR-family exterior. Proportions follow the supplied
 # long-rail carbine direction without copying markings or proprietary meshes.
 loft('ForgedUpper',[(-.074,.021,.063,.024),(-.060,.027,.067,.029),(.050,.028,.067,.029),(.142,.025,.064,.026),(.158,.021,.061,.022)],n=16,shape=3.4)
 profile('LowerReceiver',[(-.068,.041),(.154,.041),(.154,.008),(.070,.003),(.053,.022),(.010,.016),(-.031,.014),(-.068,.020)],.050,bev=.0017)
 cut(bpy.data.objects['LowerReceiver'],(0,.111,.010),(.041,.076,.072),'Open magazine well')
 # Right-side ejection opening, visible bolt face and separate dust cover.
 upper=bpy.data.objects['ForgedUpper'];cut(upper,(.028,.076,.071),(.021,.078,.022),'Ejection port opening')
 box('PortInterior',(.0205,.076,.071),(.002,.073,.018),'BlackPolymer',.00025)
 bolt=empty('WPN_Bolt',body)
 o=box('VisibleBoltFace',(.022,.076,.071),(.0025,.061,.014),'Steel',.00035);o.parent=bolt
 o=box('BoltLugStrip',(.024,.055,.071),(.003,.012,.010),'Graphite',.00025);o.parent=bolt
 box('DustCover',(.030,.076,.054),(.004,.076,.012),'Graphite',.0007)
 cylinder('DustCoverHinge',(.032,.076,.047),.002,.078,'Steel')
 deflector=profile('BrassDeflector',[(.116,.057),(.139,.061),(.133,.081),(.119,.079)],.010,bev=.0012)
 for v in deflector.data.vertices:v.co.x+=.032
 # Exterior controls are authored as reusable animation-ready pieces.
 selector=empty('WPN_Selector',body)
 for x in (-.027,.027):
  for y,z in [(-.047,.031),(.141,.027)]:screw('ReceiverPin',x,y,z,.0037)
  screw('SelectorHub',x,-.014,.029,.0047)
  o=box('SelectorLever',(x,-.026,.029),(.004,.023,.006),'Steel',.001);o.parent=selector
 box('BoltCatch',(-.030,.044,.034),(.006,.020,.022),'Graphite',.0015)
 box('MagazineRelease',(.030,.105,.023),(.004,.019,.010),'Steel',.0012)
 cylinder('ForwardAssist',(.031,-.047,.074),.007,.022,'Graphite','Y',20)
 for x in (-.026,.026):box('MagazineWellSide',(x,.111,.012),(.008,.075,.043),bev=.0015)
 for y in (.070,.152):box('MagazineWellEnd',(0,y,.012),(.060,.008,.043),bev=.0015)
 ch=empty('WPN_ChargeHandle',body)
 o=box('ChargeHandleLatch',(0,-.070,.092),(.070,.013,.010),'Steel',.001);o.parent=ch
 o=box('ChargeHandleStem',(0,-.057,.092),(.022,.032,.007),'Graphite',.0008);o.parent=ch
 line('OpenTriggerGuard',[(0,.010,.010),(0,.017,-.019),(0,.027,-.026),(0,.050,-.026),(0,.063,-.017),(0,.065,.010)],.003,'Graphite',12)
 line('TriggerExterior',[(0,.039,.016),(0,.038,.002),(0,.032,-.011)],.0027,'Steel',10)
 # Receiver rail remains on the weapon when optics are removed.
 rail_box('ReceiverRailSpine',(0,.044,.102),(.024,.222,.008),'Graphite',.0005)
 for j in range(20):rail_box('ReceiverRailLug',(0,-.060+j*.011,.108),(.030,.006,.004),'Graphite',.0003)
 # Low-profile folding rear sight, independent of the optional optic module.
 box('RearSightBase',(0,-.046,.117),(.030,.025,.010),'Steel',.001)
 for x in (-.011,.011):box('RearSightEar',(x,-.041,.138),(.004,.012,.032),'Graphite',.0006)
 box('RearSightBridge',(0,-.041,.156),(.026,.012,.004),'Graphite',.0006)
 active='furniture'
 cylinder('BufferTube',(0,-.145,.067),.014,.170,'Graphite','Y',32)
 for y in (-.074,-.080):tube('BufferCollar',y,.004,.019,.013,.067)
 # Black telescoping stock: cheek ribs, two broad slots, triangular brace and pad.
 stock=profile('AdjustableStock',[(-.302,.005),(-.304,.104),(-.286,.112),(-.166,.100),(-.132,.082),(-.139,.064),(-.184,.055),(-.224,.034),(-.270,.004)],.052,'BlackPolymer',.003)
 cut_capsule(stock,(0,-.242,.073),.079,.018,.080,'Stock upper slot')
 cut_capsule(stock,(0,-.241,.045),.071,.015,.080,'Stock lower slot')
 loft('StockCheek',[(-.290,.027,.103,.010),(-.252,.031,.106,.014),(-.178,.028,.096,.014),(-.148,.022,.086,.008)],'BlackPolymer',16,4,.001)
 loft('Buttpad',[(-.312,.028,.054,.054),(-.303,.029,.055,.054)],'Rubber',16,4,.0015)
 for z in (.015,.030,.045,.060,.075,.090):box('ButtpadTread',(0,-.314,z),(.049,.002,.002),'Rubber',.0004)
 profile('StockLatch',[(-.255,.014),(-.215,.028),(-.205,.034),(-.246,.022)],.018,'BlackPolymer',.0015)
 box('StockLatchMount',(0,-.218,.042),(.015,.027,.021),'BlackPolymer',.001)
 grip_loft('PistolGrip',[(-.101,.014,-.041,.016),(-.095,.019,-.039,.022),(-.071,.020,-.032,.023),(-.040,.019,-.021,.024),(-.010,.017,-.010,.023),(.014,.015,-.004,.019)],'BlackPolymer')
 for x in (-.019,.019):
  panel=profile('GripInset',[(-.054,-.088),(-.030,-.088),(.000,-.026),(.000,-.008),(-.020,-.015),(-.049,-.064)],.002,'Rubber',.0003)
  for v in panel.data.vertices:v.co.x+=x
 for j in range(6):line('GripFrontTexture',[(x,-.015+j*.00035,-.024-j*.008) for x in (-.013,0,.013)],.0010,'Rubber')
 active='foreend'
 # Long free-float body with a reusable full quad-rail treatment.
 hand=loft('LongFreefloatBody',[(.157,.029,.064,.032),(.173,.034,.064,.034),(.389,.034,.064,.034),(.404,.029,.064,.030)],n=8,shape=2.6,bev=.001)
 cut(hand,(0,.283,.064),(.042,.265,.042),'Hollow foreend')
 # Large ventilation windows and smaller upper vents keep first-person readability.
 for y in [.194+j*.036 for j in range(6)]:cut(hand,(0,y,.059),(.105,.023,.013),'Side vent')
 for y in [.205+j*.041 for j in range(5)]:cut(hand,(0,y,.082),(.105,.022,.007),'Upper vent')
 cut(hand,(0,.405,.064),(.040,.040,.041),'Open foreend aperture')
 cylinder('BarrelOutside',(0,.457,.064),.009,.150,'Steel','Y',32)
 tube('FrontBarrelCollar',.405,.013,.013,.006,.064)
 tube('MuzzleDevice',.532,.036,.013,.005,.064)
 for j in range(3):cut(bpy.data.objects['MuzzleDevice'],(0,.522+j*.009,.075),(.009,.004,.013),'Muzzle port')
 # Top rail continuation.
 rail_box('HandguardTopRailSpine',(0,.285,.103),(.024,.258,.008),'Graphite',.0005)
 for j in range(24):rail_box('HandguardTopRailLug',(0,.161+j*.0105,.109),(.030,.006,.004),'Graphite',.0003)
 # Side and bottom rail spines/lugs: pronounced but kept below oversized toy scale.
 for x in (-.038,.038):
  rail_box('SideRailSpine',(x,.285,.064),(.006,.244,.026),'Graphite',.0005)
  for j in range(17):rail_box('SideRailLug',(x,.184+j*.013,.064),(.010,.007,.033),'Graphite',.0003)
 rail_box('BottomRailSpine',(0,.285,.024),(.027,.244,.006),'Graphite',.0005)
 for j in range(17):rail_box('BottomRailLug',(0,.184+j*.013,.020),(.034,.007,.010),'Graphite',.0003)
 for x in (-.034,.034):
  for y in (.174,.388):screw('HandguardFastener',x,y,.053,.003)
 # Folding front sight remains with the weapon and aligns to the rear sight.
 box('FrontSightBase',(0,.372,.118),(.030,.026,.010),'Steel',.001)
 profile('FrontSightLeaf',[(.361,.120),(.363,.149),(.371,.162),(.379,.149),(.381,.120)],.026,'Graphite',.0008)
 cut(bpy.data.objects['FrontSightLeaf'],(0,.371,.149),(.016,.050,.026),'Open front sight aperture')
 for x in (-.010,.010):box('FrontSightEar',(x,.371,.151),(.004,.012,.023),'Steel',.0006)
 cylinder('FrontSightPost',(0,.371,.142),.0015,.018,'Steel','Z',12,.0002)
 active='optic'
 # Optional compact open reflex; the shared catalog can replace this module.
 box('ReflexMount',(0,.022,.121),(.033,.050,.014),'Graphite',.001)
 box('ReflexWindowBase',(0,.032,.134),(.041,.028,.008),'Graphite',.001)
 for x in (-.020,.020):box('ReflexWindowSide',(x,.037,.151),(.004,.014,.035),'Graphite',.001)
 box('ReflexWindowTop',(0,.037,.169),(.042,.014,.004),'Graphite',.001)
 box('ReflexLens',(0,.038,.151),(.036,.0007,.030),'Lens',.0003)
 # A translucent display lens, not a functional ADS shader. AR only.
 lens=mats['Lens'];lp=lens.node_tree.nodes.get('Principled BSDF');lp.inputs['Alpha'].default_value=.18
 lens.surface_render_method='DITHERED'
 magazine(.032,'Steel')
 return {'support':(-.035,.270,.025),'muzzle':(0,.550,.064),'stock':(0,-.312,.054),'sight_back':(0,-.041,.151),'sight_front':(0,.371,.151),'optic_socket':(0,.018,.112),'ejection':(.031,.076,.071),'length_note':'original black long-rail AR-family carbine with modular reflex, steel magazine and first-person-ready external controls'}

def ak():
 global active
 active='receiver'
 profile('StampedReceiver',[(-.073,.025),(-.073,.076),(.164,.076),(.174,.060),(.174,.012),(.078,.005),(.054,.018),(-.028,.015)],.044,'Graphite',.0016)
 # Raised curved dust cover, not rectangular upper slab.
 loft('DustCover',[(-.071,.019,.075,.012),(-.059,.023,.080,.016),(.120,.023,.080,.016),(.143,.020,.078,.014)],'Steel',20,2.2,.0006)
 for j in range(3):line('CoverStamping',[(-.019,-.047+j*.007,.084),(-.012,-.047+j*.007,.096),(0,-.047+j*.007,.098),(.012,-.047+j*.007,.096),(.019,-.047+j*.007,.084)],.0009,'Graphite')
 for x in (-.023,.023):
  for y,z in [(-.055,.036),(-.038,.036),(.121,.035),(.140,.034),(.127,.056)]:
   cylinder('VisibleRivet',(x,y,z),.003,.0023,'Steel','X',16,.0005)
  box('ReceiverStampedDimple',(x,.09,.030),(.003,.035,.012),'Graphite',.0006)
 # Keep the semantic selector node for interface compatibility, but producer
 # feedback removes the long exposed selector plate on the charging-handle side.
 sel=empty('WPN_Selector',body)
 screw('SelectorPivot',.028,-.009,.045,.005)
 ch=empty('WPN_ChargeHandle',body)
 o=cylinder('ChargeStem',(.037,.056,.075),.004,.031,'Steel','X',16);o.parent=ch
 o=box('ChargeHandleEnd',(.054,.056,.074),(.010,.018,.008),'Steel',.001);o.parent=ch
 # Receiver magazine opening replaces the solid underside block.
 cut(bpy.data.objects['StampedReceiver'],(0,.108,.010),(.041,.072,.070))
 for x in (-.025,.025):box('WellEdge',(x,.108,.013),(.006,.069,.019),bev=.0008)
 line('RoundedTriggerGuard',[(0,.004,.016),(0,.011,-.017),(0,.023,-.025),(0,.047,-.025),(0,.059,-.012),(0,.059,.011)],.0027,'Steel',12)
 line('TriggerBlade',[(0,.033,.017),(0,.033,0),(0,.027,-.011)],.0026,'Steel')
 box('ReleasePaddle',(0,.070,-.002),(.015,.012,.025),'Steel',.0013)
 active='furniture'
 # Reference-driven fixed stock: broad shoulder, narrow wrist and a true
 # through-cut sling/lightening slot.  The silhouette is intentionally an
 # original game-art interpretation, not a traced commercial mesh.
 stock=loft('WoodFixedStock',[(-.340,.030,.013,.052),(-.326,.031,.014,.053),(-.294,.030,.020,.050),(-.250,.029,.027,.044),(-.205,.025,.038,.034),(-.155,.019,.048,.025),(-.112,.016,.052,.020),(-.074,.016,.052,.021)],'Walnut',24,3,.0018)
 cut_capsule(stock,(0,-.267,.028),.092,.024,.075,'Stock through slot')
 loft('StockButtplate',[(-.347,.031,.013,.052),(-.340,.031,.013,.052)],'Rubber',24,3,.0010)
 for z in (-.023,-.004,.015,.034,.053):
  box('ButtpadTread',(0,-.349,z),(.052,.0025,.0025),'Rubber',.0004)
 for x in (-.027,.027):screw('StockScrew',x,-.312,.010,.0035)
 # The supplied direction uses matching varnished wood rather than the older
 # dark polymer/bakelite grip.
 grip_loft('WoodPistolGrip',[(-.105,.014,-.048,.014),(-.100,.018,-.045,.021),(-.071,.020,-.034,.023),(-.037,.019,-.020,.024),(.006,.015,-.005,.019)],'Walnut')
 for x in (-.020,.020):
  line('GripEdgeWear',[(x,-.047,-.078),(x,-.031,-.048),(x,-.015,-.018)],.0009,'DarkWalnut',8)
 # Grip microtexture stays in the surface maps, no floating decorative wires.
 active='foreend'
 # Distinct lower palm swell and upper gas-tube cover.
 lower=loft('WoodLowerHandguard',[(.168,.020,.041,.020),(.181,.027,.039,.025),(.220,.029,.038,.024),(.278,.029,.040,.023),(.321,.026,.042,.021),(.340,.022,.045,.018)],'Walnut',24,3,.0012)
 loft('WoodUpperHandguard',[(.182,.018,.083,.014),(.198,.022,.084,.017),(.272,.022,.083,.016),(.316,.020,.083,.015),(.333,.017,.082,.013)],'Walnut',24,2,.0009)
 # Long side reliefs echo the reference handguard without copying texture art.
 for x in (-.0287,.0287):
  line('LowerHandguardRelief',[(x,.196,.038),(x,.232,.036),(x,.282,.038),(x,.323,.042)],.0013,'DarkWalnut',10)
 for x in (-.0215,.0215):
  line('UpperHandguardRelief',[(x,.202,.085),(x,.316,.085)],.0010,'DarkWalnut',8)
 for y in (.174,.340):loft('HandguardFerrule',[(y-.003,.024,.045,.025),(y+.003,.024,.045,.025)],'Steel',16,3,.0005)
 cylinder('BarrelOutside',(0,.373,.054),.009,.205,'Steel','Y',32)
 cylinder('GasTubeOutside',(0,.315,.087),.008,.085,'Steel','Y',24)
 profile('GasBlock',[(.335,.046),(.351,.046),(.351,.088),(.338,.099),(.330,.092)],.026,'Steel',.001)
 for y in (.304,.313,.322):tube('GasTubeBand',y,.003,.009,.005,.087,'Steel',20)
 # cleaning rod is exterior visual only
 cylinder('UnderBarrelRod',(0,.373,.033),.002,.168,'Steel','Y',16,.0002)
 profile('FrontSightBase',[(.434,.050),(.459,.050),(.455,.100),(.447,.112),(.440,.100)],.014,'Steel',.0008)
 # open sight ears and narrow post, avoids oversized rectangular aperture
 for x in (-.011,.011):box('FrontSightEar',(x,.447,.112),(.004,.014,.024),'Steel',.0008)
 cylinder('FrontSightPost',(0,.447,.111),.0016,.019,'Steel','Z',12,.0002)
 active='receiver'
 box('RearSightSupport',(0,.157,.090),(.024,.037,.028),'Steel',.001)
 box('RearSightBlock',(0,.157,.094),(.026,.037,.014),'Steel',.001)
 box('RearSightLeaf',(0,.154,.105),(.018,.056,.004),'Steel',.0005)
 for x in (-.006,.006):box('RearNotch',(x,.132,.110),(.006,.005,.008),'Steel',.0005)
 # Producer feedback: no tall side plate or bridge beam. The rail now sits
 # directly on the dust-cover/receiver line.
 box('OpticRailSpine',(0,.052,.103),(.036,.211,.007),'Graphite',.0005)
 for j in range(18):
  box('OpticRailLug',(0,-.047+j*.0115,.109),(.040,.0062,.004),'Graphite',.00035)
 # Compact open-window reflex sight.  Separate frame pieces preserve the
 # opening and keep the silhouette readable in first person.
 active='optic'
 box('ReflexMount',(0,.025,.119),(.031,.050,.015),'Graphite',.0010)
 box('ReflexWindowBase',(0,.040,.132),(.040,.027,.008),'Graphite',.0010)
 for x in (-.020,.020):
  box('ReflexWindowSide',(x,.045,.150),(.004,.013,.037),'Graphite',.0010)
 box('ReflexWindowTop',(0,.045,.168),(.042,.013,.004),'Graphite',.0010)
 cylinder('ReflexLens',(0,.046,.150),.016,.0007,'Lens','Y',32,0)
 cylinder('ReflexEmitter',(0,.030,.137),.004,.008,'Reticle','Y',16,.0003)
 # Longer slotted muzzle device and reinforced front assembly.
 active='foreend'
 tube('MuzzleExterior',.493,.036,.0125,.005,.054,'Steel',32)
 for j in range(3):
  cut(bpy.data.objects['MuzzleExterior'],(0,.486+j*.009,.065),(.009,.004,.012),'Muzzle side slot')
 box('MuzzleLock',(0,.468,.065),(.008,.010,.005),'Steel',.0005)
 for x in (-.024,.024):screw('HandguardPin',x,.180,.044,.003)
 magazine(.085,'Steel')
 # Preserve a non-degenerate optical axis: rear is the reflex lens plane,
 # front is a virtual point farther down the same line of sight.
 return {'support':(-.027,.255,.018),'muzzle':(0,.511,.054),'stock':(0,-.347,.013),'sight_back':(0,.046,.150),'sight_front':(0,.447,.150),'optic_socket':(0,.015,.1066),'ejection':(.029,.045,.078),'length_note':'reference-driven wood rifle exterior with extended handguard, receiver-mounted rail and optional open reflex; original artistic proportions'}

info=ar() if FAMILY=='ar' else ak()
if FAMILY=='ar':
 # Rebase semantic motion pivots; child mesh coordinates preserve rest geometry.
 for name,p in [('WPN_Bolt',(.022,.076,.071)),('WPN_ChargeHandle',(0,-.070,.092)),('WPN_Selector',(0,-.014,.029))]:
  node=bpy.data.objects[name];node.location=p
  for child in node.children:
   if child.type=='MESH':
    for v in child.data.vertices:v.co-=Vector(p)

# Explicit source triangulation is authoritative, not exporter-dependent n-gon tessellation.
# Boolean cuts can leave collinear polygons with nonzero face area but zero-area exported triangles.
for o in objects:
 bm=bmesh.new();bm.from_mesh(o.data)
 bmesh.ops.triangulate(bm,faces=list(bm.faces),quad_method='BEAUTY',ngon_method='EAR_CLIP')
 bmesh.ops.dissolve_degenerate(bm,dist=1e-7,edges=list(bm.edges))
 bmesh.ops.triangulate(bm,faces=list(bm.faces),quad_method='BEAUTY',ngon_method='EAR_CLIP')
 # Dissolve redundant collinear cut vertices before the final authoritative triangles.
 for attempt in range(6):
  bad=[f for f in bm.faces if f.calc_area()<1e-12]
  if not bad:break
  for f in bad:
   if not f.is_valid:continue
   vertices=list(f.verts)
   if len(vertices)!=3:continue
   mids=[v for v in vertices if (vertices[(vertices.index(v)+1)%3].co-v.co).dot(vertices[(vertices.index(v)+2)%3].co-v.co)<0]
   if mids:bmesh.ops.dissolve_verts(bm,verts=[mids[0]],use_face_split=False,use_boundary_tear=False)
  bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=1e-7)
  bmesh.ops.triangulate(bm,faces=list(bm.faces),quad_method='BEAUTY',ngon_method='EAR_CLIP')
 if any(f.calc_area()<1e-12 for f in bm.faces):raise RuntimeError('Unresolved degenerate source triangles '+o.name)
 bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(o.data);bm.free()

if FAMILY=='ar':
 hand=bpy.data.objects['LongFreefloatBody'];normals=[(0,0,0)]*len(hand.data.loops)
 for face in hand.data.polygons:
  face.use_smooth=False
  for li in face.loop_indices:normals[li]=tuple(face.normal)
 hand.data.normals_split_custom_set(normals)
active='receiver'
anchors={'WPN_Grip_R':((.022,-.018,-.005),body),'WPN_Support_L':(info['support'],body),'WPN_Magwell':((0,.108,.020),body),'WPN_MagazineSeated':(tuple(mag.location),body),'WPN_MagazineOut':((0,.108,-.280),body),'WPN_Muzzle':(info['muzzle'],body),'WPN_StockContact':(info['stock'],body),'WPN_SightRear':(info['sight_back'],body),'WPN_SightFront':(info['sight_front'],body),'WPN_MagazineGrip':((-.024,.025,-.040),mag)}
if FAMILY in ('ar','ak'):
 anchors['WPN_OpticSocket']=(info['optic_socket'],body)
 anchors['WPN_EjectionPort']=(info['ejection'],body)
for name,(p,parent) in anchors.items():e=empty(name,parent,p);e['interface_version']='realism-'+FAMILY+'-v1'
root['interface_version']='realism-'+FAMILY+'-v1';root['scope']='External-only game art; no production replacement';bpy.context.view_layer.update()
def bounds(obs,local=False):
 pts=[(v.co if local else o.matrix_world@v.co) for o in obs for v in o.data.vertices];lo=[min(p[i] for p in pts) for i in range(3)];hi=[max(p[i] for p in pts) for i in range(3)];return {'min':lo,'max':hi,'size':[hi[i]-lo[i] for i in range(3)]}
def cv(v):return [round(v[0],7),round(v[2],7),round(-v[1],7)]
meta={'interface_version':'realism-'+FAMILY+'-v1','unit':'metre','axes':{'source':'+X right, +Y forward, +Z up','runtime':'+X right, -Z forward, +Y up'},'origin':'new grip-region origin, not carbine-v1.0 interchangeable','root_transform':'identity / scale 1','family':FAMILY,'anchors':{n:{'parent':p.name,'position':cv(v),'rotation_quaternion_xyzw':[0,0,0,1]} for n,(v,p) in anchors.items()},'magazine_installed':cv(mag.location),'display_pull_vector':[0,-1,0],'display_pull_distance':.24,'display_path_scope':'art separation only, not real assembly or character reload approval','source_bounds':{'body':bounds([o for o in objects if o.parent!=groups['magazine']]),'magazine_seated':bounds([o for o in objects if o.parent==groups['magazine']])},'mesh_count':len(objects),'triangles':sum(sum(len(f.vertices)-2 for f in o.data.polygons) for o in objects),'modules':['core.gltf','foreend.gltf','furniture.gltf','magazine.gltf','optic.gltf'],'attachment_slots':({'optic':{'anchor':'WPN_OpticSocket','default':'embedded','compatible':['none','embedded','sq01_frameless','sq02_thinframe']}} if FAMILY in ('ar','ak') else {}),'effects':({'casing_ejection_anchor':'WPN_EjectionPort','ejection_local_direction':[1,0,0]} if FAMILY in ('ar','ak') else {}),'appearance_notes':info['length_note']}
(DEST/'interface.json').write_text(json.dumps(meta,indent=2)+'\n')
# Pack images in source, not dependent on a transient download folder.
bpy.ops.wm.save_as_mainfile(filepath=str(SRC/'source'/f'{FAMILY}.generated.blend'))
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=str(DEST/'whole.gltf'),export_format='GLTF_SEPARATE',use_selection=True,export_yup=True,export_extras=True,export_animations=False,export_image_format='AUTO')
print('REALISM_BUILD_DONE family=%s meshes=%d triangles=%d'%(FAMILY,meta['mesh_count'],meta['triangles']))
