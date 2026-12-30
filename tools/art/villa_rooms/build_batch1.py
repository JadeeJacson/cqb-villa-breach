"""Approved north bedroom, standalone only. Never exports existing villa assets.
blender --background --python tools/art/villa_rooms/build_batch1.py -- --project REPO --textures CACHE/processed
Shared helper is hash-pinned and only its modelling prefix executes.
"""
from pathlib import Path
import sys,json,hashlib,math,importlib.util
import bpy
from mathutils import Vector
argv=sys.argv[sys.argv.index('--')+1:];root=Path(argv[argv.index('--project')+1]).resolve();tex=Path(argv[argv.index('--textures')+1]).resolve()
base=root/'tools/art/build_villa_living.py'
assert hashlib.sha256(base.read_bytes()).hexdigest()==json.loads((root/'data/levels/villa_rooms/batch1.json').read_text(encoding="utf-8"))['helper_sha256']
ns={'__file__':str(base),'__name__':'room_helpers'}
sys.argv=[str(base),'--','--project',str(root),'--textures',str(tex)]
exec(compile(base.read_text(encoding="utf-8").split('# Architectural shells retain')[0],str(base),'exec'),ns)
spec=json.loads((root/'data/levels/villa_rooms/batch1.json').read_text(encoding="utf-8"))
box=ns['box'];rounded=ns['rounded'];cushion=ns['cushion'];lathe=ns['lathe'];rod=ns['rod'];tube=ns['tube'];ball=ns['ball'];seam=ns['seam'];begin=ns['begin'];MAT=ns['MAT'];scene=ns['scene'];modules={}
def group(name):
 begin(name);modules[name]=ns['CURRENT']
def B(n,c,s,m='VL_Walnut',b=.01):return box(n,c,s,m,b)
Y=3.4
# Independently authored building envelope; these do not replace UpperNorth.
group('bedroom_shell')
for r in spec['geometry']:B(r['id'],r['center'],r['size'],r['material'],0)
group('bedroom_joinery')
# Skirting follows actual door and window boundaries, never bridges the portal.
for c,s in [([2.25,Y+.075,-5.13],[4.3,.15,.045]),([5.89,Y+.075,-7.8],[.045,.15,5.35]),([.13,Y+.075,-7.8],[.045,.15,5.35]),([3,Y+.075,-10.47],[5.74,.15,.045])]:B('Skirting',c,s,b=.004)
for x in [4.6,5.8]:
 for z in [-5.135,-4.865]:B('DoorJamb',[x,Y+1.1,z],[.065,2.2,.06],b=.003)
for z in [-5.135,-4.865]:B('DoorArchitrave',[5.2,Y+2.23,z],[1.33,.07,.06],b=.003)
# Actual window glazing and mullions; fixed window is not another traversal bypass.
for x in [1.4,4.0]:B('WindowJamb',[x,Y+1.875,-10.57],[.055,1.75,.095],'VL_BlackMetal',.003)
for y in [Y+1,Y+2.75]:B('WindowTrack',[2.7,y,-10.57],[2.655,.055,.095],'VL_BlackMetal',.003)
B('WindowMullion',[2.7,Y+1.875,-10.55],[.045,1.69,.065],'VL_BlackMetal',.002)
B('Glazing',[2.7,Y+1.875,-10.575],[2.56,1.69,.012],'VL_Glass',0)
B('WindowSill',[2.7,Y+.97,-10.39],[2.72,.055,.34],'VL_Stone',.005)
# Curtain mesh from scratch, adjustable individually in editable source.
group('bedroom_curtains')
for center in [1.1,4.3]:
 verts=[];faces=[]
 for iy in range(25):
  yy=Y+.08+2.95*iy/24
  for ix in range(33):
   t=ix/32;xx=center+(t-.5)*.58;zz=-10.24+.055*math.sin(t*math.tau*5)+.009*math.sin(yy*2+t*7)
   verts.append(tuple(ns['point']([xx,yy,zz])))
 for iy in range(24):
  for ix in range(32):
   a=iy*33+ix;faces.append((a,a+1,a+34,a+33))
 mesh=bpy.data.meshes.new('PleatedLinen');mesh.from_pydata(verts,[],faces);mesh.update();ob=bpy.data.objects.new('PleatedLinen',mesh);bpy.context.collection.objects.link(ob);ns['register'](ob,'PleatedLinen','VL_Curtain');ns['uv_project'](ob,.65)
 for p in mesh.polygons:p.use_smooth=True
rod('CurtainRail',[.73,Y+3.065,-10.24],[4.68,Y+3.065,-10.24],.012,'VL_BlackMetal',16)
group('bedroom_bed')
x=2.7;z=-9.05
rounded('TimberBase',[x,Y+.22,z],[1.96,.20,2.28],'VL_Walnut',.10)
for xx in [x-.78,x+.78]:
 for zz in [z-.87,z+.87]:lathe('Foot',[xx,Y,zz],[(0,.026),(.13,.026),(.15,.035)],'VL_Brass',16)
cushion('Mattress',[x,Y+.46,z],[1.84,.27,2.14],'VL_FabricOat')
seam('MattressPiping',[x,0,z],1.80,2.10,Y+.555)
cushion('UpholsteredHeadboard',[x,Y+.73,-10.15],[2.05,1.20,.13],'VL_FabricOlive')
for xx in [x-.46,x+.46]:
 cushion('Pillow',[xx,Y+.70,-9.75],[.78,.19,.47],'VL_FabricOat')
 seam('PillowPiping',[xx,0,-9.75],.75,.44,Y+.755,r=.05)
# Duvet with editable folds, thickness and hanging foot silhouette, not a slab.
verts=[];faces=[]
for j in range(33):
 t=j/32;zz=-9.52+t*1.73
 for i in range(33):
  u=i/32;xx=x+(u-.5)*2.02
  edge=max(0,abs(u-.5)-.41)*2.0;foot=max(0,t-.90)*1.35
  yy=Y+.618-.19*edge-.30*foot+.017*math.sin(u*math.tau*4.3+t*7)*math.sin(math.pi*t)
  verts.append(tuple(ns['point']([xx,yy,zz])))
for j in range(32):
 for i in range(32):a=j*33+i;faces.append((a,a+1,a+34,a+33))
mesh=bpy.data.meshes.new('DrapedDuvet');mesh.from_pydata(verts,[],faces);mesh.update();ob=bpy.data.objects.new('DrapedDuvet',mesh);bpy.context.collection.objects.link(ob);ns['register'](ob,'DrapedDuvet','VL_FabricOat');ns['uv_project'](ob,.65)
for p in mesh.polygons:p.use_smooth=True
ns['activate'](ob);m=ob.modifiers.new('Duvet hem thickness','SOLIDIFY');m.thickness=.008;bpy.ops.object.modifier_apply(modifier=m.name)
# Olive folded runner is soft and visibly rounded.
cushion('BedRunner',[x,Y+.657,-8.34],[1.90,.065,.46],'VL_FabricOlive')
group('bedroom_nightstands')
for xx in [1.35,4.05]:
 rounded('NightstandBody',[xx,Y+.30,-9.80],[.52,.52,.48],'VL_Walnut',.035)
 B('DrawerFront',[xx,Y+.37,-9.552],[.48,.19,.022],b=.005)
 rod('DrawerPull',[xx-.075,Y+.38,-9.524],[xx+.075,Y+.38,-9.524],.004,'VL_Brass')
 B('StoneTop',[xx,Y+.58,-9.80],[.55,.035,.51],'VL_Stone',.006)
# Bedside lamps: open fabric shades; diffuser has no cast-shadow in runtime.
group('bedroom_luminaires')
for xx in [1.35,4.05]:
 lathe('LampBase',[xx,Y+.60,-9.80],[(0,.09),(.016,.10),(.025,.085)],'VL_Brass',24)
 rod('LampStem',[xx,Y+.62,-9.80],[xx,Y+.94,-9.80],.008,'VL_Brass',16)
 lathe('BedsideShade',[xx,Y+.92,-9.80],[(0,.16),(.010,.163),(.24,.115),(.25,.110),(.244,.103),(.013,.152),(0,.16)],'VL_FabricOat',32)
 lathe('BedsideDiffuser',[xx,Y+.955,-9.80],[(0,.035),(.08,.042),(.09,.025)],'VL_Practical',20)
lathe('CeilingRose',[3,Y+3.01,-7.45],[(0,.10),(.032,.10)],'VL_BlackMetal',24)
rod('PendantCable',[3,Y+3.04,-7.45],[3,Y+2.66,-7.45],.002,'VL_BlackMetal',8)
lathe('PendantShade',[3,Y+2.44,-7.45],[(0,.32),(.02,.33),(.20,.23),(.23,.065),(.245,.038),(.23,.055),(.195,.217),(.025,.318),(0,.309),(0,.32)],'VL_Brass',40)
lathe('PendantDiffuser',[3,Y+2.45,-7.45],[(0,.282),(.018,.295),(.026,.28)],'VL_Practical',32)
group('bedroom_wardrobe')
B('WardrobeCarcass',[.48,Y+1.21,-6.80],[.64,2.38,2.05],b=.012)
for i in range(4):
 zz=-7.55+i*.51
 B('RecessedDoor',[.816,Y+1.20,zz],[.025,2.30,.487],b=.007)
 rod('WardrobePull',[.856,Y+1.01,zz+.10],[.856,Y+1.32,zz+.10],.006,'VL_Brass',16)
B('WardrobePlinth',[.48,Y+.06,-6.80],[.60,.12,2.00],'VL_BlackMetal',.003)
group('bedroom_console')
B('WritingTop',[5.42,Y+.76,-9.08],[.72,.065,1.36],b=.01)
for zz in [-9.64,-8.52]:
 for xx in [5.16,5.67]:rod('DeskLeg',[xx,Y,zz],[xx,Y+.73,zz],.02,'VL_BlackMetal',16)
B('DeskDrawer',[5.44,Y+.61,-9.52],[.60,.23,.43],b=.009)
rod('DeskPull',[5.10,Y+.61,-9.66],[5.10,Y+.61,-9.39],.004,'VL_Brass')
# Upholstered writing stool has a unified coarse collider, not individual legs.
for xx in [4.99,5.37]:
 for zz in [-9.27,-8.89]:rod('StoolLeg',[xx,Y,zz],[xx,Y+.44,zz],.016,'VL_Walnut',12)
rounded('StoolSeat',[5.18,Y+.45,-9.08],[.52,.08,.52],'VL_Walnut',.08)
cushion('StoolPad',[5.18,Y+.51,-9.08],[.48,.08,.48],'VL_FabricOlive')
group('bedroom_details')
B('Notebook',[5.42,Y+.808,-9.2],[.27,.032,.21],'VL_BookGreen',.003)
B('NotebookPages',[5.42,Y+.808,-9.2],[.252,.021,.20],'VL_Paper',.001)
rod('Pen',[5.26,Y+.832,-9.31],[5.47,Y+.832,-9.31],.003,'VL_Brass',12)
lathe('WaterCup',[4.05,Y+.60,-9.58],[(0,.031),(.074,.035),(.080,.031),(.074,.027),(.010,.027)],'VL_Ceramic',24)
for i in range(3):B('NightstandBook',[1.35,Y+.615+i*.024,-9.63],[.22,.021,.16],['VL_BookOchre','VL_Paper','VL_BookGreen'][i],.002)
# Original relief art beside wardrobe, no generated lettering.
B('ArtFrame',[.14,Y+1.91,-8.28],[.045,.72,.88],b=.004)
B('ArtField',[.169,Y+1.91,-8.28],[.010,.64,.80],'VL_Paper',.001)
ball('ClayRelief',[.178,Y+1.97,-8.43],[.012,.33,.28],'VL_Clay',24,16)
ball('InkRelief',[.180,Y+1.77,-8.11],[.012,.20,.32],'VL_Ink',24,16)
# Move the complete writing set to the south wall; east bedside aisle stays open.
from mathutils import Matrix
pivot=ns['point']([5.42,Y,-9.08]);destination=ns['point']([3,Y,-5.65])
turn=Matrix.Translation(destination) @ Matrix.Rotation(-math.pi/2,4,'Z') @ Matrix.Translation(-pivot)
for ob in modules['bedroom_console'] + [q for q in modules['bedroom_details'] if any(t in q.name for t in ['Notebook','Pen'])]:
 ob.matrix_world=turn @ ob.matrix_world
group('bedroom_rug')
rounded('WovenRug',[2.88,Y+.009,-7.74],[3.05,.018,1.60],'VL_Rug',.05)
for zz in [-8.46,-7.02]:B('RugBinding',[2.88,Y+.020,zz],[2.9,.003,.022],'VL_FabricOlive',0)
group('bedroom_door_leaf')
B('WalnutLeaf',[.60,1.099,0],[1.2,2.162,.055],b=.006)
for xx in [.11,1.09]:B('EdgeRebate',[xx,1.10,-.031],[.014,1.91,.005],'VL_BlackMetal',.001)
for yy in [.14,2.06]:B('CrossRebate',[.60,yy,-.031],[.98,.014,.005],'VL_BlackMetal',.001)
for zz in [-.045,.045]:
 rod('HandleStem',[1.07,1.02,zz],[1.07,1.02,zz+math.copysign(.02,zz)],.01,'VL_Brass',16)
 rod('Lever',[1.07,1.02,zz+math.copysign(.02,zz)],[.962,1.02,zz+math.copysign(.02,zz)],.009,'VL_Brass',16)
for yy in [.28,1.11,1.95]:rod('Hinge',[.008,yy-.055,0],[.008,yy+.055,0],.011,'VL_Brass',16)
# Hide the library-local leaf; create an editable layout instance at the real hinge.
for ob in modules['bedroom_door_leaf']:ob.hide_render=True;ob.hide_set(True)
for original in modules['bedroom_door_leaf']:
 ob=original.copy();ob.data=original.data.copy();bpy.context.collection.objects.link(ob);ob.hide_render=False;ob.hide_set(False);ob.location+=ns['point']([4.6,Y,-5]);ob['layout_door']=True
# Authoring-only lights; Godot fixture loads exact spec values separately.
for r in spec['lighting']:
 dat=bpy.data.lights.new('AUTHORING_'+r['id'],'POINT');dat.energy=r['energy']*90;dat.color=r['color'];dat.shadow_soft_size=.09
 ob=bpy.data.objects.new(dat.name,dat);bpy.context.collection.objects.link(ob);ob.location=ns['point'](r['position'])
scene['room_stage']='independent_furnished_bedroom_not_publicly_integrated';scene['baseline']=spec['baseline'];scene['approved_floor_y']=Y
bpy.ops.file.pack_all()
source=root/'art_sources/villa_rooms/batch1';out=root/'assets/environment/villa_rooms/batch1';source.mkdir(parents=True,exist_ok=True);out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=str(source/'north_bedroom.generated.blend'),compress=True)
helper_spec=importlib.util.spec_from_file_location('embed',root/'tools/art/embed_gltf.py');helper=importlib.util.module_from_spec(helper_spec);helper_spec.loader.exec_module(helper)
entries=[]
def export(name,items,catalog=False):
 copies=[]
 for original in items:
  ob=original.copy();ob.data=original.data.copy();bpy.context.collection.objects.link(ob);ob.hide_render=False;ob.hide_set(False);ob.parent=None;ob.matrix_world=original.matrix_world.copy()
  if not catalog:
   for i,m in enumerate(ob.data.materials):
    if m and any(n.type=='TEX_IMAGE' for n in m.node_tree.nodes):
     ph=bpy.data.materials.get('ROOM_EXPORT_'+m.name) or ns['flat_material']('ROOM_EXPORT_'+m.name,(.6,.55,.48));ob.data.materials[i]=ph
  copies.append(ob)
 if name!='bedroom_shell':
  groups={}
  for ob in copies:groups.setdefault(ob.data.materials[0].name,[]).append(ob)
  copies=[]
  for mat,objs in groups.items():
   bpy.ops.object.select_all(action='DESELECT')
   for ob in objs:ob.select_set(True)
   bpy.context.view_layer.objects.active=objs[0]
   if len(objs)>1:bpy.ops.object.join()
   ob=bpy.context.object;ob.name=name+'__'+mat.replace('ROOM_EXPORT_','');copies.append(ob)
 bpy.ops.object.select_all(action='DESELECT')
 for ob in copies:ob.select_set(True)
 glb=source/(name+'.glb');bpy.ops.export_scene.gltf(filepath=str(glb),export_format='GLB',use_selection=True,export_animations=False,export_extras=True,export_apply=True,export_cameras=False,export_lights=False,export_jpeg_quality=87)
 doc=helper.write(glb,out/(name+'.gltf'))
 for m in doc.get('materials',[]):m['name']=m.get('name','').replace('ROOM_EXPORT_','')
 if name=='bedroom_shell':
  for n in doc['nodes']:
   if 'mesh' in n:n['name']=n.get('extras',{}).get('source_id',n.get('name'))
 path=out/(name+'.gltf');path.write_text(json.dumps(doc,separators=(',',':'),sort_keys=True)+'\n')
 entries.append({'id':name,'file':path.name,'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'bytes':path.stat().st_size,'meshes':len(doc.get('meshes',[])),'triangles':sum(doc['accessors'][p['indices']]['count']//3 for m in doc.get('meshes',[]) for p in m['primitives']),'type':'catalog' if catalog else 'geometry'})
 for ob in copies:bpy.data.objects.remove(ob,do_unlink=True)
for name,items in modules.items():export(name,items)
for family in ['oak','walnut','linen','stone','plaster']:
 bpy.ops.mesh.primitive_plane_add(size=1);ob=bpy.context.object;ob.data.materials.append(ns['CATALOG'][family]);export('material_'+family,[ob],True);bpy.data.objects.remove(ob,do_unlink=True)
manifest={'version':1,'baseline':spec['baseline'],'stage':scene['room_stage'],'blender':bpy.app.version_string,'exporter_version':'.'.join(map(str,__import__('io_scene_gltf2').bl_info['version'])),'editable_source':'art_sources/villa_rooms/batch1/north_bedroom.generated.blend','assets':entries,'generator_sha256':hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),'spec_sha256':hashlib.sha256((root/'data/levels/villa_rooms/batch1.json').read_bytes()).hexdigest(),'binary_source_sha256':hashlib.sha256((source/'north_bedroom.generated.blend').read_bytes()).hexdigest(),'shared_files_changed':False}
(out/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
print('BEDROOM_BUILD_OK',json.dumps({'assets':len(entries),'triangles':sum(x['triangles'] for x in entries),'bytes':sum(x['bytes'] for x in entries)}),flush=True)
