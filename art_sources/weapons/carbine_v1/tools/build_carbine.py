"""Original external-only AR-pattern carbine study. Blender 4.5.4 LTS.
Never writes hand-refined sources; no internal mechanism or manufacturing model.
"""
import bpy, bmesh, math, json, pathlib, base64
from mathutils import Vector
ROOT=pathlib.Path(__file__).resolve().parents[4]
SRC=ROOT/'art_sources/weapons/carbine_v1'; OUT=ROOT/'assets/models/weapons/carbine_v1'
assert bpy.app.version[:3]==(4,5,4), bpy.app.version_string
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
bpy.context.scene.unit_settings.system='METRIC';bpy.context.scene.unit_settings.scale_length=1.0
for p in [SRC/'source',OUT]:p.mkdir(parents=True,exist_ok=True)
def empty(name, parent=None, pos=(0,0,0)):
 o=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(o);o.empty_display_type='ARROWS';o.empty_display_size=.045;o.parent=parent;o.location=pos;return o
root=empty('WPN_Carbine');body=empty('WPN_Body',root);mag=empty('WPN_Magazine',root,(0,.101,-.062))
root['interface_version']='carbine-v1.0';root['unit']='metre';root['forward']='+Y Blender / -Z glTF';root['scope']='External game-art study only'
mag['removal_direction']='-Z Blender / -Y glTF';mag['removal_distance_m']=.22
materials={}
for name,color,metal,rough in [('AnodizedGraphite',(.115,.135,.15,1),.7,.36),('PolymerSlate',(.14,.17,.18,1),0,.65),('RubberCharcoal',(.028,.035,.038,1),0,.86),('SatinSteel',(.22,.24,.25,1),.85,.29),('SightFrame',(.065,.077,.085,1),.45,.4)]:
 m=bpy.data.materials.new(name);m.use_nodes=True;p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=color;p.inputs['Metallic'].default_value=metal;p.inputs['Roughness'].default_value=rough;materials[name]=m
meshes=[]
def finish(o,name,parent,material,bevel=.002):
 o.name=name; o.data.name=name; bpy.context.view_layer.objects.active=o
 bm=bmesh.new();bm.from_mesh(o.data);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(o.data);bm.free()
 if bevel:
  b=o.modifiers.new('Soft external edges','BEVEL');b.width=bevel;b.segments=3;b.affect='EDGES';bpy.ops.object.modifier_apply(modifier=b.name)
 for f in o.data.polygons:f.use_smooth=True
 n=o.modifiers.new('Area weighted surface normals','WEIGHTED_NORMAL');n.keep_sharp=True; n.weight=50;bpy.ops.object.modifier_apply(modifier=n.name)
 # Bake all authored geometry into its part frame, no negative/nonuniform scale.
 bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
 for v in o.data.vertices:v.co+=o.location
 o.location=(0,0,0);o.parent=parent;o.data.materials.append(materials[material]);meshes.append(o);return o
def box(name,pos,size,mat='AnodizedGraphite',parent=body,b=.002):
 bpy.ops.mesh.primitive_cube_add(size=1,location=pos);o=bpy.context.object;o.dimensions=size;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);return finish(o,name,parent,mat,b)
def profile(name,yz,width,mat='PolymerSlate',parent=body,b=.003):
 vs=[(x,y,z) for x in [-width/2,width/2] for y,z in yz];n=len(yz);fs=[tuple(range(n-1,-1,-1)),tuple(range(n,n*2))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)];me=bpy.data.meshes.new(name);me.from_pydata(vs,[],fs);me.update();o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o);o.select_set(True);return finish(o,name,parent,mat,b)
def ring(name,y,length,outer,inner,z,mat='SatinSteel',N=32):
 vs=[(r*math.cos(2*math.pi*i/N),yp,z+r*math.sin(2*math.pi*i/N)) for yp in [y-length/2,y+length/2] for r in [outer,inner] for i in range(N)];fs=[]
 for i in range(N):
  j=(i+1)%N;fs.extend([(i,j,2*N+j,2*N+i),(N+j,N+i,3*N+i,3*N+j),(i,N+i,N+j,j),(2*N+j,3*N+j,3*N+i,2*N+i)])
 me=bpy.data.meshes.new(name);me.from_pydata(vs,[],fs);me.update();o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o);o.select_set(True);return finish(o,name,body,mat,.0006)
# Stable animation envelope: stock, grip, receiver, open fore-end and optic.
profile('StockShell',[(-.211,.025),(-.211,.108),(-.143,.108),(-.080,.079),(-.047,.079),(-.047,.054),(-.166,.030)],.060)
box('Buttpad',(0,-.217,.062),(.078,.012,.084),'RubberCharcoal',b=.003)
box('StockCheek',(0,-.165,.105),(.051,.10,.011),'PolymerSlate',b=.003)
profile('UpperReceiver',[(-.065,.040),(-.065,.09),(.138,.09),(.158,.073),(.158,.040)],.060,'AnodizedGraphite')
# Lower receiver avoids a solid box filling the magazine-well opening.
box('LowerRear',(0,-.030,.029),(.052,.07,.035),b=.003)
box('LowerBridge',(0,.030,.033),(.05,.05,.026))
profile('PistolGrip',[(-.028,.021),(.029,.021),(.015,-.080),(-.024,-.080),(-.031,-.019)],.034,'RubberCharcoal',b=.005)
# Trigger guard is a visible perimeter with finger clearance, not a filled slab.
box('GuardRear',(0,.025,-.004),(.011,.010,.050),b=.0015)
box('GuardBottom',(0,.039,-.028),(.011,.038,.008),b=.0015)
box('GuardFront',(0,.057,-.004),(.011,.009,.050),b=.0015)
box('TriggerVisual',(0,.041,-.004),(.008,.005,.02),'SatinSteel',b=.001)
# Genuine exterior well aperture. Cosmetic upper overlap is .008 m, not welding.
box('MagwellLeft',(-.025,.101,.016),(.011,.080,.045),b=.002)
box('MagwellRight',(.025,.101,.016),(.011,.080,.045),b=.002)
box('MagwellRear',(0,.058,.016),(.06,.009,.045),b=.002)
box('MagwellFront',(0,.144,.016),(.06,.009,.045),b=.002)
# Free standing removable magazine; all local to WPN_Magazine.
profile('MagazineShell',[(-.029,.085),(.029,.085),(.032,.025),(.053,-.057),(.037,-.075),(-.022,-.075),(-.030,-.025)],.038,'PolymerSlate',mag,b=.003)
box('MagazineBase',(0,.010,-.077),(.043,.066,.012),'RubberCharcoal',mag,b=.002)
box('MagazineCollar',(0,0,.032),(.04,.063,.010),'PolymerSlate',mag,b=.001)
# Open handguard: perimeter/long rails, real gaps, no solid decorative black rectangle.
for x in [-.029,.029]:box('HandguardSide_'+('L' if x<0 else 'R'),(x,.258,.054),(.010,.19,.055),'PolymerSlate',b=.003)
box('HandguardLower',(0,.258,.028),(.058,.19,.010),'PolymerSlate',b=.003)
box('HandguardUpper',(0,.258,.081),(.053,.19,.012),'AnodizedGraphite',b=.002)
ring('BarrelExterior',.415,.160,.011,.004,.057)
ring('MuzzleExterior',.514,.040,.016,.006,.057)
ring('BarrelCollar',.358,.015,.014,.008,.057)
box('TopRail',(0,.155,.098),(.042,.39,.010),b=.0015)
for j in range(17):box('RailRidge_%02d'%j,(0,-.022+j*.022,.106),(.048,.010,.006),b=.0008)
box('OpticMount',(0,-.008,.119),(.034,.052,.024),'SightFrame',b=.002)
# Open reflex housing: sight axis is not blocked by a fake opaque lens.
for x in [-.021,.021]:box('OpticSide_'+str(x),(x,-.008,.154),(.008,.032,.052),'SightFrame',b=.002)
box('OpticTop',(0,-.008,.181),(.046,.032,.008),'SightFrame',b=.002)
box('OpticBase',(0,-.008,.130),(.046,.032,.008),'SightFrame',b=.002)
# Silhouette-first exterior refinement; same v1.0 envelope and contact anchors.
def cut_external(target, name, pos, size, parent=body):
 bpy.ops.mesh.primitive_cube_add(size=1,location=pos);tool=bpy.context.object;tool.name=name;tool.dimensions=size;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 # Cutter points are in the target part frame, no production collision effects.
 tool.parent=parent
 bpy.context.view_layer.objects.active=target
 mod=target.modifiers.new(name,'BOOLEAN');mod.operation='DIFFERENCE';mod.solver='EXACT';mod.object=tool;bpy.ops.object.modifier_apply(modifier=mod.name);bpy.data.objects.remove(tool,do_unlink=True)
 bm=bmesh.new();bm.from_mesh(target.data);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(target.data);bm.free()
 n=target.modifiers.new('Refined surface normals','WEIGHTED_NORMAL');n.keep_sharp=True;bpy.ops.object.modifier_apply(modifier=n.name)
 return target
stock=next(o for o in meshes if o.name=='StockShell')
cut_external(stock,'Stock external relief',(0,-.158,.059),(.080,.062,.023))
cut_external(stock,'Stock clean receiver seam',(0,.05,.06),(.080,.230,.20))
receiver=next(o for o in meshes if o.name=='UpperReceiver')
cut_external(receiver,'Exterior port recess',(.029,.073,.066),(.016,.072,.023))
box('PortDarkInset',(.022,.073,.066),(.002,.068,.019),'RubberCharcoal',b=.0004)
box('ReceiverSidePanel',(-.030,.032,.064),(.002,.085,.036),'AnodizedGraphite',b=.0004)
box('ForeendJunction',(0,.160,.057),(.057,.023,.048),'AnodizedGraphite',b=.002)
for side in ['L','R']:
 handguard=next(o for o in meshes if o.name=='HandguardSide_'+side)
 for j in range(5):
  cut_external(handguard,'Vent_'+side+str(j),(-.029 if side=='L' else .029,.19+j*.030,.058),(.025,.018,.020))
for x in [-.019,.019]:
 for j in range(3):
  box('MagazineRib_%s_%d'%(x,j),(x,-.015+j*.018,-.018),(.002,.006,.070),'PolymerSlate',mag,b=.0008)

anchors={
 'WPN_Grip_R':((.023,-.004,.005),body),
 'WPN_Support_L':((-.027,.232,.022),body),
 'WPN_Magwell':((0,.101,.015),body),
 'WPN_MagazineSeated':((0,.101,-.062),body),
 'WPN_MagazineOut':((0,.101,-.282),body),
 'WPN_Muzzle':((0,.534,.057),body),
 'WPN_StockContact':((0,-.223,.062),body),
 'WPN_SightRear':((0,-.075,.155),body),
 'WPN_SightFront':((0,.085,.155),body),
 'WPN_MagazineGrip':((-.024,.01,-.020),mag),
}
for name,(pos,parent) in anchors.items():
 e=empty(name,parent,pos);e['semantic']=name.removeprefix('WPN_');e['interface_version']='carbine-v1.0'
bpy.context.view_layer.update()
def bounds(objects):
 pts=[o.matrix_world@v.co for o in objects for v in o.data.vertices];lo=[min(p[i] for p in pts) for i in range(3)];hi=[max(p[i] for p in pts) for i in range(3)];return {'min':lo,'max':hi,'size':[hi[i]-lo[i] for i in range(3)]}
def convert(v):return [round(v[0],7),round(v[2],7),round(-v[1],7)]
meta={'interface_version':'carbine-v1.0','unit':'metre','blender_axes':{'right':'+X','up':'+Z','forward':'+Y'},'runtime_axes':{'right':'+X','up':'+Y','forward':'-Z'},'origin':'grip geometric centre','root_transform':'identity, scale 1','removal_vector':[0,-1,0],'removal_distance_m':.22,'anchors':{n:{'parent':p.name,'position':convert(v),'rotation_quaternion_xyzw':[0,0,0,1],'scale':[1,1,1]} for n,(v,p) in anchors.items()},'magazine_installed':{'position':convert(mag.location),'rotation_quaternion_xyzw':[0,0,0,1],'scale':[1,1,1]},'source_bounds_blender':{'body':bounds([o for o in meshes if o.parent==body]),'magazine_seated':bounds([o for o in meshes if o.parent==mag])},'triangles':sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in meshes),'mesh_count':len(meshes),'materials':list(materials),'source':'original project external appearance; no external models/textures','legacy_aim_reference':{'root_position':[.145,1.479,-.415],'root_rotation_quaternion_xyzw':[0,0,0,1],'status':'placement reference only; not human hold acceptance'}}
(OUT/'interface.json').write_text(json.dumps(meta,indent=2)+'\n')
bpy.ops.wm.save_as_mainfile(filepath=str(SRC/'source/carbine_v1.generated.blend'))
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=str(OUT/'carbine_v1.gltf'),export_format='GLTF_SEPARATE',use_selection=True,export_yup=True,export_extras=True,export_animations=False)
# Standard UTF-8 glTF 2.0 with embedded base64 buffer, not a mislabeled GLB.
p=OUT/'carbine_v1.gltf';d=json.loads(p.read_text(encoding="utf-8"))
for b in d['buffers']:
 fp=OUT/b['uri'];b['uri']='data:application/octet-stream;base64,'+base64.b64encode(fp.read_bytes()).decode();fp.unlink()
p.write_text(json.dumps(d,separators=(',',':'))+'\n')
print('CARBINE_BUILD_DONE meshes=%d triangles=%d'%(meta['mesh_count'],meta['triangles']))
