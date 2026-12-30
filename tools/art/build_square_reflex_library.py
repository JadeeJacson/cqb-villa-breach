"""Original CQB square-reflex accessory library. Blender 4.5.3 LTS.
Run: blender -b --factory-startup --python THIS.py -- PROJECT DELIVERY [AK_CORE_GLTF]
Godot coordinates: +X right, +Y up, -Z forward; metres. No commercial meshes.
Generated native .blend is a real editable asset library, not a binary Git claim.
"""
import bpy, math, json, sys, base64, hashlib, re, struct, os
from pathlib import Path
from mathutils import Vector
args=sys.argv[sys.argv.index('--')+1:]
ROOT=Path(args[0]).resolve(); DELIVERY=Path(args[1]).resolve(); DELIVERY.mkdir(parents=True,exist_ok=True)
OUT=ROOT/'assets/models/optics/square_reflex_v1'; OUT.mkdir(parents=True,exist_ok=True)
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
for c in list(bpy.data.collections):
 if c.name != 'Collection': bpy.data.collections.remove(c)
scene=bpy.context.scene;scene.unit_settings.system='METRIC';scene.unit_settings.scale_length=1
scene.render.engine='CYCLES';scene.cycles.samples=16;scene.cycles.use_denoising=True
scene.render.resolution_x=1200;scene.render.resolution_y=900;scene.render.resolution_percentage=100
scene.world.use_nodes=True
scene.world.node_tree.nodes["Background"].inputs["Color"].default_value=(.18,.21,.24,1)
scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value=.25
scene.view_settings.view_transform='AgX'

def mat(name,color,metal=0,rough=.4,alpha=1):
 m=bpy.data.materials.new(name);m.diffuse_color=(*color,alpha);m.use_nodes=True
 p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(*color,alpha);p.inputs['Metallic'].default_value=metal;p.inputs['Roughness'].default_value=rough;p.inputs['Alpha'].default_value=alpha
 if alpha<1:m.surface_render_method='DITHERED';m.use_transparency_overlap=False
 return m
METAL=mat('Anodized graphite',(.085,.095,.105),.8,.33)
EDGE=mat('Machined titanium',(.24,.26,.28),.82,.3)
DARK=mat('Recess / rubber',(.018,.023,.026),.1,.65)
GLASS=mat('Optical window / clear cyan',(.32,.62,.64),.05,.14,.17)
SIDEGLASS=mat('Polished exposed glass edge',(.24,.58,.59),.12,.15,.36)
MARK=mat('Control inlay',(.6,.61,.56),.2,.45)
RED=mat('Emitter filter / dark red',(.23,.009,.007),.2,.25)
RETI=mat('Runtime reticle surface / transparent',(.1,.2,.2),0,.5,0)
COLL=None;ROOTNODE=None

def cv(p):return Vector((p[0],-p[2],p[1]))
def link(o):
 for c in list(o.users_collection):c.objects.unlink(o)
 COLL.objects.link(o)
 if ROOTNODE is not None:o.parent=ROOTNODE
 return o

def finish(o,name,material,bevel=0):
 o.name=name;link(o)
 if material:o.data.materials.append(material)
 if bevel:
  b=o.modifiers.new('Micro chamfer','BEVEL');b.width=min(bevel,min(o.dimensions)*.24);b.segments=3
  n=o.modifiers.new('Weighted corner normals','WEIGHTED_NORMAL');n.keep_sharp=True;n.weight=40
 return o

def box(name,pos,size,material=METAL,bevel=.0005):
 bpy.ops.mesh.primitive_cube_add(size=1,location=cv(pos));o=bpy.context.object;o.dimensions=(size[0],size[2],size[1]);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 return finish(o,name,material,bevel)

def mesh(name,verts,faces,material=METAL,bevel=0):
 me=bpy.data.meshes.new(name+'_mesh');me.from_pydata([cv(v) for v in verts],[],faces);me.update();o=bpy.data.objects.new(name,me);COLL.objects.link(o)
 # Recalculate outward normals instead of relying on a hand-wound axis conversion.
 import bmesh
 bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(me);bm.free()
 return finish(o,name,material,bevel)

def prism(name,outline,y0,y1,material=METAL,bevel=.0004):
 n=len(outline);v=[(x,y,z) for y in [y0,y1] for x,z in outline];f=[tuple(range(n-1,-1,-1)),tuple(range(n,2*n))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
 return mesh(name,v,f,material,bevel)

def cylinder(name,pos,r,depth,axis='X',material=EDGE,n=32):
 bpy.ops.mesh.primitive_cylinder_add(vertices=n,radius=r,depth=depth,location=cv(pos));o=bpy.context.object
 direction={'X':Vector((1,0,0)),'Y':Vector((0,0,1)),'Z':Vector((0,-1,0))}[axis]
 o.rotation_mode='QUATERNION';o.rotation_quaternion=Vector((0,0,1)).rotation_difference(direction)
 bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 return finish(o,name,material,.00013)

def screw(name,pos,axis='X',r=.002):
 cylinder(name+'_socket',pos,r*1.32,.00035,axis,DARK)
 shift={'X':(.0003,0,0),'Y':(0,.0003,0),'Z':(0,0,.0003)}[axis];p=tuple(a+b for a,b in zip(pos,shift))
 cylinder(name+'_head',p,r,.0006,axis,EDGE)
 # A dark hexagonal socket inside the head, not a decal floating over the lens.
 p=tuple(a+b*.8 for a,b in zip(p,shift));cylinder(name+'_hex_recess',p,r*.43,.00065,axis,DARK,6)

def empty(name,pos=(0,0,0)):
 o=bpy.data.objects.new(name,None);COLL.objects.link(o);o.location=cv(pos);o.parent=ROOTNODE;o.empty_display_size=.007
 return o

def rounded(w,h,r,segments=4):
 out=[]
 for cx,cy,a in [(w/2-r,h/2-r,0),(-w/2+r,h/2-r,90),(-w/2+r,-h/2+r,180),(w/2-r,-h/2+r,270)]:
  for i in range(segments+1):
   angle=math.radians(a+i*90/segments);out.append((cx+r*math.cos(angle),cy+r*math.sin(angle)))
 return out

def window(name,w=.030,h=.026,r=.0015,cy=.028,z=-.009):
 contour=rounded(w,h,r);n=len(contour);v=[(x,y+cy,zz) for zz in [z-.0004,z+.0004] for x,y in contour]
 f=[tuple(range(n-1,-1,-1)),tuple(range(n,2*n))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
 o=mesh(name,v,f,GLASS);o.data.materials.append(SIDEGLASS)
 for poly in o.data.polygons:
  if len(poly.vertices)==4:poly.material_index=1
 # UV-normalized actual planar reticle mesh; no painted/static red dot.
 o=mesh('LensReticleSurface',[(-w/2,cy-h/2,z+.00044),(w/2,cy-h/2,z+.00044),(w/2,cy+h/2,z+.00044),(-w/2,cy+h/2,z+.00044)],[(0,1,2,3)],RETI)
 uv=o.data.uv_layers.new(name='UVMap')
 for p in o.data.polygons:
  for li in p.loop_indices:
   co=o.data.vertices[o.data.loops[li].vertex_index].co;uv.data[li].uv=(co.x/w+.5,.5-(co.z-cy)/h)
 o['purpose']='runtime shader surface; transparent in geometry-only model'
 anchor=empty('OPTIC_Aperture',(0,cy,z+.00044));anchor['width_m']=w;anchor['height_m']=h;anchor['corner_radius_m']=r;anchor['forward_axis']='-Z'


def ring():
 outer=rounded(.035,.031,.004);inner=rounded(.0305,.0265,.0018);n=len(outer);verts=[]
 for z,path in [(-.011,outer),(-.007,outer),(-.011,inner),(-.007,inner)]:
  verts.extend((x,y+.028,z) for x,y in path)
 faces=[]
 for i in range(n):
  j=(i+1)%n;faces.extend([(i,j,n+j,n+i),(2*n+i,3*n+i,3*n+j,2*n+j),(i,2*n+i,2*n+j,j),(n+i,n+j,3*n+j,3*n+i)])
 return mesh('ThinSquareProtectionFrame',verts,faces,METAL,.00022)

def begin(name):
 global COLL,ROOTNODE
 COLL=bpy.data.collections.new(name);scene.collection.children.link(COLL);ROOTNODE=None
 root=bpy.data.objects.new(name,None);COLL.objects.link(root);ROOTNODE=root
 root['unit']='metre';root['forward']='-Z (Godot)';root['version']='square-reflex-v1';root['license']='original project asset; no third-party model or logo'
 return root

def optic(name,framed):
 root=begin(name)
 # Flat-top 21.2mm rail interface. Jaws are low clamps, not a riser or side bridge.
 outline=[(-.013,-.023),(.013,-.023),(.015,-.020),(.015,.021),(.011,.025),(-.011,.025),(-.015,.021),(-.015,-.020)]
 prism('LowMountBase',outline,.0003,.0052)
 for side in [-1,1]:
  # Narrow jaws reach just under the rail head, but not across its solid centre.
  profile=[(.0085,-.004),(.01085,-.0024),(.01085,.0012),(.015,.0012),(.015,-.003),(.0135,-.004)]
  n=len(profile);v=[(side*x,y,z) for z in [-.006,.018] for x,y in profile]
  f=[tuple(range(n-1,-1,-1)),tuple(range(n,2*n))]+[(j,(j+1)%n,(j+1)%n+n,j+n) for j in range(n)]
  mesh('RailClampJaw_L' if side<0 else 'RailClampJaw_R',v,f,METAL,.00012)
 cylinder('CrossBolt_Rear',(0,-.001,.009),.00125,.030,'X',DARK)
 screw('ClampTension',(.0151,-.0008,.009),'X',.0023)
 # A recoil key fits one slot in the included display rail.
 box('RecoilKey',(0,-.001,.008415),(.014,.003,.0048),EDGE,.00016)
 # Tapered electronics shell: lower deck supports the window only at the bottom.
 outline=[(-.0128,-.0218),(.0128,-.0218),(.0142,-.019),(.0142,.020),(.0107,.023),(-.0107,.023),(-.0142,.020),(-.0142,-.019)]
 prism('ElectronicsDeck',outline,.0052,.0126,METAL,.00065)
 # Bottom-only glass shoe and gasket: frameless variant has no upper/side metal.
 box('WindowBottomShoe',(0,.0134,-.009),(.033,.0033,.0072),EDGE,.00035)
 box('WindowBottomGasket',(0,.0150,-.009),(.0304,.0009,.0024),DARK,.00013)
 window('ExposedSquareGlass' if not framed else 'ProtectedSquareGlass')
 if framed:ring()
 # Rear open emitter well; no cylinder housing around the optical window.
 box('EmitterWell',(0,.0132,.0125),(.010,.0022,.008),DARK,.00045)
 box('EmitterFilter',(0,.0144,.0102),(.0044,.00035,.0022),RED,.00012)
 # Battery side cover, edge seam, fastener, + / - soft buttons.
 box('BatterySeal',(-.01435,.0093,.006),(.0006,.0065,.017),DARK,.00025)
 box('BatterySideDoor',(-.01475,.0093,.006),(.00055,.0055,.0158),METAL,.0003)
 screw('BatteryDoor',(-.01515,.0093,.009),'X',.0012)
 for idx,z in enumerate([.002,.014]):
  box('BrightnessButton_'+str(idx),(.0149,.0093,z),(.0015,.0048,.0055),DARK,.0006)
  box('ButtonHorizontal_'+str(idx),(.01572,.0093,z),(.00015,.00042,.0025),MARK,.0001)
  if idx==0:box('ButtonVertical',(.01575,.0093,z),(.00015,.0025,.00042),MARK,.0001)
 screw('Elevation',(0,.0130,.020),'Y',.0017)
 screw('Windage',(.0146,.0089,-.016),'X',.0015)
 # Fine machining channels are solid mesh, no textures or borrowed logos.
 for i in range(3):box('DeckChannel_'+str(i),(0,.01285,.0000+i*.003),(.020,.00018,.00028),DARK,.00006)
 empty('OPTIC_Mount')
 root['style']='thin open square protection frame' if framed else 'frameless exposed square lens'
 COLL.asset_mark();COLL.asset_data.description=('Original CQB '+root['style']+' / low rail clamp / metres')
 for tag in ['CQB','Optic','Square','LowMount']:COLL.asset_data.tags.new(tag)
 return COLL


def rail():
 root=begin('AK_DustCover_TopRail')
 # Modular virtual top rail; shape reference only, not MIL-STD manufacturing certification.
 profile=[(-.0075,0),(.0075,0),(.0075,.003),(.0106,.005),(.0106,.0075),(-.0106,.0075),(-.0106,.005),(-.0075,.003)]
 # A continuous lower spine. Individually model teeth with real open transverse slots.
 verts=[(x,y,z) for z in [-.063,.063] for x,y in profile[:4]+profile[6:]]
 box('RailSpine',(0,.0015,0),(.015,.003,.126),METAL,.0002)
 for i in range(12):
  z=-.05665+i*.01001
  pp=[(-.0075,.003),(.0075,.003),(.0106,.005),(.0106,.0075),(-.0106,.0075),(-.0106,.005)]
  v=[(x,y,zz) for zz in [z-.002395,z+.002395] for x,y in pp];n=len(pp)
  f=[tuple(range(n-1,-1,-1)),tuple(range(n,2*n))]+[(j,(j+1)%n,(j+1)%n+n,j+n) for j in range(n)]
  mesh('RailTooth_%02d'%i,v,f,METAL,.00012)
 # Top entry fixing sockets recessed into two narrow exposed spine slots.
 for z in [-.03162,.03845]:screw('RailFixing_'+str(z),(0,.0031,z),'Y',.0020)
 for z in [-.018,.028]:box('CoverTopPad_'+str(z),(0,-.00155,z),(.006,.0031,.008),METAL,.00008)
 empty('RAIL_ClampDatum',(0,.0075,0))
 root['ak_install_position']=[0,.0991,-.015]
 root['interface_scope']='art attachment matched to candidate dust-cover bounding geometry, not weapon production integration or mechanical certification'
 COLL.asset_mark();COLL.asset_data.description='AK cover-top modular rail / 126mm / no side bridge';COLL.asset_data.tags.new('Rail')
 return COLL

collections=[optic('SQ01_Frameless',False),optic('SQ02_ThinFrame',True),rail()]

# Export self-contained runtime glTF plus regular binary GLB delivery.
report={'schema':1,'blender':bpy.app.version_string,'unit':'metre','runtime_axes':'+X right, +Y up, -Z forward','source_axes':'+X right, +Y forward, +Z up','scope':'original modular optic assets; no FPS animation/player modification','models':{}}
for coll,stem in zip(collections,['sq01_frameless','sq02_thinframe','ak_dustcover_toprail']):
 bpy.ops.object.select_all(action='DESELECT')
 for o in coll.objects:o.select_set(True)
 bpy.context.view_layer.objects.active=next(o for o in coll.objects if o.type=='EMPTY' and o.parent is None)
 options=dict(use_selection=True,export_yup=True,export_animations=False,export_extras=True,export_apply=True,export_cameras=False,export_lights=False)
 bpy.ops.export_scene.gltf(filepath=str(OUT/(stem+'.gltf')),export_format='GLTF_SEPARATE',**options)
 doc=json.loads((OUT/(stem+'.gltf')).read_text(encoding="utf-8"))
 for kind in ['buffers','images']:
  for item in doc.get(kind,[]):
   u=item.get('uri','')
   if u and not u.startswith('data:'):
    p=OUT/u;mime='application/octet-stream' if kind=='buffers' else 'image/png';item['uri']='data:'+mime+';base64,'+base64.b64encode(p.read_bytes()).decode();p.unlink()
 for node in doc.get('nodes',[]):
  if 'name' in node:node['name']=re.sub(r'\.\d+$','',node['name'])
 (OUT/(stem+'.gltf')).write_text(json.dumps(doc,separators=(',',':')))
 # Pack the same canonical-name glTF into a standard binary GLB (one embedded buffer).
 binary=base64.b64decode(doc['buffers'][0]['uri'].split(',',1)[1]);gdoc=json.loads(json.dumps(doc));gdoc['buffers'][0].pop('uri')
 j=json.dumps(gdoc,separators=(',',':')).encode();j+=b' ' *((-len(j))%4);binary+=b'\0' *((-len(binary))%4)
 glb=struct.pack('<4sII',b'glTF',2,28+len(j)+len(binary))+struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(binary),b'BIN\0')+binary
 (DELIVERY/(stem+'.glb')).write_bytes(glb)
 triangles=0
 for o in coll.objects:
  if o.type=='MESH':
   ev=o.evaluated_get(bpy.context.evaluated_depsgraph_get());me=ev.to_mesh();triangles+=sum(len(p.vertices)-2 for p in me.polygons);ev.to_mesh_clear()
 report['models'][stem]={'root':coll.name,'mesh_objects':sum(o.type=='MESH' for o in coll.objects),'triangles_evaluated':triangles,'gltf_bytes':(OUT/(stem+'.gltf')).stat().st_size,'sha256':hashlib.sha256((OUT/(stem+'.gltf')).read_bytes()).hexdigest()}

# Asset-library view: distinct collections arranged for viewport inspection only via collection visibility.
for i,c in enumerate(collections):c.hide_render=True;c.hide_viewport=i!=0
scene.camera=None
bpy.ops.wm.save_as_mainfile(filepath=str(DELIVERY/'CQB_SquareReflex_Library.blend'))
for c in collections:c.hide_viewport=False

# Real geometry product previews, not generated concept art.
STAGE=bpy.data.collections.new('PreviewStage_not_exported');scene.collection.children.link(STAGE)
def stage_link(o):
 for c in list(o.users_collection):c.objects.unlink(o)
 STAGE.objects.link(o)
 return o
floor_mat=mat('Preview slate',(.075,.090,.100),.2,.55)
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.005));floor=stage_link(bpy.context.object);floor.data.materials.append(floor_mat)
def aim(o,p):o.rotation_euler=(Vector(p)-o.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.object.camera_add();camera=stage_link(bpy.context.object);scene.camera=camera;camera.data.type='ORTHO';camera.data.clip_start=.001;camera.data.clip_end=10
for name,pos,power,size in [('Key',(.09,-.1,.15),.65,.12),('Rim',(-.07,.06,.10),.45,.09),('Soft',(.03,.10,.12),.20,.11)]:
 bpy.ops.object.light_add(type='AREA',location=pos);o=stage_link(bpy.context.object);o.name=name;o.data.energy=power;o.data.shape='DISK';o.data.size=size;aim(o,(0,0,.02))
for coll,stem in zip(collections,['sq01_frameless','sq02_thinframe','ak_dustcover_toprail']):
 coll.hide_render=False
 for view,pos,target,scale in [('hero',(.075,-.095,.070),(0,0,.020),.090),('eye',(0,-.15,.020),(0,0,.020),.075)]:
  if os.getenv('OPTIC_PREVIEW_ONLY') and view not in os.environ['OPTIC_PREVIEW_ONLY'].split(','):continue
  if stem=='ak_dustcover_toprail' and view=='eye':continue
  if stem=='ak_dustcover_toprail':pos=(.095,-.115,.10);target=(0,0,.005);scale=.16
  camera.location=pos;aim(camera,target);camera.data.ortho_scale=scale;scene.render.filepath=str(DELIVERY/(stem+'_'+view+'.png'));bpy.ops.render.render(write_still=True)
 coll.hide_render=True
# Separate AK core fit preview. Reference mesh is NEVER exported or put in the asset .blend.
reference_path=Path(args[2]).resolve() if len(args)>2 else ROOT/'assets/models/weapons/realism_v1/ak/core.gltf'
if reference_path.exists():
 bpy.ops.import_scene.gltf(filepath=str(reference_path))
 railcoll=collections[2];railcoll.hide_render=False;railtop=.0991+.0075
 rroot=next(o for o in railcoll.objects if o.parent is None);rroot.location=cv((0,.0991,-.015))
 for coll,stem in zip(collections[:2],['sq01_frameless','sq02_thinframe']):
  coll.hide_render=False;r=next(o for o in coll.objects if o.parent is None);r.location=cv((0,railtop,-.015))
  floor.hide_render=True
  camera.location=(.16,-.22,.22);aim(camera,cv((0,.070,-.015)));camera.data.ortho_scale=.295
  scene.render.filepath=str(DELIVERY/(stem+'_ak_fit.png'));bpy.ops.render.render(write_still=True)
  coll.hide_render=True;r.location=(0,0,0)
 rroot.location=(0,0,0)
(OUT/'build-report.json').write_text(json.dumps(report,indent=2));print('OPTIC_LIBRARY_EXPORT_DONE',json.dumps(report))
