"""Add an editable service wing to a rebuilt villa source; production files untouched.
blender --background --python tools/art/build_villa_service.py -- --project REPO --textures CACHE/processed
The resulting blend is an authoring checkpoint, NOT a playable mission.
"""
from pathlib import Path
import sys,json,hashlib,importlib.util
import bpy
from mathutils import Vector
argv=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
skip_renders='--skip-renders' in argv
if skip_renders:
 argv.remove('--skip-renders');sys.argv.remove('--skip-renders')
# Reuse established modelling/PBR helpers without executing the base build/export.
root=Path(argv[argv.index('--project')+1]).resolve() if '--project' in argv else Path(__file__).resolve().parents[2]
base=root/'tools/art/build_villa_living.py';namespace={'__file__':str(base),'__name__':'villa_source_helpers'}
base_text=base.read_text(encoding="utf-8");assert '# Architectural shells retain' in base_text,'base helper boundary changed; re-audit required'
exec(compile(base_text.split('# Architectural shells retain')[0],str(base),'exec'),namespace)
source=root/'art_sources/villa_living.generated.blend'
if not source.is_file():raise FileNotFoundError('Rebuild the living wing first: '+str(source))
bpy.ops.wm.open_mainfile(filepath=str(source))
scene=bpy.context.scene;spec_path=root/'data/levels/villa_service_wing.json';spec=json.loads(spec_path.read_text(encoding="utf-8"))
namespace['scene']=scene;namespace['MAT']={m.name:m for m in bpy.data.materials};namespace['PROTOTYPES']={}
for ob in list(bpy.data.objects):
 if ob.get('source_id') in spec['remove_base_geometry']:bpy.data.objects.remove(ob,do_unlink=True)
# Remove the old decorative front leaf and its children; it is not a dynamic door.
for ident in spec['remove_base_instances']:
 parent=bpy.data.objects.get(ident)
 if parent is None:raise ValueError('missing audited base instance: '+ident)
 for child in list(parent.children_recursive):bpy.data.objects.remove(child,do_unlink=True)
 bpy.data.objects.remove(parent,do_unlink=True)
collection=bpy.data.collections.new('SERVICE_WING_AUTHORING');scene.collection.children.link(collection)
bpy.context.view_layer.active_layer_collection=bpy.context.view_layer.layer_collection.children[collection.name]
begin=namespace['begin'];box=namespace['box'];rod=namespace['rod'];lathe=namespace['lathe'];rounded=namespace['rounded'];tube=namespace['tube'];ball=namespace['ball']
materials=namespace['MAT'];materials['VS_Paint']=namespace['flat_material']('VS_Paint',(.25,.31,.28),.62)
materials['VS_Steel']=namespace['flat_material']('VS_Steel',(.42,.47,.48),.29,.85)
materials['VS_Rubber']=namespace['flat_material']('VS_Rubber',(.02,.025,.028),.95)
materials['VS_Counter']=namespace['pbr_material']('VS_Counter','stone',(.68,.72,.71),.2)
modules={}
def group(name):
 begin(name);modules[name]=namespace['CURRENT']
def fixture(id):return next(r for r in spec['fixtures'] if r['id']==id)
def cabinet(id,front='x'):
 r=fixture(id);x,y,z=r['center'];w,h,d=r['size']
 # Panel carcass leaves the sink cavity empty; collision remains a coarse body.
 box(id+'BasePanel',[x,.15,z],[w,.04,d],'VL_Walnut',.004)
 if front=='x':
  box(id+'BackPanel',[x-w/2+.02,y,z],[.04,h,d],'VL_Walnut',.004)
  box(id+'FrontStretcher',[x+w/2-.02,h-.014,z],[.04,.028,d],'VL_Walnut',.002)
  for zz in [z-d/2+.02,z+d/2-.02]:box(id+'EndPanel',[x,y,zz],[w,h,.04],'VL_Walnut',.004)
 else:
  box(id+'BackPanel',[x,y,z-d/2+.02],[w,h,.04],'VL_Walnut',.004)
  box(id+'FrontStretcher',[x,h-.014,z+d/2-.02],[w,.028,.04],'VL_Walnut',.002)
  for xx in [x-w/2+.02,x+w/2-.02]:box(id+'EndPanel',[xx,y,z],[.04,h,d],'VL_Walnut',.004)
 if front=='x':
  for j in range(round(d/.55)):
   zz=z-d/2+(j+.5)*d/round(d/.55);box(id+'Inset',[x+w/2+.012,y,zz],[.028,h-.04,d/round(d/.55)-.025],'VS_Paint',.008);rod(id+'Pull',[x+w/2+.035,y+.1,zz-.07],[x+w/2+.035,y+.1,zz+.07],.004,'VL_Brass')
 else:
  for j in range(round(w/.55)):
   xx=x-w/2+(j+.5)*w/round(w/.55);box(id+'Inset',[xx,y,z+d/2+.012],[w/round(w/.55)-.025,h-.04,.028],'VS_Paint',.008);rod(id+'Pull',[xx-.07,y+.1,z+d/2+.038],[xx+.07,y+.1,z+d/2+.038],.004,'VL_Brass')
 box(id+'ToeKick',[x,.06,z],[w-.06,.12,d-.06],'VL_BlackMetal',.003)

group('service_shell')
for r in spec['geometry']:
 if r['kind']!='floor':box(r['id'],r['center'],r['size'],r['material'],0)
group('service_floors')
for r in spec['geometry']:
 if r['kind']=='floor':box(r['id'],r['center'],r['size'],r['material'],0)
group('service_joinery')
for p in spec['portals']:
 a,b=p['interval'];f=p['fixed'];horizontal=p['axis']=='x'
 for end in [a,b]:
  box(p['id']+'Jamb',[end,1.1,f] if horizontal else [f,1.1,end],[.065,2.2,.27] if horizontal else [.27,2.2,.065],'VL_Walnut',.004)
 box(p['id']+'Lintel',[(a+b)/2,2.23,f] if horizontal else [f,2.23,(a+b)/2],[b-a+.12,.07,.27] if horizontal else [.27,.07,b-a+.12],'VL_Walnut',.004)
# Rolling garage door is closed scenery, not a fourth free bypass.
for i in range(12):box('GarageDoorPanel',[4.1,.12+i*.235,-13.875],[2.75,.228,.06],'VS_Paint',.004)
for x in [2.67,5.53]:box('GarageDoorTrack',[x,1.48,-13.83],[.07,2.9,.07],'VS_Steel',.002)

group('kitchen_cabinets');cabinet('KitchenWestCabinet');cabinet('KitchenNorthCabinet','z')
# Real sink opening: countertop perimeter + open basin, no solid cover over a black decal.
x=.46;z=-5.1
for zz,length in [(-6.095,1.21),(-4.055,1.31)]:box('WestCounterRun',[x,.963,zz],[.74,.042,length],'VS_Counter',.005)
for xx in [.145,.775]:box('SinkCounterRail',[xx,.963,z],[.11,.042,.78],'VS_Counter',.005)
box('BasinFloor',[.46,.80,z],[.50,.018,.73],'VS_Steel',.008)
for xx in [.20,.72]:box('SinkSide',[xx,.87,z],[.02,.16,.76],'VS_Steel',.005)
for zz in [z-.38,z+.38]:box('SinkEnd',[.46,.87,zz],[.54,.16,.02],'VS_Steel',.005)
lathe('Drain',[.46,.813,z],[(0,.022),(.003,.025)],'VL_BlackMetal',20)
tube('Gooseneck',[[.15,.987,z-.43],[.15,1.19,z-.43],[.23,1.27,z-.43],[.44,1.27,z-.43],[.47,1.20,z-.43]],.012,'VS_Steel')
rod('Mixer',[.13,1.02,z-.40],[.13,1.09,z-.40],.009,'VS_Steel')
box('NorthCounter',[4.05,.963,-6.54],[2.9,.042,.74],'VS_Counter',.005)
box('Splashback',[4.05,1.23,-6.865],[2.9,.46,.035],'VS_Counter',.004)
box('HobGlass',[4.0,.99,-6.53],[.65,.014,.50],'VL_TVGlass',.007)
for xx in [3.82,4.18]:
 for zz in [-6.68,-6.38]:lathe('Burner',[xx,1.002,zz],[(0,.078),(.002,.078)],'VS_Steel',28)
box('OvenInset',[4.05,.48,-6.192],[.62,.58,.027],'VL_BlackMetal',.004)
box('OvenWindow',[4.05,.45,-6.173],[.49,.35,.014],'VL_TVGlass',.007)
rod('OvenPull',[3.82,.70,-6.145],[4.28,.70,-6.145],.007,'VS_Steel')
box('HoodChimney',[4.0,2.47,-6.69],[.27,.95,.25],'VS_Steel',.005)
box('HoodCanopy',[4.0,1.97,-6.53],[.78,.09,.60],'VS_Steel',.012)

group('kitchen_island');r=fixture('KitchenIsland');box('IslandBody',r['center'],r['size'],'VS_Paint',.012)
# Keep all island details relative to the authored body. Runtime voxel erosion
# exposed the former 0.775m east aisle as disconnected; the body moves with art.
ix,iy,iz=r['center']
box('IslandStone',[ix,.989,iz],[1.47,.05,1.0],'VS_Counter',.009)
for dx in [-.38,.02,.42]:
 xx=ix+dx
 box('DrawerFront',[xx,.70,iz+.466],[.37,.32,.025],'VL_Walnut',.004);rod('DrawerPull',[xx-.08,.72,iz+.49],[xx+.08,.72,iz+.49],.004,'VL_Brass')
box('CuttingBoard',[ix-.25,1.025,iz+.02],[.38,.018,.27],'VL_Walnut',.006)
lathe('UtensilPot',[ix+.42,1.02,iz-.20],[(0,.055),(.11,.06),(.125,.057),(.12,.045),(.012,.04)],'VL_Ceramic',24)
for i in range(3):rod('SpoonStem',[ix+.40+i*.016,1.04,iz-.20],[ix+.40+i*.016,1.25,iz-.18],.003,'VL_Walnut');ball('SpoonBowl',[ix+.40+i*.016,1.26,iz-.18],[.015,.045,.009],'VL_Walnut',12,8)

group('kitchen_fridge');r=fixture('Fridge');box('FridgeBody',r['center'],r['size'],'VS_Steel',.022)
for y,h in [(.39,.70),(1.42,1.30)]:box('FridgeDoor',[5.44,y,-4.0],[.74,h,.045],'VS_Paint',.016);rod('FridgePull',[5.16,y-.2,-4.04],[5.16,y+.2,-4.04],.008,'VS_Steel')

group('utility_equipment')
for yy in [.67,1.58]:
 box('HeaterWallPlate',[8.46,yy,-9.85],[.42,.10,.055],'VS_Steel',.004)
 box('HeaterStandOff',[8.46,yy,-9.70],[.10,.085,.28],'VS_Steel',.003)
lathe('InsulatedHeater',[8.46,.42,-9.37],[(0,.21),(.05,.28),(1.44,.28),(1.49,.22)],'VL_Ceramic',40)
for xx in [8.28,8.62]:tube('HeaterPipe',[[xx,1.91,-9.37],[xx,2.12,-9.37],[xx,2.12,-9.77],[xx,.25,-9.77]],.014,'VS_Steel')
rod('ValveCross',[8.19,2.1,-9.37],[8.37,2.1,-9.37],.008,'VL_Brass')
r=fixture('UtilityCabinet');box('ClosedElectricalEnclosure',r['center'],r['size'],'VS_Paint',.014)
box('CabinetFront',[6.75,.9,-9.35],[.035,1.7,.72],'VS_Steel',.005)
for i in range(8):box('CabinetVent',[6.774,1.37+i*.03,-9.35],[.004,.012,.46],'VL_BlackMetal',0)
for zz in [-9.62,-9.42,-9.22]:tube('Conduit',[[6.48,1.81,zz],[6.48,2.43,zz],[8.55,2.43,zz]],.008,'VS_Steel')
# Service meter, cable tray and manual shutoff are set dressing, not gameplay toggles.
box('MeterBox',[8.73,1.46,-8.17],[.24,.40,.42],'VS_Paint',.012)
box('MeterWindow',[8.58,1.49,-8.17],[.02,.15,.23],'VL_TVGlass',.003)
rod('CableTray',[6.3,2.73,-9.5],[8.6,2.73,-9.5],.035,'VS_Steel')

group('garage_workbench')
box('WorkbenchTop',[5.52,.936,-11.8],[.78,.07,2.9],'VL_Walnut',.009)
for xx in [5.25,5.77]:
 for zz in [-13,-10.6]:box('BenchLeg',[xx,.44,zz],[.06,.88,.06],'VS_Steel',.003)
box('LowerShelf',[5.52,.17,-11.8],[.66,.045,2.75],'VS_Paint',.003)
box('Pegboard',[5.85,1.61,-11.8],[.035,1.07,2.84],'VS_Paint',.002)
for i in range(7):
 zz=-12.8+i*.3;rod('ToolHook',[5.82,1.9,zz],[5.75,1.9,zz],.004,'VS_Steel');rod('Spanner',[5.76,1.64,zz],[5.76,1.87,zz],.010,'VS_Steel');ball('SpannerHead',[5.76,1.87,zz],[.019,.056,.042],'VS_Steel',12,8)
box('Toolbox',[5.49,.995,-12.4],[.38,.13,.60],'VL_Clay',.006)
rod('ToolboxHandle',[5.49,1.13,-12.58],[5.49,1.13,-12.22],.006,'VL_BlackMetal')

group('garage_shelf')
for xx in [.18,.72]:
 for zz in [-11.62,-9.28]:box('ShelfPost',[xx,1.0,zz],[.045,2.0,.045],'VS_Steel',.002)
for y in [.1,.6,1.1,1.6,1.97]:box('ShelfTray',[.45,y,-10.45],[.60,.035,2.48],'VS_Paint',.003)
for i,y in enumerate([.15,.65,1.15]):
 for j in range(3):box('StorageCase',[.45,y+.18,-11.2+j*.73],[.43,.36,.54],'VL_Paper' if j%2 else 'VS_Rubber',.014)
# Explicit empty parking bay: no cuboid pretend car.
for x in [1.5,3.6]:box('ParkingPaint',[x,.003,-11.0],[.045,.005,4.8],'VL_Paper',0)
box('ParkingPaintEnd',[2.55,.003,-13.4],[2.1,.005,.045],'VL_Paper',0)

group('service_luminaires')
for x,z,length in [(3.25,-5.0,1.25),(7.5,-5.85,.8),(7.5,-8.5,.8),(3,-10.5,2.4)]:
 box('FixtureHousing',[x,3.075,z],[length,.09,.19],'VL_BlackMetal',.008)
 box('OpalDiffuser',[x,3.019,z],[length-.04,.018,.15],'VL_Practical',.005)
# Native Blender authoring illumination. No claim of Godot light/shadow acceptance.
for row in json.loads((root/spec['base_spec']).read_text(encoding="utf-8"))['lighting']:
 data=bpy.data.lights.new('Authoring_'+row['id'],'POINT');data.energy=row['energy']*95;data.color=row['color'];data.shadow_soft_size=.10
 ob=bpy.data.objects.new(data.name,data);collection.objects.link(ob);ob.location=namespace['point'](row['position'])
for id,x,z,size,power in [('Kitchen',3.25,-5,1.3,210),('Hall',7.5,-5.8,.85,110),('Utility',7.5,-8.5,.85,95),('Garage',3,-10.5,2.4,290)]:
 data=bpy.data.lights.new('Authoring_'+id,'AREA');data.energy=power;data.shape='RECTANGLE';data.size=size;data.size_y=.16;data.color=(1,.88,.72)
 ob=bpy.data.objects.new(data.name,data);collection.objects.link(ob);ob.location=namespace['point']([x,3.0,z]);ob.rotation_euler=(0,0,0)
scene['service_stage']=spec['stage'];scene['runtime_integration']='pending; do not load overlay on top of unmodified base walls';scene['remove_base_geometry']=','.join(spec['remove_base_geometry'])
# Export geometry using named shared-PBR placeholders, preserving textures in blend.
helper_spec=importlib.util.spec_from_file_location('embed_gltf',root/'tools/art/embed_gltf.py');helper=importlib.util.module_from_spec(helper_spec);helper_spec.loader.exec_module(helper)
out=root/'assets/environment/villa_service';out.mkdir(parents=True,exist_ok=True);entries=[]
for name,items in modules.items():
 copies=[]
 for original in items:
  ob=original.copy();ob.data=original.data.copy();collection.objects.link(ob);ob.parent=None;ob.matrix_world=original.matrix_world.copy()
  for i,m in enumerate(ob.data.materials):
   if m and (m.name.startswith('VL_') or m.name=='VS_Counter') and any(n.type=='TEX_IMAGE' for n in m.node_tree.nodes):
    p=bpy.data.materials.get('EXPORT_'+m.name) or namespace['flat_material']('EXPORT_'+m.name,(.55,.52,.46));p['shared_binding']=m.name;ob.data.materials[i]=p
  copies.append(ob)
 # Join runtime detail by material, but keep native source parts individually editable.
 if name not in ['service_shell','service_floors']:
  grouped={}
  for ob in copies:grouped.setdefault(ob.data.materials[0].name,[]).append(ob)
  copies=[]
  for material,grouped_objects in grouped.items():
   bpy.ops.object.select_all(action='DESELECT')
   for ob in grouped_objects:ob.select_set(True)
   bpy.context.view_layer.objects.active=grouped_objects[0]
   if len(grouped_objects)>1:bpy.ops.object.join()
   ob=bpy.context.object;ob.name=name+'__'+material.replace('EXPORT_','');copies.append(ob)
 bpy.ops.object.select_all(action='DESELECT')
 for ob in copies:ob.select_set(True)
 glb=root/'art_sources'/(name+'.glb');bpy.ops.export_scene.gltf(filepath=str(glb),export_format='GLB',use_selection=True,export_animations=False,export_extras=True,export_apply=True)
 path=out/(name+'.gltf');doc=helper.write(glb,path)
 for m in doc.get('materials',[]):
  if m.get('name','').startswith('EXPORT_'):m['name']=m['name'][7:]
 path.write_text(json.dumps(doc,separators=(',',':'),sort_keys=True)+'\n')
 triangles=sum(doc['accessors'][p.get('indices',p['attributes']['POSITION'])]['count']//3 for mesh in doc.get('meshes',[]) for p in mesh['primitives'])
 entries.append({'id':name,'file':path.name,'bytes':path.stat().st_size,'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'triangles':triangles,'meshes':len(doc.get('meshes',[]))})
 for ob in copies:bpy.data.objects.remove(ob,do_unlink=True)
assert sum(e['meshes'] for e in entries)<=spec['budget']['service_mesh_instances']
assert sum(e['triangles'] for e in entries)<=spec['budget']['service_triangles']
assert sum(e['bytes'] for e in entries)<=spec['budget']['service_gltf_bytes']
manifest={'version':1,'stage':spec['stage'],'blender_version':bpy.app.version_string,'assets':entries,'shared_PBR_binding':'requires existing villa material catalogs plus VS_Counter stone; runtime adapter pending','binary_source':'art_sources/villa_service.generated.blend; generated binary not Git LFS versioned','source_sha256':{str(p.relative_to(root)):hashlib.sha256(p.read_bytes()).hexdigest() for p in [Path(__file__).resolve(),spec_path,base,root/spec['base_spec']]},'production_runtime_changed':False}
(out/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
bpy.ops.file.pack_all();bpy.ops.wm.save_as_mainfile(filepath=str(root/'art_sources/villa_service.generated.blend'),compress=True)
print('SERVICE_BUILD_OK',json.dumps({'modules':len(entries),'triangles':sum(e['triangles'] for e in entries),'bytes':sum(e['bytes'] for e in entries)}),flush=True)
if skip_renders:sys.exit(0)
# Three source-layout views. This is Cycles CPU, not an engine screenshot.
world=bpy.data.worlds.new('ServiceAuthoringWorld');scene.world=world;world.use_nodes=True;world.node_tree.nodes['Background'].inputs[0].default_value=(.06,.075,.10,1);world.node_tree.nodes['Background'].inputs[1].default_value=.16
scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=16;scene.cycles.use_denoising=True;scene.render.resolution_x=960;scene.render.resolution_y=600;scene.render.resolution_percentage=100
cam_data=bpy.data.cameras.new('ServiceReview');cam=bpy.data.objects.new('ServiceReview',cam_data);collection.objects.link(cam);scene.camera=cam;cam_data.lens=21;cam_data.clip_start=.04
renders=root/'docs/qa/villa-service-recovery/source-renders';renders.mkdir(parents=True,exist_ok=True)
for name,position,target in [('kitchen',[1.3,1.68,-3.5],[3.7,1.3,-6.2]),('utility',[7.5,1.68,-7.3],[7.6,1.4,-9.2]),('garage',[1.6,1.68,-7.65],[4.25,1.15,-11.8]),('kitchen_sink',[2.35,1.68,-3.72],[.46,1.05,-5.1])]:
 cam.location=namespace['point'](position);cam.rotation_euler=(namespace['point'](target)-cam.location).to_track_quat('-Z','Y').to_euler();scene.render.filepath=str(renders/(name+'.png'));bpy.ops.render.render(write_still=True)
print('SERVICE_SOURCE_RENDER_OK',flush=True)
