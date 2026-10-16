"""CQB character V2 first production study. Authored gear / clips on CC0 MPFB anatomy.
No original game code is imported or modified. Controls stay in editable source.
"""
import bpy, math, json, pathlib, sys
from mathutils import Vector, Matrix, Quaternion
from math import sin,cos,pi
ROOT=pathlib.Path(__file__).resolve().parents[1]
# Generated output is never an animator's hand-edited source.
HOLD_FORWARD_M=.05
HOLD_TORSO_YAW_DEG=-14
READY_PITCH_DEG=12
import os
# Skeleton V3 stage 1 (plan items 1+2): forearm twist redistribution and the
# previously frozen joint channels. Off by default so the committed V2 output
# stays reproducible; CQB_V3_STAGE1=1 writes a separate *_twist_channels build.
V3_STAGE1=os.environ.get('CQB_V3_STAGE1')=='1'
TWIST_SHARES={'lowerarm01':.35,'lowerarm02':.55,'wrist':.10}
SPINE_SHARES=[('spine05',.10),('spine04',.15),('spine03',.30),('spine02',.25),('spine01',.20)]
# Lean pivots at/above spine03 (V2's single lean joint) so the chest never
# moves forward into the shouldered stock; yaw uses the full chain.
LEAN_SHARES={'spine03':.35,'spine02':.35,'spine01':.30}
NECK_SHARES=[('neck01',.25),('neck02',.25),('neck03',.15),('head',.35)]
OUT_STEM='buddy_v2_twist_channels' if V3_STAGE1 else 'buddy_v2'
bpy.ops.wm.open_mainfile(filepath=str(ROOT/'source/foundation.generated.blend'))
arm=next(o for o in bpy.data.objects if o.type=='ARMATURE'); human=next(o for o in bpy.data.objects if o.type=='MESH')
arm.name='CQB_CharacterRig'; human.name='AnatomyReference'
# Freeze macro modeling and helper removal while preserving the actual imported weights.
bpy.context.view_layer.update(); dg=bpy.context.evaluated_depsgraph_get()
evalmesh=bpy.data.meshes.new_from_object(human.evaluated_get(dg),preserve_all_data_layers=True,depsgraph=dg)
gnames=[g.name for g in human.vertex_groups]
vgdata=[[(g.group,g.weight) for g in v.groups] for v in evalmesh.vertices]
human.modifiers.clear(); human.data=evalmesh
# All source meshes / rest bones are uniformly converted to a 1.8 m anatomical height.
lo=min(v.co.z for v in evalmesh.vertices);hi=max(v.co.z for v in evalmesh.vertices); factor=1.8/(hi-lo)
for v in evalmesh.vertices:v.co=Vector((v.co.x*factor,v.co.y*factor,(v.co.z-lo)*factor))
bpy.context.view_layer.objects.active=arm; arm.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
for b in arm.data.edit_bones:
 b.head=Vector((b.head.x*factor,b.head.y*factor,(b.head.z-lo)*factor));b.tail=Vector((b.tail.x*factor,b.tail.y*factor,(b.tail.z-lo)*factor))
arm.data.edit_bones['root'].name='pelvis'
b=arm.data.edit_bones.new('root');b.head=(0,0,0);b.tail=(0,0,.2);b.use_deform=True
arm.data.edit_bones['pelvis'].parent=b
bpy.ops.object.mode_set(mode='OBJECT')
if human.vertex_groups.get('root'):human.vertex_groups['root'].name='pelvis'
gnames=['pelvis' if n=='root' else n for n in gnames]
weights=[]
for row in vgdata:
 w={gnames[i]:x for i,x in row if gnames[i] in arm.data.bones and x>1e-6}
 w=dict(sorted(w.items(),key=lambda t:-t[1])[:4]);s=sum(w.values())
 weights.append({n:x/s for n,x in w.items()} if s else {'pelvis':1.0})
for pb in arm.pose.bones:pb.rotation_mode='QUATERNION'
rest={b.name:b.matrix_local.copy() for b in arm.data.bones}
verts=[v.co.copy() for v in evalmesh.vertices];normals=[v.normal.copy() for v in evalmesh.vertices]
# Recalculate normals after the uniform transform.
evalmesh.update();normals=[v.normal.copy() for v in evalmesh.vertices]
uv=evalmesh.uv_layers.active
shader_materials={}

def mat(name,color,rough=.7,metal=0.0,texture=None):
 m=bpy.data.materials.new(name);m.diffuse_color=(*color,1);m.use_nodes=True
 p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(*color,1);p.inputs['Roughness'].default_value=rough;p.inputs['Metallic'].default_value=metal
 if texture:
  im=bpy.data.images.load(str(ROOT/'runtime/textures'/texture),check_existing=True)
  nd=m.node_tree.nodes.new('ShaderNodeTexImage');nd.image=im;m.node_tree.links.new(nd.outputs['Color'],p.inputs['Base Color'])
 shader_materials[name]=m;return m
skin=mat('Skin_PBR',(.42,.29,.22),.62,texture='skin.png')
lip=mat('Lip',(.40,.215,.175),.68)
shirtmat=mat('Uniform_Slate',(.12,.18,.18),.84,texture='uniform.png')
pantsmat=mat('Pants_Charcoal',(.12,.15,.15),.86,texture='pants.png')
nylon=mat('Carrier_Charcoal',(.065,.083,.08),.80,texture='carrier.png')
rubber=mat('Rubber',(.027,.033,.032),.88)
polymer=mat('Matte_Polymer',(.042,.053,.052),.72)
metal=mat('Dark_Metal',(.064,.071,.074),.43,.72)
thread=mat('Seam_Thread',(.20,.25,.235),.9)
patchmat=mat('Patch_Offwhite',(.75,.77,.71),.84)
eyeWhite=mat('Eye_Sclera',(.77,.72,.64),.27)
irisMat=mat('Eye_Iris',(.16,.11,.06),.35)
pupilMat=mat('Eye_Pupil',(.007,.008,.008),.21)
browMat=mat('Eyebrow',(.045,.027,.02),.82)
gear=[];export_objs=[]

def bind(obj,wmap=None,bone=None):
 obj.parent=arm;obj.matrix_parent_inverse=Matrix.Identity(4)
 if bone:
  g=obj.vertex_groups.new(name=bone);g.add(list(range(len(obj.data.vertices))),1.0,'REPLACE')
 elif wmap:
  for n in sorted(set(k for w in wmap for k in w)):obj.vertex_groups.new(name=n)
  for i,w in enumerate(wmap):
   for n,x in w.items():obj.vertex_groups[n].add([i],x,'REPLACE')
 mod=obj.modifiers.new('Skin','ARMATURE');mod.object=arm
 for p in obj.data.polygons:p.use_smooth=True
 export_objs.append(obj);return obj

def garment(name,predicate,offset,material,bulk=0):
 selected=[p for p in evalmesh.polygons if predicate(p)]
 ids=sorted(set(i for p in selected for i in p.vertices));lookup={v:i for i,v in enumerate(ids)}
 vv=[]
 for i in ids:
  v=verts[i];n=normals[i]
  wrinkle=bulk*(sin(v.z*95+v.x*31)*sin(v.y*61))
  vv.append(v+n*(offset+wrinkle))
 mesh=bpy.data.meshes.new(name);mesh.from_pydata(vv,[],[[lookup[i] for i in p.vertices] for p in selected]);mesh.update()
 obj=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(obj);mesh.materials.append(material)
 if uv:
  layer=mesh.uv_layers.new(name='UVMap')
  for dst,src in zip(mesh.polygons,selected):
   for dl,sl in zip(dst.loop_indices,src.loop_indices):layer.data[dl].uv=uv.data[sl].uv
 bind(obj,[weights[i] for i in ids]);return obj

def center(poly):return sum((verts[i] for i in poly.vertices),Vector())/len(poly.vertices)
def bone_weight(poly,prefix):
 return sum(sum(w for n,w in weights[i].items() if n.startswith(prefix)) for i in poly.vertices)/len(poly.vertices)
def is_hand(p):return bone_weight(p,('finger','metacarpal','wrist'))>.55
def is_foot(p):return center(p).z<.18 and bone_weight(p,('foot','toe','lowerleg'))>.5
def is_arm(p):return bone_weight(p,('upperarm','lowerarm'))>.25 and not is_hand(p)
def is_shirt(p):
 c=center(p)
 # Hide the anatomical face-selection edge beneath one continuous collar.
 return is_arm(p) or (1.000<c.z<1.550 and abs(c.x)<.255
                     and not (c.z>1.510 and abs(c.x)<.125))
def is_pants(p):
 c=center(p);return .17<c.z<1.065 and not is_hand(p) and not is_arm(p)
def is_skin(p):return center(p).z>=1.518 and not is_arm(p) and not is_hand(p)
body=garment('Skin_HeadNeck',is_skin,0,skin)
shirt=garment('Combat_Shirt',is_shirt,.011,shirtmat,.0014)
# The lower shirt is tucked inside the trousers rather than intersecting the
# smoothed waistband. Fade the inset above the belt; keep chest silhouette.
for v in shirt.data.vertices:
 if v.co.z<1.115:
  inset=.13*max(0,min(1,(1.115-v.co.z)/.07))
  v.co.x*=1-inset;v.co.y*=1-inset
shirt.data.update()
pants=garment('Combat_Trousers',is_pants,.015,pantsmat,.0018)
# Cloth is not a painted naked-body proxy. Smooth the fitted pelvic panel
# locally, without changing the topology, source weights or leg landmarks.
adj={i:set() for i in range(len(pants.data.vertices))}
for p in pants.data.polygons:
 for j,i in enumerate(p.vertices):
  adj[i].update([p.vertices[(j-1)%len(p.vertices)],p.vertices[(j+1)%len(p.vertices)]])
for iteration in range(8):
 previous=[v.co.copy() for v in pants.data.vertices]
 for v in pants.data.vertices:
  if .87<v.co.z<1.058 and abs(v.co.x)<.115 and v.co.y<-.025 and adj[v.index]:
   mean=sum((previous[i] for i in adj[v.index]),Vector())/len(adj[v.index])
   v.co=previous[v.index].lerp(mean,.45)
pants.data.update()
gloves=garment('Articulated_Gloves',is_hand,.0025,rubber)
# Close the exact shared sleeve/glove boundary with a deforming fabric hem.
# A cuff is not a rigid wrist cube: the two source edge rings share the same
# anatomical weights, so it stays closed through wrist bending and IK.
shirt_faces=[p for p in evalmesh.polygons if is_shirt(p)]
glove_faces=[p for p in evalmesh.polygons if is_hand(p)]
def boundary_edges(faces):
 counts={}
 for p in faces:
  for j,i in enumerate(p.vertices):
   e=tuple(sorted((i,p.vertices[(j+1)%len(p.vertices)])))
   counts[e]=counts.get(e,0)+1
 return {e for e,n in counts.items() if n==1}
shared=boundary_edges(shirt_faces)&boundary_edges(glove_faces)
if not shared:raise RuntimeError('Sleeve/glove boundary is disconnected')
shirt_ids=sorted({i for p in shirt_faces for i in p.vertices})
glove_ids=sorted({i for p in glove_faces for i in p.vertices})
shirt_lookup={i:j for j,i in enumerate(shirt_ids)}
glove_lookup={i:j for j,i in enumerate(glove_ids)}
cv=[];cf=[];cw=[]
for a,b in sorted(shared):
 start=len(cv)
 for obj,lookup,i in [(shirt,shirt_lookup,a),(shirt,shirt_lookup,b),(gloves,glove_lookup,b),(gloves,glove_lookup,a)]:
  cv.append(obj.data.vertices[lookup[i]].co.copy());cw.append(weights[i])
 cf.append(tuple(range(start,start+4)))
cm=bpy.data.meshes.new('ClosedSleeveHems');cm.from_pydata(cv,[],cf);cm.update()
cuffs=bpy.data.objects.new('Closed_Sleeve_Hems',cm);bpy.context.collection.objects.link(cuffs);cm.materials.append(nylon)
bind(cuffs,cw);gear.append(cuffs)
boots=garment('Anatomy_FootReference',is_foot,.011,polymer)
boots.hide_render=True;boots.hide_viewport=True;boots.hide_set(True)
export_objs.remove(boots)
# Accurate lip faces are a distinct material, not a painted mouth sticker.
body.data.materials.append(lip)
lipg=human.vertex_groups.get('lips')
if lipg:
    lipidx=gnames.index('lips')
    sourcefaces=[p for p in evalmesh.polygons if is_skin(p)]
    for dst,src in zip(body.data.polygons,sourcefaces):
        amount=sum(sum(w for gi,w in vgdata[i] if gi==lipidx) for i in src.vertices)/len(src.vertices)
        if amount>.35:dst.material_index=1
human.hide_render=True;human.hide_viewport=True;human.hide_set(True)

# Reusable hard-surface mesh tools. These create editable geometry with real bevels.
def applymods(obj):
 bpy.context.view_layer.objects.active=obj
 bpy.ops.object.select_all(action='DESELECT');obj.select_set(True)
 for mod in list(obj.modifiers):bpy.ops.object.modifier_apply(modifier=mod.name)

def cube(name,loc,size,material,bone,bevel=.006):
 bpy.ops.mesh.primitive_cube_add(size=1,location=loc);o=bpy.context.object;o.name=name;o.dimensions=size
 bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
 if bevel:
  b=o.modifiers.new('Rounded edges','BEVEL');b.width=bevel;b.segments=3
  applymods(o)
 o.data.materials.append(material);bind(o,bone=bone);gear.append(o);return o

def sphere(name,loc,scale,material,bone,segments=24,rings=16):
 bpy.ops.mesh.primitive_uv_sphere_add(segments=segments,ring_count=rings,location=loc)
 o=bpy.context.object;o.name=name;o.scale=scale;bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
 o.data.materials.append(material);bind(o,bone=bone);gear.append(o);return o

def tube(name,points,radius,material,bone,sides=8,flat=1.0):
 vv=[];ff=[]
 for i,p in enumerate(points):
  p=Vector(p);d=Vector(points[min(i+1,len(points)-1)])-Vector(points[max(0,i-1)])
  if d.length<1e-5:d=Vector((0,0,1))
  d.normalize();u=d.cross(Vector((0,0,1)))
  if u.length<.01:u=d.cross(Vector((1,0,0)))
  u.normalize();v=d.cross(u).normalized()
  for j in range(sides):vv.append(p+radius*(u*cos(2*pi*j/sides)+v*sin(2*pi*j/sides)*flat))
 for i in range(len(points)-1):
  for j in range(sides):ff.append((i*sides+j,i*sides+(j+1)%sides,(i+1)*sides+(j+1)%sides,(i+1)*sides+j))
 ff.extend([tuple(range(sides-1,-1,-1)),tuple((len(points)-1)*sides+j for j in range(sides))])
 m=bpy.data.meshes.new(name);m.from_pydata(vv,[],ff);m.update();o=bpy.data.objects.new(name,m);bpy.context.collection.objects.link(o);m.materials.append(material)
 bind(o,bone=bone);gear.append(o);return o

def ankle_weights(obj,side):
 # The high boot shaft follows the shin; the toe/sole follows the foot.
 # A rigid shaft attached entirely to a 180-degree foot flips away from pants.
 obj.vertex_groups.clear()
 fg=obj.vertex_groups.new(name='foot.'+side);sg=obj.vertex_groups.new(name='lowerleg02.'+side)
 for v in obj.data.vertices:
  alpha=max(0,min(1,(v.co.z-.105)/.095))
  if alpha<1:fg.add([v.index],1-alpha,'REPLACE')
  if alpha>0:sg.add([v.index],alpha,'REPLACE')

# Continuous fabric collar, not a jagged face-selection boundary.
cv=[];cf=[]
for z,rx,ry in [(1.500,.132,.102),(1.556,.080,.065)]:
 for j in range(48):
  a=2*pi*j/48;cv.append((rx*cos(a),-.013+ry*sin(a),z))
for j in range(48):cf.append((j,(j+1)%48,48+(j+1)%48,48+j))
cm=bpy.data.meshes.new('Collar');cm.from_pydata(cv,[],cf);cm.update()
co=bpy.data.objects.new('Uniform_Collar',cm);bpy.context.collection.objects.link(co);cm.materials.append(shirtmat)
so=co.modifiers.new('Fabric edge','SOLIDIFY');so.thickness=.0025;applymods(co)
# Transfer nearby neck/chest weights so the collar follows head counter-yaw
# instead of opening a rigid chest-bound seam.
from mathutils.kdtree import KDTree
tree=KDTree(len(verts))
for i,v in enumerate(verts):tree.insert(v,i)
tree.balance()
collar_weights=[]
for v in co.data.vertices:
 merged={}
 for point,index,distance in tree.find_n(v.co,4):
  scale=1/max(.002,distance)**2
  for name,weight in weights[index].items():merged[name]=merged.get(name,0)+weight*scale
 merged=dict(sorted(merged.items(),key=lambda x:-x[1])[:4]);total=sum(merged.values())
 collar_weights.append({name:weight/total for name,weight in merged.items()})
bind(co,collar_weights);gear.append(co)
# Torso gear is bone bound, not parenting visual children to the actor's origin.
chest='spine01';waist='spine05'
cube('Front_Plate',(0,-.151,1.316),(.32,.072,.33),nylon,chest,.024)
cube('Rear_Plate',(0,.122,1.324),(.30,.072,.34),nylon,chest,.024)
# Shoulder bridges follow the actual upper-torso surface.
for side in [-1,1]:
 tube('Shoulder_Straps',[(side*.126,-.147,1.43),(side*.135,-.087,1.499),(side*.128,.031,1.487),(side*.113,.135,1.425)],.025,nylon,chest,10,flat=.13)
 cube('Side_Cummerbund',(side*.163,.012,1.221),(.046,.26,.085),nylon,'spine02',.009)
for row in range(4):
 z=1.227+row*.043
 for front in [-1,1]:
  y=-.193 if front<0 else .163
  for col in range(5):cube('MOLLE_Webbing',( (col-2)*.054,y,z),(.045,.006,.013),polymer,chest,.002)
for x in [-.096,0,.096]:
 cube('Magazine_Pouch',(x,-.228,1.169),(.078,.085,.145),nylon,'spine02',.010)
 cube('Pouch_Lid',(x,-.239,1.244),(.081,.088,.025),nylon,'spine02',.005)
 tube('Pouch_PullTab',[(x,-.283,1.253),(x,-.291,1.227),(x,-.284,1.209)],.004,thread,'spine02',6)
# Belt and small utility equipment.
for side in [-1,1]:
 cube('Belt_Side',(side*.172,.015,1.026),(.038,.24,.045),rubber,waist,.007)
cube('Belt_Front',(0,-.121,1.026),(.32,.040,.046),rubber,waist,.007)
cube('Buckle',(0,-.146,1.026),(.054,.017,.035),metal,waist,.004)
cube('Radio',(-.147,-.194,1.366),(.048,.042,.105),polymer,chest,.006)
tube('Radio_Antenna',[(-.159,-.192,1.415),(-.159,-.192,1.524)],.003,polymer,chest)
tube('Radio_Cable',[(-.135,-.204,1.39),(-.162,-.168,1.444),(-.173,-.079,1.469),(-.143,-.014,1.499)],.003,polymer,chest)
cube('Medical_Pouch',(.194,.050,1.000),(.060,.104,.114),nylon,waist,.012)
# A coherent boot forefoot bend follows the middle proximal toe, not five
# separate toe wiggles. The ankle cuff retains its original shin/foot blend.
def boot_forefoot_weights(obj,side):
 ankle=arm.data.bones['foot.'+side].head_local
 foot=obj.vertex_groups['foot.'+side]
 toe=obj.vertex_groups.new(name='toe3-1.'+side)
 for vertex in obj.data.vertices:
  t=max(0,min(1,(ankle.y-.09-vertex.co.y)/.11));weight=.85*t*t*(3-2*t)
  foot.add([vertex.index],1-weight,'REPLACE')
  if weight>0:toe.add([vertex.index],weight,'REPLACE')

# Real leg pads / cargo pockets with source skeletal sides.
for side in ['L','R']:
 sign=1 if side=='L' else -1
 knee=arm.data.bones['lowerleg01.'+side].head_local
 thigh=arm.data.bones['upperleg02.'+side].head_local
 cube('Knee_Backpad_'+side,(knee.x,knee.y-.047,knee.z+.012),(.125,.045,.14),nylon,'lowerleg01.'+side,.022)
 cube('Knee_Shell_'+side,(knee.x,knee.y-.074,knee.z+.016),(.108,.026,.117),polymer,'lowerleg01.'+side,.019)
 for zoff in [-.032,.031]:cube('Knee_Ribs_'+side,(knee.x,knee.y-.090,knee.z+zoff),(.079,.008,.009),rubber,'lowerleg01.'+side,.004)
 cube('Cargo_Pocket_'+side,(sign*.186,.009,.783),(.07,.115,.16),pantsmat,'upperleg02.'+side,.015)
 cube('Cargo_Flap_'+side,(sign*.189,.009,.864),(.079,.12,.027),pantsmat,'upperleg02.'+side,.006)
 # A rigid foot last and a separately lofted, flexible ankle cuff. The old
 # one-polygon sloping top folded into an open-looking loop when kneeling.
 ankle=arm.data.bones['foot.'+side].head_local
 outline=[(-.048,.065),(.048,.065),(.057,.018),(.063,-.075),(.062,-.170),(.042,-.215),(-.042,-.215),(-.062,-.170),(-.063,-.075),(-.057,.018)]
 bv=[];bf=[]
 for level in [0,1]:
  for x,y in outline:
   z=.030 if level==0 else (.127 if y>=-.025 else .135 if y>=-.10 else .100)
   bv.append((ankle.x+x,ankle.y+y,z))
 for j in range(10):bf.append((j,(j+1)%10,10+(j+1)%10,10+j))
 bf.extend([tuple(range(9,-1,-1)),tuple(range(10,20))])
 bm=bpy.data.meshes.new('BootLast_'+side);bm.from_pydata(bv,[],bf);bm.update()
 bo=bpy.data.objects.new('Boot_Leather_'+side,bm);bpy.context.collection.objects.link(bo);bm.materials.append(polymer)
 be=bo.modifiers.new('Leather rounding','BEVEL');be.width=.009;be.segments=3;applymods(bo);bind(bo,bone='foot.'+side);boot_forefoot_weights(bo,side);gear.append(bo)
 av=[];af=[];rings=7;sides=24
 for level in range(rings):
  z=.105+level*.098/(rings-1);alpha=level/(rings-1)
  rx=.048+.010*alpha;ry=.043+.009*alpha
  for j in range(sides):
   angle=j*2*pi/sides;av.append((ankle.x+rx*cos(angle),ankle.y+.013+ry*sin(angle),z))
 for level in range(rings-1):
  for j in range(sides):af.append((level*sides+j,level*sides+(j+1)%sides,
                                   (level+1)*sides+(j+1)%sides,(level+1)*sides+j))
 af.append(tuple(range(sides-1,-1,-1)))
 am=bpy.data.meshes.new('FlexibleBootCuff_'+side);am.from_pydata(av,[],af);am.update()
 ao=bpy.data.objects.new('Boot_AnkleCuff_'+side,am);bpy.context.collection.objects.link(ao)
 am.materials.append(polymer);bind(ao,bone='foot.'+side);ankle_weights(ao,side);gear.append(ao)
 sv=[];sf=[]
 for z in [.002,.036]:
  for x,y in outline:sv.append((ankle.x+x*1.035,ankle.y+y,z))
 for j in range(10):sf.append((j,(j+1)%10,10+(j+1)%10,10+j))
 sf.extend([tuple(range(9,-1,-1)),tuple(range(10,20))])
 sm=bpy.data.meshes.new('BootSole_'+side);sm.from_pydata(sv,[],sf);sm.update()
 so=bpy.data.objects.new('Boot_Sole_'+side,sm);bpy.context.collection.objects.link(so);sm.materials.append(rubber)
 be=so.modifiers.new('Sole rounding','BEVEL');be.width=.008;be.segments=3;applymods(so);bind(so,bone='foot.'+side);boot_forefoot_weights(so,side);gear.append(so)
 for j in range(4):
  y=ankle.y-.070-j*.027;z=.140-j*.010
  lace=tube('Boot_Laces_'+side,[(ankle.x-.032,y,z),(ankle.x+.032,y-.012,z)],.0017,thread,'foot.'+side,6)
  boot_forefoot_weights(lace,side)
 # Small non-rigid-looking knuckle pads follow each proximal finger rather than a single mitten.
 for digit in [2,3,4,5]:
  b=arm.data.bones[f'finger{digit}-1.{side}'];pt=b.head_local
  sphere('Glove_Knuckle_'+side,pt+Vector((0,.004,.005)),(.011,.012,.006),polymer,b.name,12,8)

# Protective helmet: editable continuous dome, edge lip, side rails and fastening.
hd=arm.data.bones['head'].head_local;hc=Vector((0,-.032,1.704))
vv=[];ff=[];nlat=16;nlon=48
for i in range(nlat+1):
 t=(i/nlat)*1.40
 for j in range(nlon):
  a=2*pi*j/nlon;vv.append(hc+Vector((.115*sin(t)*cos(a),.141*sin(t)*sin(a),.122*cos(t))))
for i in range(nlat):
 for j in range(nlon):ff.append((i*nlon+j,i*nlon+(j+1)%nlon,(i+1)*nlon+(j+1)%nlon,(i+1)*nlon+j))
m=bpy.data.meshes.new('HelmetShell');m.from_pydata(vv,[],ff);m.update();o=bpy.data.objects.new('Ballistic_Helmet',m);bpy.context.collection.objects.link(o);m.materials.append(polymer)
# Real inner thickness; modifiers are applied before skin binding.
s=o.modifiers.new('Shell thickness','SOLIDIFY');s.thickness=.006;applymods(o);bind(o,bone='head');gear.append(o)
rim=[hc+Vector((.116*sin(1.40)*cos(2*pi*j/48),.142*sin(1.40)*sin(2*pi*j/48),.122*cos(1.40))) for j in range(49)]
tube('Helmet_Rim',rim,.003,rubber,'head')
for sign in [-1,1]:
 cube('Helmet_Rail',(sign*.112,-.014,1.753),(.018,.115,.026),polymer,'head',.007)
 for j in range(3):cube('Rail_Detail',(sign*.123,-.045+j*.031,1.753),(.009,.014,.025),metal,'head',.003)
 tube('Chin_Strap',[(sign*.10,-.02,1.745),(sign*.089,-.053,1.619),(sign*.057,-.074,1.553),(sign*.022,-.091,1.546)],.005,nylon,'head',8)
cube('Helmet_Mount',(0,-.169,1.744),(.047,.018,.049),metal,'head',.008)
# Ocular detail is driven by eye bones. No glowing faction markers.
for side in ['L','R']:
 e=arm.data.bones['eye.'+side].head_local
 sphere('Eye_'+side,e,(.0125,.0125,.0125),eyeWhite,'eye.'+side,24,16)
 sphere('Iris_'+side,e+Vector((0,-.0115,-.0002)),(.0065,.0019,.0065),irisMat,'eye.'+side,24,12)
 sphere('Pupil_'+side,e+Vector((0,-.013,-.0002)),(.0028,.0008,.0028),pupilMat,'eye.'+side,16,8)
 sign=1 if side=='L' else -1
 brow=[Vector((e.x+sign*(j-2)*.006,e.y-.011+.003*abs(j-2),e.z+.020+.003*(2-abs(j-2)))) for j in range(5)]
 tube('Brow_'+side,brow,.0017,browMat,'head',6)
# A clear, authored label rather than an invented or generated logo.
bpy.ops.object.text_add(location=(-.071,-.199,1.395),rotation=(pi/2,0,0))
o=bpy.context.object;o.name='Police_Patch';o.data.body='POLICE';o.data.size=.031;o.data.extrude=.00035;o.data.materials.append(patchmat)
bpy.ops.object.convert(target='MESH');o=bpy.context.object;bpy.ops.object.transform_apply(location=True,rotation=True,scale=True);bind(o,bone=chest);gear.append(o)

# Source authoring controls exist separately from the exported deformation skeleton.
bpy.context.view_layer.objects.active=arm;bpy.ops.object.mode_set(mode='EDIT')
for side in ['L','R']:
 for label,ref,off in [('hand_ik','wrist',(0,0,0)),('elbow_pole','lowerarm01',(.15 if side=='L' else -.15,.10,-.05)),('foot_ik','foot',(0,0,0)),('knee_pole','lowerleg01',(0,-.35,0))]:
  src=arm.data.edit_bones[ref+'.'+side];b=arm.data.edit_bones.new('CTRL_'+label+'.'+side);b.head=src.head+Vector(off);b.tail=b.head+Vector((0,0,.06));b.use_deform=False
bpy.ops.object.mode_set(mode='OBJECT')
# The controllers are future authoring handles; clips below are explicitly baked analytical IK.
# They are NOT claimed to be a finished animator-friendly constraint rig.
for b in arm.data.bones:
 if b.name.startswith('CTRL_'):b.hide=True
arm.show_in_front=True

# Anatomical limb IK: one elbow/knee, split twist segments follow that single hinge.
def bonepose(name,head,tail):
 b=arm.data.bones[name];q=(b.tail_local-b.head_local).normalized().rotation_difference((tail-head).normalized())
 arm.pose.bones[name].matrix=Matrix.Translation(head) @ q.to_matrix().to_4x4() @ b.matrix_local.to_3x3().to_4x4()
 bpy.context.view_layer.update()
 err=(arm.pose.bones[name].tail-tail).length
 if err>.006:raise RuntimeError(f'Anatomical bone length / target violation {name}: {err:.5f} m')

def twojoint(a,target,l1,l2,pole):
 dvec=target-a;d=dvec.length;dn=dvec.normalized();d=max(abs(l1-l2)+.002,min(d,l1+l2-.002))
 x=(l1*l1-l2*l2+d*d)/(2*d);h=math.sqrt(max(0,l1*l1-x*x));p=pole-dn*pole.dot(dn)
 if p.length<.001:p=Vector((1,0,0))
 return a+dn*x+p.normalized()*h

def limb(side,which,target,pole):
 upper='upperarm' if which=='arm' else 'upperleg';lower='lowerarm' if which=='arm' else 'lowerleg';end='wrist' if which=='arm' else 'foot'
 a=arm.pose.bones[upper+'01.'+side].head.copy()
 u1=arm.data.bones[upper+'01.'+side];u2=arm.data.bones[upper+'02.'+side];l1b=arm.data.bones[lower+'01.'+side];l2b=arm.data.bones[lower+'02.'+side]
 elbow0=l1b.head_local;end0=arm.data.bones[end+'.'+side].head_local
 lu=(elbow0-u1.head_local).length;ll=(end0-elbow0).length
 elbow=twojoint(a,Vector(target),lu,ll,Vector(pole))
 uf=u1.length/lu;lf=l1b.length/ll
 midu=a+(elbow-a)*uf;midl=elbow+(Vector(target)-elbow)*lf
 bonepose(u1.name,a,midu);bonepose(u2.name,midu,elbow);bonepose(l1b.name,elbow,midl);bonepose(l2b.name,midl,Vector(target))
 bpy.context.view_layer.update();return elbow

def pose_bone_orientation(name,head,q=None):
 m=arm.data.bones[name].matrix_local.to_3x3().to_4x4()
 if q:m=q.to_matrix().to_4x4()@m
 arm.pose.bones[name].matrix=Matrix.Translation(Vector(head))@m
 bpy.context.view_layer.update()

def reset():
 for pb in arm.pose.bones:pb.matrix_basis=Matrix.Identity(4)
 bpy.context.view_layer.update()

# Hand frames come from actual anatomy / fingernail normals, not a fixed Euler guess.
nailidx=gnames.index('fingernails')
handframes={}
for side in ['L','R']:
 sign=1 if side=='L' else -1
 f=(arm.data.bones['finger3-1.'+side].head_local-arm.data.bones['wrist.'+side].head_local).normalized()
 normal=Vector()
 for i,v in enumerate(verts):
  if v.x*sign<0:continue
  for gi,w in vgdata[i]:
   if gi==nailidx:normal+=normals[i]*w
 normal=(normal-f*normal.dot(f)).normalized()
 if normal.length<.5:raise RuntimeError('Missing anatomical hand normal '+side)
 sideaxis=f.cross(normal).normalized();handframes[side]=(f,normal,Matrix((sideaxis,f,normal)).transposed())

def hand_orientation(side,kind='aim'):
 # Left support fingers cross the fore-end, not point along the barrel.
 targetf=Vector((0,0,1) if kind=='kneel' else (0,0,-1) if kind=='cuffed' else (0,-1,0) if kind=='finger' else (0,-.96,-.28) if side=='R' else (-1,-.025,.02)).normalized()
 dorsal=Vector((0,1,0) if kind in ['kneel','cuffed'] else (0,0,1) if kind=='finger' else (-1,0,0) if side=='R' else (0,0,-1))
 dorsal=(dorsal-targetf*dorsal.dot(targetf)).normalized()
 targetside=targetf.cross(dorsal).normalized()
 want=Matrix((targetside,targetf,dorsal)).transposed()
 return (want@handframes[side][2].inverted()).to_quaternion()

def fingers(side,amount,trigger_mode=True):
 dorsal=handframes[side][1]
 for d in range(1,6):
  for seg in range(1,4):
   n=f'finger{d}-{seg}.{side}';pb=arm.pose.bones.get(n)
   if not pb:continue
   forward=(pb.bone.tail_local-pb.bone.head_local).normalized()
   axis=forward.cross(-dorsal)
   if axis.length<.01:continue
   localaxis=pb.bone.matrix_local.to_3x3().inverted()@axis.normalized()
   ang=amount*(.40 if seg==1 else .90 if seg==2 else .70)
   if d==1:ang*=.65
   if d==2 and side=='R' and trigger_mode:ang*=.65
   pb.rotation_quaternion=Quaternion(localaxis,ang)

basefeet={s:arm.data.bones['foot.'+s].head_local.copy() for s in ['L','R']}
# Preserve the actual middle-finger knuckle's contact at the pistol grip, not
# the old wrist position. The palm can incline forward without losing contact.
right_mcp=Vector((-.194,-.3423-HOLD_FORWARD_M,1.4734))
right_hand_delta=(arm.data.bones['finger3-1.R'].head_local-arm.data.bones['wrist.R'].head_local)
grips={'R':right_mcp-hand_orientation('R')@right_hand_delta,
       'L':Vector((-.041,-.486-HOLD_FORWARD_M,1.486))}

def support_fingers(q_hand,weapon_q):
 # Rest fingers are already slightly curled. An extra uniform curl makes
 # fingertips tunnel into the receiver. Align each phalanx deliberately:
 # cross UNDER the fore-end first; bend only after passing its far face.
 for digit in range(1,6):
  for segment in range(1,4):
   name=f'finger{digit}-{segment}.L';pb=arm.pose.bones[name];bone=pb.bone
   head=pb.head.copy()
   if digit==1:
    # Opposed thumb follows the near side of the fore-end instead of
    # standing vertically in front of the sight.
    wanted=Vector([(-.70,-.45,.55),(-.15,-.98,.10),(-.06,-.99,.02)][segment-1]).normalized()
   else:
    angle=0 if segment==1 or head.x>-.185 else .68 if segment==2 else 1.55
    wanted=Vector((-cos(angle),0,sin(angle)))
   current=q_hand@(bone.tail_local-bone.head_local).normalized()
   corrected=current.rotation_difference(weapon_q@wanted)@q_hand
   pose_bone_orientation(name,head,corrected)

def held_thumb(q_hand,weapon_q):
 # Right thumb rests along the OUTER receiver face. Curling it across the
 # receiver produces a disconnected fingertip on the opposite side.
 directions=[(.12,-.98,-.15),(.05,-.99,-.12),(-.08,-.995,-.05)]
 for segment in range(1,4):
  name=f'finger1-{segment}.R';pb=arm.pose.bones[name];bone=pb.bone
  current=q_hand@(bone.tail_local-bone.head_local).normalized()
  corrected=current.rotation_difference(weapon_q@Vector(directions[segment-1]).normalized())@q_hand
  pose_bone_orientation(name,pb.head.copy(),corrected)

def safe_index(q_hand,weapon_q):
 # Training study is not firing: keep the index alongside the receiver,
 # separately articulated, instead of curling it through a solid trigger.
 for segment in range(1,4):
  name=f'finger2-{segment}.R';pb=arm.pose.bones[name];bone=pb.bone
  current=q_hand@(bone.tail_local-bone.head_local).normalized()
  wanted=weapon_q@Vector((-.015,-1,.035 if segment==1 else .005)).normalized()
  pose_bone_orientation(name,pb.head.copy(),current.rotation_difference(wanted)@q_hand)

# ---- Skeleton V3 stage 1 helpers -------------------------------------------
def world_rotate(name,axis,angle):
 # Rotate a pose bone about a world (armature-space) axis through its own head.
 if abs(angle)<1e-9:return
 p=arm.pose.bones[name];m=p.matrix.copy()
 p.matrix=Matrix.Translation(m.translation)@Quaternion(Vector(axis).normalized(),angle).to_matrix().to_4x4()@m.to_3x3().to_4x4()
 bpy.context.view_layer.update()

def axial_twist(name):
 q=arm.pose.bones[name].matrix_basis.to_quaternion()
 a=2*math.atan2(q.y,q.w)
 return (a+pi)%(2*pi)-pi

WRIST_TWIST_CLEARANCE_LIMIT=math.radians(22)
def distribute_forearm_twist(side,target,q,clearance_limited=False):
 # The analytical IK uses minimal-rotation bones, so most pronation /
 # supination lands on wrist.* (up to ~174 deg). Take the signed forearm
 # total T = twist(lowerarm01)+twist(lowerarm02)+twist(wrist) and re-split it
 # 35/55/10 by rotating both forearm segments about the forearm line (their
 # heads stay on it), then re-impose the identical wrist world frame: the hand
 # does not move; only the roll is spread along the forearm.
 w='wrist.'+side;l1='lowerarm01.'+side;l2='lowerarm02.'+side
 t1,t2,tw=axial_twist(l1),axial_twist(l2),axial_twist(w);T=t1+t2+tw
 d1=TWIST_SHARES['lowerarm01']*T-t1;d2=TWIST_SHARES['lowerarm02']*T-t2;want_w=TWIST_SHARES['wrist']*T
 if clearance_limited:
  # Right (trigger) forearm sits millimetres under the shouldered stock: a full
  # 35/55/10 re-split rolls the sleeve/cuff into it (clearance run 2/3). Move
  # only the excess above the wrist limit, into lowerarm02 alone.
  d1=0;want_w=max(-WRIST_TWIST_CLEARANCE_LIMIT,min(WRIST_TWIST_CLEARANCE_LIMIT,tw));d2=tw-want_w
 if abs(d1)+abs(d2)<1e-5:return
 axis=(arm.pose.bones[l2].tail-arm.pose.bones[l1].head).normalized()
 saved={n:arm.pose.bones[n].matrix.copy() for n in (l1,l2)}
 def apply(sign):
  for n,m in saved.items():arm.pose.bones[n].matrix=m
  bpy.context.view_layer.update()
  world_rotate(l1,axis,sign*d1)
  arm.pose.bones[l2].matrix=Matrix.Translation(saved[l2].translation)@Quaternion(axis,sign*(d1+d2)).to_matrix().to_4x4()@saved[l2].to_3x3().to_4x4()
  bpy.context.view_layer.update()
  pose_bone_orientation(w,target,q)
  return abs(axial_twist(w)-want_w)
 if apply(1)>apply(-1):pass
 else:apply(1)

FORWARD=Vector((0,-1,0));UP=Vector((0,0,1))
def girdle(side,elevate_deg,protract_deg):
 # Absolute per-frame LOCAL targets (reset() zeroes every bone first): no
 # drift, and identical values across clips share one glTF accessor.
 for name,share in (('clavicle.'+side,1.0),('shoulder01.'+side,.35)):
  bone=arm.data.bones[name];d=(bone.tail_local-bone.head_local).normalized();inv=bone.matrix_local.to_3x3().inverted()
  q=Quaternion()
  ax=d.cross(UP)
  if ax.length>.05:q=Quaternion(inv@ax.normalized(),math.radians(elevate_deg*share))@q
  ax=d.cross(FORWARD)
  if ax.length>.05:q=Quaternion(inv@ax.normalized(),math.radians(protract_deg*share))@q
  arm.pose.bones[name].rotation_quaternion=q
 bpy.context.view_layer.update()

def metacarpal_arch(side,degs):
 # Palm cupping: ring/little metacarpals fold toward the palm more than the
 # index; applied before the phalanges so finger contact solvers see it.
 dorsal=handframes[side][1]
 for i,deg in enumerate(degs,1):
  pb=arm.pose.bones['metacarpal%d.%s'%(i,side)]
  fwd=(pb.bone.tail_local-pb.bone.head_local).normalized();ax=fwd.cross(-dorsal)
  if ax.length<.01:continue
  pb.rotation_quaternion=Quaternion(pb.bone.matrix_local.to_3x3().inverted()@ax.normalized(),math.radians(deg))
 bpy.context.view_layer.update()

def pose(kind,t=0):
 reset();phase=t*2*pi
 drop=.025 if kind=='walk' else 0;back=0
 if kind in ['crouch','crouch_walk']:drop=.31;back=.16
 if kind in ['kneel','cuffed']:drop=.52;back=.10
 bob=.010*abs(sin(phase)) if kind in ['walk','crouch_walk'] else .0025*sin(phase)
 m=Matrix.Translation(Vector((0,back,-drop+bob)))@rest['pelvis']
 arm.pose.bones['pelvis'].matrix=m
 lean=10 if drop>.1 else 3
 if kind in ['kneel','cuffed']:lean=0
 if V3_STAGE1:
  breath=0  # static: keeps the animation module under the 880 KB delivery cap
  if kind=='kneel':lean=3  # same as finger_articulation: shared static tracks
  if kind=='cuffed':lean=5
  for n,_ in SPINE_SHARES:arm.pose.bones[n].rotation_quaternion=Quaternion((1,0,0),math.radians((lean+breath)*LEAN_SHARES.get(n,0)))
 else:arm.pose.bones['spine03'].rotation_quaternion=Quaternion((1,0,0),math.radians(lean))
 bpy.context.view_layer.update()
 armed=kind not in ['kneel','cuffed','finger']
 body_yaw=math.radians(HOLD_TORSO_YAW_DEG) if armed else 0
 # World-up yaw, around the upper spine's own pivot; never translate the
 # complete mesh to fake a shoulder pocket. Counter-yaw the head separately.
 scan=.18*sin(phase) if kind=='look' else 0
 if V3_STAGE1:
  # Yaw and head counter-yaw spread root->tip; each share is incremental in
  # world space, so the chain total equals the original single-joint value.
  for n,share in SPINE_SHARES:world_rotate(n,(0,0,1),body_yaw*share)
  nod=-math.radians(.55*lean)
  for n,share in NECK_SHARES:
   # Local (rest-axis) yaw/nod so static shares stay static; the animated
   # scan stays on neck02 only, as in V2 (keeps the module under 880 KB).
   inv=arm.data.bones[n].matrix_local.to_3x3().inverted()
   arm.pose.bones[n].rotation_quaternion=Quaternion(inv@Vector((0,0,1)),-body_yaw*share+(scan if n=='neck02' else 0))@Quaternion(inv@Vector((1,0,0)),nod*share)
  bpy.context.view_layer.update()
  for s_ in ['L','R']:
   el,pr={'kneel':(16,4),'cuffed':(-5,-9),'finger':(4,2)}.get(kind,((3,9) if s_=='L' else (2,-2)) if armed else (1,1))  # R: slight retraction keeps the stock pocket clear
   girdle(s_,el,pr)
 else:
  p=arm.pose.bones['spine03'];m=p.matrix.copy()
  p.matrix=Matrix.Translation(m.translation)@Quaternion((0,0,1),body_yaw).to_matrix().to_4x4()@m.to_3x3().to_4x4()
  bpy.context.view_layer.update()
  p=arm.pose.bones['neck02'];m=p.matrix.copy()
  p.matrix=Matrix.Translation(m.translation)@Quaternion((0,0,1),-body_yaw+scan).to_matrix().to_4x4()@m.to_3x3().to_4x4()
  bpy.context.view_layer.update()
 pitch=READY_PITCH_DEG if kind in ['ready','look','walk'] else 7 if kind in ['crouch','crouch_walk'] else 0
 weapon_q=Quaternion((1,0,0),math.radians(pitch))
 # Keep low-ready away from the carrier/radio rather than translating back
 # through the shoulder straps.
 low=Vector((0,-.015,-.085)) if kind in ['ready','look','walk'] else Vector()
 hold=Matrix.Translation(grips['R']+Vector((0,back,-drop+bob))+low)@weapon_q.to_matrix().to_4x4()@Matrix.Translation(-grips['R'])
 for s in ['L','R']:
  sign=1 if s=='L' else -1;foot=basefeet[s].copy();footq=None
  if kind in ['walk','crouch_walk']:
   p=phase+(pi if s=='R' else 0);foot.y+=-.14*sin(p);foot.z+=.07*max(0,sin(p))
   footq=Quaternion((1,0,0),.10*sin(p))
  if kind in ['kneel','cuffed']:
   foot.y+=.34;foot.z=.18;footq=Quaternion((1,0,0),2.4)
  limb(s,'leg',foot,(sign*.12,-1,0));pose_bone_orientation('foot.'+s,foot,footq)
 bpy.context.view_layer.update()
 for s in ['L','R']:
  sign=1 if s=='L' else -1
  if kind=='kneel':
   target=Vector((sign*.31,-.11,1.29));pole=(sign*.5,-.1,-.3)
  elif kind=='cuffed':
   target=Vector((sign*.062,.32,.62));pole=(sign*.7,.4,-.1)
  elif kind=='finger':
   target=Vector((sign*.37,-.28,1.28));pole=(sign*.6,.15,-.3)
  else:
   target=hold@grips[s]
   pole=(sign*.45,.80,-.22) if s=='R' else (sign*.5,.25,-.7)
  limb(s,'arm',target,pole)
  # Hand orientation is part of the pose, not a fixed Euclidean attach offset.
  q=hand_orientation(s,kind)
  if armed:q=weapon_q@q
  pose_bone_orientation('wrist.'+s,target,q)
  if V3_STAGE1:
   # aim/crouch right forearm: ANY roll of lowerarm02 puts the cuff into the
   # stock (clearance run 4, 17 deg already fails), so it keeps V2's wrist
   # twist (38-39 deg) and is reported as an open gate failure, not hidden.
   if not (s=='R' and kind in ['aim','crouch','crouch_walk']):
    distribute_forearm_twist(s,target,q,clearance_limited=(s=='R' and armed))
   arch={'kneel':(2,3,5,7),'cuffed':(2,3,5,7),'finger':(2,3,5,7)}.get(kind,((2,3,6,9) if s=='R' else (2,3,5,8)))
   metacarpal_arch(s,arch)
  fingers(s,.0 if kind=='kneel' else .22 if kind=='cuffed' else 1.4*(.5-.5*cos(phase)) if kind=='finger' else (.85 if s=='R' else .48),trigger_mode=kind not in ['finger','kneel','cuffed'])
  if s=='L' and armed:support_fingers(q,weapon_q)
  if s=='R' and armed:
   held_thumb(q,weapon_q);safe_index(q,weapon_q)
 if kind=='look':
  for s in ['L','R']:arm.pose.bones['eye.'+s].rotation_quaternion=Quaternion((0,0,1),scan*.5)
 bpy.context.view_layer.update()

# Build a dimensional test rifle in the ready-pose world coordinates; bind it back to rest.
# It is a prop for grip validation, NOT the rebuilt game weapon system.
pose('aim',0)
weapon=[]
# These are authored as unbound world geometry first, then inverse-bound to the wrist.
before=set(export_objs)
cube('Rifle_Receiver',(-.145,-.405,1.488),(.062,.245,.072),metal,'wrist.R',.008)
cube('Rifle_Handguard',(-.145,-.608,1.488),(.067,.19,.063),polymer,'wrist.R',.009)
# A real forearm clearance, not a thick cuboid surrounding the wrist.
# The stock tapers towards the receiver; its lower rear remains a butt pad.
stock_vertices=[]
for x in [-.182,-.108]:
 stock_vertices.extend([(x,-.2875,1.505),(x,-.1525,1.4655),
                        (x,-.1525,1.5445),(x,-.2875,1.5445)])
stock_mesh=bpy.data.meshes.new('TaperedStock')
stock_mesh.from_pydata(stock_vertices,[],[(3,2,1,0),(4,5,6,7),
 (0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]);stock_mesh.update()
stock=bpy.data.objects.new('Rifle_Stock',stock_mesh);bpy.context.collection.objects.link(stock)
bevel=stock.modifiers.new('Stock soft edges','BEVEL');bevel.width=.004;bevel.segments=3
applymods(stock);stock.data.materials.append(polymer);bind(stock,bone='wrist.R');gear.append(stock)
cube('Rifle_Buttpad',(-.145,-.148,1.505),(.078,.012,.084),rubber,'wrist.R',.005)
cube('Rifle_Grip',(-.145,-.365,1.434),(.034,.059,.097),rubber,'wrist.R',.006)
cube('Rifle_Magazine',(-.145,-.466,1.409),(.04,.07,.12),polymer,'wrist.R',.008)
tube('Rifle_Barrel',[(-.145,-.707,1.49),(-.145,-.873,1.49)],.011,metal,'wrist.R',16)
tube('Rifle_Muzzle',[(-.145,-.858,1.49),(-.145,-.899,1.49)],.016,metal,'wrist.R',16)
cube('Rifle_Rail',(-.145,-.465,1.534),(.048,.33,.012),metal,'wrist.R',.002)
for j in range(13):cube('Rifle_RailTooth',(-.145,-.310-j*.022,1.542),(.051,.010,.010),metal,'wrist.R',.001)
cube('Rifle_Optic',(-.145,-.350,1.572),(.038,.043,.052),polymer,'wrist.R',.009)
tube('Rifle_TriggerGuard',[(-.145,-.394,1.467),(-.145,-.424,1.467),(-.145,-.426,1.446),(-.145,-.395,1.446)],.003,metal,'wrist.R',8)
inv=rest['wrist.R'] @ arm.pose.bones['wrist.R'].matrix.inverted()
for o in [o for o in export_objs if o not in before]:
 tag=o.data.attributes.new('qa_part','INT','FACE')
 for face in tag.data:face.value=1 if o.name.startswith('Rifle_Stock') else 2 if o.name.startswith('Rifle_Buttpad') else 0
 for v in o.data.vertices:v.co=inv@(v.co+Vector((0,-HOLD_FORWARD_M,.045)))
 o.name='TrainingRifle_'+o.name;weapon.append(o)
# Separate restrained-state prop; hidden in every other study clip.
pose('cuffed',0)
cuffparts=[]
for side in ['L','R']:
 wrist=arm.pose.bones['wrist.'+side].head.copy()
 points=[wrist+Vector((.031*cos(2*pi*j/32),.031*sin(2*pi*j/32),-.004)) for j in range(33)]
 part=tube('Cuff_Ring_'+side,points,.0045,metal,'wrist.'+side,8)
 inverse=rest['wrist.'+side]@arm.pose.bones['wrist.'+side].matrix.inverted()
 for v in part.data.vertices:v.co=inverse@v.co
 cuffparts.append(part)
for j,x in enumerate([-.026,-.009,.009,.026]):
 points=[Vector((x+.012*cos(2*pi*k/16),.32+(.006*sin(2*pi*k/16) if j%2==0 else 0),.616+(.006*sin(2*pi*k/16) if j%2 else 0))) for k in range(17)]
 part=tube('Cuff_Link',points,.0023,metal,'wrist.R',6)
 inverse=rest['wrist.R']@arm.pose.bones['wrist.R'].matrix.inverted()
 for v in part.data.vertices:v.co=inverse@v.co
 cuffparts.append(part)
# Merge rigid equipment by functional category; all weighted parts keep their bone bindings.
def join_list(items,name):
 if not items:return None
 bpy.ops.object.select_all(action='DESELECT')
 for o in items:o.select_set(True)
 bpy.context.view_layer.objects.active=items[0];bpy.ops.object.join();o=bpy.context.object;o.name=name
 # Duplicate Armature modifiers must not be stacked after joining.
 for m in list(o.modifiers)[1:]:o.modifiers.remove(m)
 return o
rigiditems=[o for o in gear if o not in weapon and o not in cuffparts]
weaponobj=join_list(weapon,'TrainingRifle')
cuffobj=join_list(cuffparts,'Cuffs')
gearobj=join_list(rigiditems,'Equipment_BoneBound')
export_objs=[body,shirt,pants,gloves,gearobj,weaponobj,cuffobj]
# Author readable clips as per-bone quaternion / translation samples. No baked object teleporting.
clips=[('ready_idle','ready',2.0),('aim_idle','aim',2.0),('walk_ready','walk',1.0),('crouch_ready','crouch',1.0),('crouch_walk','crouch_walk',1.2),('kneel_hands_up','kneel',1.0),('cuffed_idle','cuffed',1.2),('look_scan','look',2.0),('finger_articulation','finger',2.0)]
animated=[b.name for b in arm.data.bones if not b.name.startswith('CTRL_')]
arm.animation_data_clear();bpy.context.scene.render.fps=24
for clip,kind,sec in clips:
 action=bpy.data.actions.new(clip);arm.animation_data_create();arm.animation_data.action=action
 count=round(sec*24)
 for fr in range(count+1):
  bpy.context.scene.frame_set(fr+1);pose(kind,fr/max(1,count))
  for n in animated:
   pb=arm.pose.bones[n]
   pb.keyframe_insert(data_path='location',frame=fr+1,group=n)
   pb.keyframe_insert(data_path='rotation_quaternion',frame=fr+1,group=n)
 # Each action is exported; no default force-push or old animation copy is involved.
 action.use_fake_user=True
arm.animation_data.action=bpy.data.actions['ready_idle'];bpy.context.scene.frame_start=1;bpy.context.scene.frame_end=49;bpy.context.scene.frame_set(1);pose('ready')
cuffobj.hide_render=True
# Source and import metadata are factual, not a completion claim for game integration.
meta={'schema_version':1,'name':'CQB tactical buddy V2 study','anatomical_height_m':1.8,'source':'MPFB2 v2.0.18 CC0 assets','source_commit':'d0a32e57a7f915cb2f2b95410e2117648c7bbb7e','deformation_bones':[b.name for b in arm.data.bones if b.use_deform],'authoring_handles':[b.name for b in arm.data.bones if not b.use_deform],'clips':[{ 'name':a,'intent':k,'seconds':s} for a,k,s in clips],'semantic_bones':{'motion_root':'root','pelvis':'pelvis','head':'head','right_hand':'wrist.R','left_hand':'wrist.L','right_foot':'foot.R','left_foot':'foot.L'},'weapon_visibility':{'kneel_hands_up':False,'cuffed_idle':False,'finger_articulation':False},'limits':['Standalone character study, not integrated with Enemy/Buddy/Hitboxes','Generate the separate native limb-authoring source with add_authoring_rig.py; the baked base contains bare handles','No facial rig, ragdoll, full reload/interaction library or target GPU performance acceptance','Gameplay transitions, events and exact eye/optic alignment remain unaccepted']}
(ROOT/('runtime/character_definition.json' if not V3_STAGE1 else 'runtime/character_definition_twist_channels.json')).write_text(json.dumps(meta,ensure_ascii=False,indent=2))
meta['hold_fit']={'weapon_forward_m':HOLD_FORWARD_M,'upper_body_yaw_deg':HOLD_TORSO_YAW_DEG,'low_ready_pitch_deg':READY_PITCH_DEG,'index_finger':'extended outside trigger guard','grip_solver':'anatomical MCP contact with shared rigid weapon frame'}
arm.rotation_euler.z=pi
meta['coordinate_system']={'unit':'metre','blender_up':'Z','blender_forward':'+Y','godot_up':'Y','godot_forward':'-Z'}
(ROOT/('runtime/character_definition.json' if not V3_STAGE1 else 'runtime/character_definition_twist_channels.json')).write_text(json.dumps(meta,ensure_ascii=False,indent=2))
# All output images are embedded for the transport GLB; the source packs its own textures.
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/('source/'+OUT_STEM+'.generated.blend')),compress=True)
bpy.ops.object.select_all(action='DESELECT');arm.select_set(True)
for o in export_objs:o.select_set(True)
bpy.context.view_layer.objects.active=arm
bpy.ops.export_scene.gltf(filepath=str(ROOT/('runtime/'+OUT_STEM+'.glb')),export_format='GLB',use_selection=True,export_yup=True,export_skins=True,export_animations=True,export_def_bones=True,export_animation_mode='ACTIONS',export_optimize_animation_size=True)
summary={'objects':len(export_objs),'vertices':sum(len(o.data.vertices) for o in export_objs),'triangles':sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in export_objs),'deformation_bones':len(meta['deformation_bones']),'authoring_handles':len(meta['authoring_handles']),'clips':len(clips),'glb_bytes':(ROOT/('runtime/'+OUT_STEM+'.glb')).stat().st_size}
(ROOT/('runtime/build_summary.json' if not V3_STAGE1 else 'runtime/build_summary_twist_channels.json')).write_text(json.dumps(summary,indent=2))
print('CHARACTER_V2_BUILD_DONE',json.dumps(summary))
