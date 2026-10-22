"""VISUALLY REJECTED WORK-IN-PROGRESS. Reference-driven character candidate. Preserves source armature, no game replacement.
Run: python build_reference_character.py --root /data/cqb-remodel
Requires Blender bpy 5.1.2 (offline source/render environment, not game's engine).
"""
import bpy, math, json, os, sys, argparse, hashlib
import numpy as np
from pathlib import Path
from mathutils import Vector, Matrix
from mathutils.kdtree import KDTree
P=argparse.ArgumentParser();P.add_argument('--project',required=True);P.add_argument('--output',required=True);P.add_argument('--render',action='store_true');A=P.parse_args()
PROJECT=Path(A.project).resolve();ROOT=Path(A.output).resolve();OUT=ROOT/'output';OUT.mkdir(exist_ok=True,parents=True);(ROOT/'qa').mkdir(exist_ok=True)
if PROJECT==ROOT or PROJECT in ROOT.parents:raise ValueError('Use an output directory outside the game project')
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
ASSETS=[];groups={};rig=None
inputs=[('head','assets/characters/v2/parts/00_Skin_HeadNeck.gltf'),('gloves','assets/characters/v2/parts/01_Articulated_Gloves.gltf'),('shirt','assets/characters/hold/parts/02_Combat_Shirt_Left.gltf'),('shirt','assets/characters/hold/parts/02_Combat_Shirt_Right.gltf'),('pants','assets/characters/wardrobe/parts/03_Combat_Trousers.gltf')]
EXPECTED_INPUTS={'assets/characters/v2/parts/00_Skin_HeadNeck.gltf': '54efe189baf70268b0c6f6603a71d88a7cf892f11944ab7c704f9b9e446be81e', 'assets/characters/v2/parts/01_Articulated_Gloves.gltf': '38a31601131f977e7ec36a9ea4173f2a4aa860fa2ce93a7293ca9cc89d9d5a79', 'assets/characters/hold/parts/02_Combat_Shirt_Right.gltf': 'b742731125ebd2f1066ad6789a95bd1c58c02253958075c9c05541bf4730726b', 'assets/characters/hold/parts/02_Combat_Shirt_Left.gltf': '9f43a12c2a5f673fdc067e2f402eb05b8cdbee1fd4a7988bddbfb671de29753f', 'assets/characters/wardrobe/parts/03_Combat_Trousers.gltf': '76534e7b2c7cd4f64a55ff97b6bd238750a5607d83afc10fcc7f008760167a3e'}
for kind,path in inputs:
 actual=hashlib.sha256((PROJECT/path).read_bytes()).hexdigest()
 if actual!=EXPECTED_INPUTS[path]:raise ValueError('Input fingerprint changed: '+path)
 before=set(bpy.data.objects);bpy.ops.import_scene.gltf(filepath=str(PROJECT/path));new=set(bpy.data.objects)-before
 arm=next(o for o in new if o.type=='ARMATURE')
 arm.animation_data_clear();arm.data.pose_position='REST'
 if rig is None:rig=arm
 for o in list(new):
  if o.type=='MESH' and len(o.data.vertices)>100:
   mw=o.matrix_world.copy();o.parent=None;o.matrix_world=mw
   for mod in o.modifiers:
    if mod.type=='ARMATURE':mod.object=rig
   ASSETS.append(o);groups.setdefault(kind,[]).append(o);o['category']=kind
  elif o!=rig:bpy.data.objects.remove(o,do_unlink=True)
# preserve current bone names, parents, matrices verbatim in Blender source
rig.name='CQB_CharacterRig';rig['reference_contract']='164 bones; current production skeleton; candidate only'
for pb in rig.pose.bones:pb.matrix_basis=Matrix.Identity(4)
rest_snapshot={b.name:{'parent':b.parent.name if b.parent else None,'matrix':[list(row) for row in b.matrix_local],'length':b.length} for b in rig.data.bones}
(ROOT/'qa/bone-contract-blender.json').write_text(json.dumps(rest_snapshot,indent=2))

def material(name,color,rough=.7,metal=0,tex=None):
 m=bpy.data.materials.new(name);m.diffuse_color=(*color,1);m.use_nodes=True
 n=m.node_tree.nodes;bs=n.get('Principled BSDF');bs.inputs['Base Color'].default_value=(*color,1);bs.inputs['Roughness'].default_value=rough;bs.inputs['Metallic'].default_value=metal
 bs.inputs['Specular IOR Level'].default_value=.28
 if tex:
  image=make_texture(tex,color);im=n.new('ShaderNodeTexImage');im.image=image;m.node_tree.links.new(im.outputs['Color'],bs.inputs['Base Color'])
  noise=n.new('ShaderNodeTexNoise');noise.inputs['Scale'].default_value=650 if tex!='skin' else 210;noise.inputs['Detail'].default_value=2
  bump=n.new('ShaderNodeBump');bump.inputs['Strength'].default_value=.15 if tex!='skin' else .10;bump.inputs['Distance'].default_value=.00022 if tex!='skin' else .00014
  m.node_tree.links.new(noise.outputs['Fac'],bump.inputs['Height']);m.node_tree.links.new(bump.outputs['Normal'],bs.inputs['Normal'])
 return m

def make_texture(kind,col):
 name='Ref_'+kind+'_'+str(col)
 if name in bpy.data.images:return bpy.data.images[name]
 N=512;y,x=np.mgrid[:N,:N];rng=np.random.default_rng(21026)
 if kind=='skin':v=.99+rng.normal(0,.022,(N,N))+.014*np.sin(x*.11)*np.sin(y*.09)
 else:
  # Fine twill / basket weave, non-destructive albedo. No baked shadows.
  thread=(np.sin(x*math.pi/2)*np.sin(y*math.pi/2))
  v=.99+.008*thread+.004*np.sin((x+y)*math.pi/4)+rng.normal(0,.004,(N,N))
 a=np.ones((N,N,4),dtype=np.float32)
 # image is sRGB; convert linear authoring color to sRGB for Blender input
 rgb=np.asarray(col);rgb=np.where(rgb<=.0031308,rgb*12.92,1.055*rgb**(1/2.4)-.055)
 a[:,:,:3]=np.clip(v[:,:,None]*rgb[None,None,:],0,1)
 im=bpy.data.images.new(name,width=N,height=N);im.pixels.foreach_set(a.ravel());im.pack();return im

cloth=material('R26_OliveGrey_Ripstop',(.047,.054,.038),.91,tex='twill')
reinforce=material('R26_ReinforcedPanels',(.041,.047,.033),.93,tex='twill')
nylon=material('R26_Charcoal_Cordura',(.018,.020,.018),.87,tex='cordura')
webbing=material('R26_Woven_Webbing',(.027,.030,.026),.90,tex='webbing')
stitch=material('R26_SeamThread',(.064,.070,.052),.92)
polymer=material('R26_Matte_Polymer',(.021,.025,.024),.64)
rubber=material('R26_Rubber_Soles',(.012,.014,.013),.88)
leather=material('R26_Leather_Gloves_Boots',(.027,.030,.027),.59,tex='leather')
metal=material('R26_BlackenedMetal',(.025,.029,.027),.42,.65)
skin=material('R26_Skin',(.43,.265,.174),.49,tex='skin');skin.node_tree.nodes.get('Principled BSDF').inputs['Subsurface Weight'].default_value=.065
lip=material('R26_Lips',(.32,.137,.107),.56)
hairmat=material('R26_CroppedHair',(.022,.014,.009),.76)
eye_white=material('R26_Sclera',(.53,.48,.41),.24)
iris=material('R26_BrownIris',(.055,.029,.014),.28)
pupil=material('R26_Pupil',(.002,.002,.0015),.15)
# Replace source placeholder appearance, preserve mesh topology and skin weights.
for kind,objects in groups.items():
 for o in objects:
  for i,m in enumerate(o.data.materials):
   o.data.materials[i]=lip if m and m.name.startswith('Lip') else skin if kind=='head' else leather if kind=='gloves' else cloth
  for poly in o.data.polygons:poly.use_smooth=True
# Smooth only irregular open clothing boundaries; do not change the skeleton or global garment fit.
import bmesh
for objects in [groups['shirt'],groups['pants']]:
 for o in objects:
  bm=bmesh.new();bm.from_mesh(o.data);boundary=[v for v in bm.verts if v.is_boundary]
  for it in range(7):
   updates={}
   for v in boundary:
    neigh=[e.other_vert(v) for e in v.link_edges if e.is_boundary]
    if len(neigh)==2:updates[v]=v.co*.55+(neigh[0].co+neigh[1].co)*.225
   for v,co in updates.items():v.co=co
  bm.to_mesh(o.data);bm.free();o.data.update()

# cloth folds: geometry already has local authoring folds; add modest drape, not white-noise displacement.
for kind in ['shirt','pants']:
 for o in groups[kind]:
  inv=o.matrix_world.inverted();normalmat=o.matrix_world.to_3x3().inverted().transposed()
  for v in o.data.vertices:
   w=o.matrix_world@v.co;n=(normalmat@v.normal).normalized();x,y,z=w
   if kind=='shirt':
    influence=math.exp(-((abs(x)-.32)/.12)**2)
    fold=.0028*math.sin(z*105+abs(x)*37)*influence+.0014*math.sin(z*145-x*40)*math.exp(-((z-1.06)/.10)**2)
   else:
    fold=.0025*math.sin(z*98+x*43)*math.exp(-((z-.63)/.15)**2)+.0018*math.sin(z*130+x*57)*math.exp(-((z-.25)/.10)**2)
   v.co=inv@(w+n*fold)

# Geometry helpers: output meshes with explicit skin groups, no added bones.
def tag(o,mat,category,bone=None):
 o.data.materials.clear();o.data.materials.append(mat);o['category']=category
 for p in o.data.polygons:p.use_smooth=True
 if bone:
  assert bone in rig.data.bones,bone
  vg=o.vertex_groups.new(name=bone);vg.add(range(len(o.data.vertices)),1.0,'REPLACE');mod=o.modifiers.new('Current164BoneSkin','ARMATURE');mod.object=rig
 o.select_set(False)
 ASSETS.append(o);groups.setdefault(category,[]).append(o);return o

def apply(o,mod):
 bpy.context.view_layer.objects.active=o;o.select_set(True);bpy.ops.object.modifier_apply(modifier=mod.name);o.select_set(False)

def mesh(name,verts,faces,mat,cat,bone=None):
 me=bpy.data.meshes.new(name);me.from_pydata(verts,[],faces);me.update();o=bpy.data.objects.new(name,me);scene.collection.objects.link(o)
 # Deterministic planar UV so image material survives standard glTF export.
 uv=me.uv_layers.new(name='UVMap')
 for p in me.polygons:
  for li in p.loop_indices:
   co=me.vertices[me.loops[li].vertex_index].co;uv.data[li].uv=(co.x*3.8,co.z*3.8)
 return tag(o,mat,cat,bone)

def box(name,loc,size,mat,cat,bone=None,bevel=.006):
 bpy.ops.object.select_all(action='DESELECT')
 bpy.ops.mesh.primitive_cube_add(size=1,location=loc);o=bpy.context.object;o.name=name;o.dimensions=size
 bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 if bevel:
  m=o.modifiers.new('Tailored_Edge_Radius','BEVEL');m.width=bevel;m.segments=3;apply(o,m)
 return tag(o,mat,cat,bone)

def sphere(name,loc,scale,mat,cat,bone=None,segments=32,rings=16):
 bpy.ops.object.select_all(action='DESELECT')
 bpy.ops.mesh.primitive_uv_sphere_add(segments=segments,ring_count=rings,location=loc);o=bpy.context.object;o.name=name;o.scale=scale;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);return tag(o,mat,cat,bone)

def tube(name,points,radius,mat,cat,bone=None,cyclic=False):
 bpy.ops.object.select_all(action='DESELECT')
 cu=bpy.data.curves.new(name,'CURVE');cu.dimensions='3D';cu.resolution_u=2;cu.bevel_depth=radius;cu.bevel_resolution=2
 s=cu.splines.new('POLY');s.points.add(len(points)-1)
 for p,v in zip(s.points,points):p.co=(*v,1)
 s.use_cyclic_u=cyclic;o=bpy.data.objects.new(name,cu);scene.collection.objects.link(o);bpy.context.view_layer.objects.active=o;o.select_set(True);bpy.ops.object.convert(target='MESH');o.select_set(False);return tag(o,mat,cat,bone)

def ring(name,c,rx,ry,width,mat,cat,bone,N=48):
 verts=[]
 for z in [-width/2,width/2]:
  for i in range(N):a=2*math.pi*i/N;verts.append((c[0]+rx*math.cos(a),c[1]+ry*math.sin(a),c[2]+z))
 faces=[(i,(i+1)%N,(i+1)%N+N,i+N) for i in range(N)]
 o=mesh(name,verts,faces,mat,cat,bone);m=o.modifiers.new('Webbing_Thickness','SOLIDIFY');m.thickness=.002;apply(o,m);return o

def weight_from(o,targets):
 kd=KDTree(sum(len(t.data.vertices) for t in targets));src=[]
 for t in targets:
  for v in t.data.vertices:
   weights={t.vertex_groups[g.group].name:g.weight for g in v.groups if t.vertex_groups[g.group].name in rig.data.bones}
   kd.insert(t.matrix_world@v.co,len(src));src.append(weights)
 kd.balance()
 for v in o.data.vertices:
  _,idx,_=kd.find(o.matrix_world@v.co)
  for name,w in src[idx].items():
   vg=o.vertex_groups.get(name) or o.vertex_groups.new(name=name);vg.add([v.index],w,'REPLACE')
 mod=o.modifiers.new('Transferred_Current164_Skin','ARMATURE');mod.object=rig

# Plate carrier, shaped plate contours with bevelled layered edges.
def plate(name,y,z,w,h,thick,mat,bone):
 # eight-point shoulder cut silhouette; broad lower chest, chamfered upper shoulders
 profile=[(-w*.5,-h*.5),(w*.5,-h*.5),(w*.5,h*.23),(w*.31,h*.5),(-w*.31,h*.5),(-w*.5,h*.23)]
 verts=[(x,y+d,z+v) for d in [-thick*.5,thick*.5] for x,v in profile];n=len(profile)
 faces=[tuple(reversed(range(n))),tuple(range(n,2*n))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
 o=mesh(name,verts,faces,mat,'carrier',bone);m=o.modifiers.new('Soft_Padded_Edge','BEVEL');m.width=.008;m.segments=3;apply(o,m);return o
plate('Front_PlateCarrier',.171,1.287,.365,.35,.047,nylon,'spine01')
plate('Back_PlateCarrier',-.128,1.287,.35,.35,.045,nylon,'spine01')
for side in [-1,1]:
 # Shoulder straps crossing actual shoulder surface, not floating flat cubes.
 pts=[(side*.133,.182,1.417),(side*.151,.113,1.469),(side*.152,.041,1.495),(side*.146,-.049,1.47),(side*.131,-.133,1.42)]
 # thick strap as sampled ribbon with transverse width
 verts=[]
 for x,y,z in pts:verts.extend([(x-.026,y,z),(x+.026,y,z)])
 faces=[(2*i,2*i+1,2*i+3,2*i+2) for i in range(len(pts)-1)]
 o=mesh('Padded_ShoulderStrap_'+str(side),verts,faces,nylon,'carrier');weight_from(o,groups['shirt']);m=o.modifiers.new('Padding','SOLIDIFY');m.thickness=.010;apply(o,m)
 box('Shoulder_Buckle_'+str(side),(side*.142,.164,1.436),(.046,.013,.030),polymer,'carrier','spine01',.004)
 # elastic cummerbund side panels
 box('Cummerbund_'+str(side),(side*.190,.015,1.18),(.024,.25,.13),nylon,'carrier','spine02',.009)
 for z in [1.145,1.186,1.227]:box('Side_MOLLE_'+str(side)+str(z),(side*.206,.01,z),(.006,.23,.021),webbing,'carrier','spine02',.002)
# upper front velcro field
box('Front_Velcro_Field',(0,.200,1.371),(.235,.009,.069),webbing,'carrier','spine01',.004)
box('Plain_ID_Patch',(.068,.207,1.376),(.059,.005,.042),reinforce,'carrier','spine01',.002)
for row,z in enumerate([1.344,1.374]):
 for col in range(5):box(f'Chest_Web_{row}_{col}',(-.097+col*.039,.207,z),(.030,.004,.009),nylon,'carrier','spine01',.001)
for row,z in enumerate([1.17,1.212,1.254,1.296,1.337]):
 for col in range(6):box(f'Back_MOLLE_{row}_{col}',(-.135+col*.054,-.157,z),(.048,.005,.019),webbing,'carrier','spine01',.0018)
for i,x in enumerate([-.105,0,.105]):
 box(f'MagPouch_{i}',(x,.232,1.197),(.092,.068,.173),nylon,'pouches','spine02',.009)
 box(f'MagPouch_Lip_{i}',(x,.240,1.286),(.093,.058,.012),webbing,'pouches','spine02',.003)
 box(f'Magazine_Visible_{i}',(x,.23,1.294),(.066,.033,.074),polymer,'pouches','spine02',.004)
 for k in range(4):box(f'Mag_Rib_{i}_{k}',(x-.025+k*.017,.249,1.304),(.003,.003,.040),metal,'pouches','spine02',.001)
 for j,z in enumerate([1.153,1.192,1.231]):
  box(f'Pouch_Webbing_{i}_{j}',(x,.269,z),(.083,.005,.020),webbing,'pouches','spine02',.002)
 for sign in [-1,1]:tube(f'Pouch_Stitch_{i}_{sign}',[(x+sign*.038,.271,z) for z in np.linspace(1.125,1.268,15)],.0006,stitch,'pouches','spine02')
 tube('Bungee_'+str(i),[(x-.025,.244,1.32),(x-.028,.247,1.338),(x+.025,.247,1.338),(x+.029,.245,1.32)],.0015,webbing,'pouches','spine02')
# Side utility and restrained radio, no helmet gear.
box('Utility_SidePouch',(-.218,.119,1.182),(.086,.118,.18),nylon,'pouches','spine02',.015)
tube('Utility_Zipper',[(-.264,.061,1.27),(-.266,.163,1.27),(-.265,.176,1.22),(-.264,.176,1.12)],.0014,metal,'pouches','spine02')
box('Radio_Body',(.185,.055,1.32),(.055,.046,.127),polymer,'pouches','spine01',.006)
tube('Radio_Antenna',[(.19,.055,1.38),(.19,.055,1.49)],.0028,rubber,'pouches','spine01')
box('PTT',(.126,.192,1.405),(.036,.024,.05),polymer,'pouches','spine01',.005)
for k in range(6):box('PTT_Grill_'+str(k),(.126,.206,1.39+k*.005),(.023,.002,.0017),rubber,'pouches','spine01',0)
# belt and buckle, secondary pouches and empty holster
ring('Duty_Belt',(0,.022,1.014),.185,.150,.049,webbing,'belt','pelvis')
box('Belt_Buckle',(0,.179,1.014),(.065,.014,.041),polymer,'belt','pelvis',.004)
box('Buckle_Insert',(0,.188,1.014),(.039,.006,.025),metal,'belt','pelvis',.002)
for x in [-.137,-.07,.075,.14]:box('Belt_Loop_'+str(x),(x,.12*math.sqrt(max(.01,1-(x/.19)**2)),1.015),(.020,.012,.059),nylon,'belt','pelvis',.002)
box('Rear_AdminPouch',(0,-.142,.976),(.173,.065,.097),nylon,'belt','pelvis',.013)
box('Left_Belt_Pouch',(-.19,.005,.966),(.060,.065,.11),nylon,'belt','pelvis',.009)
box('Empty_Right_ThighHolster',(.235,.006,.836),(.070,.078,.18),polymer,'belt','upperleg01.R',.014)
ring('Holster_ThighStrap',(.139,.002,.81),.100,.093,.030,webbing,'belt','upperleg01.R')
box('Thigh_StrapBuckle',(.177,.104,.81),(.052,.015,.031),polymer,'belt','upperleg01.R',.004)
# Sleeves: reinforcement panels and seams follow nearest original weights.
for side in [-1,1]:
 # Surface-following sleeve pocket, not a box intersecting the deltoid.
 verts=[];faces=[];refs={}
 for src in groups['shirt']:
  for poly in src.data.polygons:
   coords=[src.matrix_world@src.data.vertices[ii].co for ii in poly.vertices]
   mid=sum(coords,Vector())/len(coords)
   if side*mid.x>.245 and side*mid.x<.36 and 1.305<mid.z<1.425 and mid.y>-.02:
    ff=[]
    for ii,c in zip(poly.vertices,coords):
     key=(src.name,ii)
     if key not in refs:
      normal=(src.matrix_world.to_3x3().inverted().transposed()@src.data.vertices[ii].normal).normalized();refs[key]=len(verts);verts.append(tuple(c+normal*.003))
     ff.append(refs[key])
    faces.append(ff)
 if faces:
  o=mesh('Conforming_SleevePocket_'+str(side),verts,faces,reinforce,'garment_detail');weight_from(o,groups['shirt']);m=o.modifiers.new('Pocket_Fabric_Thickness','SOLIDIFY');m.thickness=.0016;apply(o,m)
 o=box('Cargo_ThighPocket_'+str(side),(side*.215,.024,.743),(.040,.119,.16),cloth,'garment_detail',None,.008);weight_from(o,groups['pants'])
 o=box('Cargo_Flap_'+str(side),(side*.240,.023,.817),(.011,.123,.035),reinforce,'garment_detail',None,.004);weight_from(o,groups['pants'])
 # zipper and seam marks on front of trousers
 pts=[(side*(.104+.016*math.sin((z-.76)*4)),.127,z) for z in np.linspace(.85,.99,22)]
 o=tube('Front_Trouser_Seam_'+str(side),pts,.0008,stitch,'garment_detail');weight_from(o,groups['pants'])
# high collar fitted around neck; separate from mask
verts=[];N=48
for k,(z,rx,ry,cy) in enumerate([(1.476,.088,.083,.017),(1.53,.068,.066,.024),(1.563,.062,.061,.029)]):
 for i in range(N):
  a=math.tau*i/N;verts.append((rx*math.cos(a),cy+ry*math.sin(a),z))
o=mesh('High_Collar',verts,[(k*N+i,k*N+(i+1)%N,(k+1)*N+(i+1)%N,(k+1)*N+i) for k in range(2) for i in range(N)],cloth,'garment_detail');weight_from(o,groups['shirt']);m=o.modifiers.new('Collar_Thickness','SOLIDIFY');m.thickness=.003;apply(o,m)
o=tube('Collar_Zipper',[(0,.104,1.48),(0,.091,1.53),(0,.092,1.56)],.0012,metal,'garment_detail');weight_from(o,groups['shirt'])
# Knee cups are rigid hard-surface pads, straps separate.
for side,label in [(-1,'L'),(1,'R')]:
 x=side*.155;z=.515
 verts=[(x,.162,z)]
 rings=5;N=40
 for j in range(1,rings+1):
  f=j/rings
  for i in range(N):
   a=math.tau*i/N;verts.append((x+.065*f*math.cos(a),.133+.030*(1-f*f),z+.087*f*math.sin(a)))
 faces=[(0,1+i,1+(i+1)%N) for i in range(N)]
 for j in range(rings-1):
  for i in range(N):a=1+j*N+i;b=1+j*N+(i+1)%N;faces.append((a,b,b+N,a+N))
 o=mesh('Hard_Kneepad_'+label,verts,faces,polymer,'kneepads','lowerleg01.'+label);m=o.modifiers.new('PadShell','SOLIDIFY');m.thickness=.006;apply(o,m)
 tube('Kneepad_Rim_'+label,[(x+.065*math.cos(a),.133,z+.087*math.sin(a)) for a in np.linspace(0,math.tau,65)],.0024,rubber,'kneepads','lowerleg01.'+label,True)
 for dz in [-.043,.044]:
  ring('Kneepad_Strap_'+label+str(dz),(x,.018,z+dz),.086,.106,.023,webbing,'kneepads','lowerleg01.'+label)
 for dx,dz in [(-.04,-.04),(.04,-.04),(-.04,.04),(.04,.04)]:sphere('Pad_Rivet_'+label,(x+dx,.159,z+dz),(.0032,.0017,.0032),metal,'kneepads','lowerleg01.'+label,16,8)
# Rolled source cuffs/neck openings: one weighted mesh per sleeve, no per-edge object spam.
for src in groups['shirt']:
 bm=bmesh.new();bm.from_mesh(src.data);vv=[];ff=[]
 for edge in [e for e in bm.edges if e.is_boundary]:
  pa,pb=[src.matrix_world@v.co for v in edge.verts]
  if abs(pa.x)<.39 and pa.z<1.47:continue
  axis=(pb-pa).normalized();ref=Vector((0,0,1))
  if abs(axis.dot(ref))>.9:ref=Vector((1,0,0))
  uu=axis.cross(ref).normalized()*.0011;ww=axis.cross(uu).normalized()*.0011;start=len(vv)
  for point in [pa,pb]:
   for k in range(8):vv.append(tuple(point+uu*math.cos(k*math.tau/8)+ww*math.sin(k*math.tau/8)))
  for k in range(8):ff.append((start+k,start+(k+1)%8,start+(k+1)%8+8,start+k+8))
 if ff:
  obj=mesh('Tailored_BoundaryPiping_'+src.name,vv,ff,reinforce,'garment_detail');weight_from(obj,[src])
 bm.free()
# New boot bodies: shaped soles/toe box/ankle shaft. separate rigid foot and flexible shaft.
for side,label in [(-1,'L'),(1,'R')]:
 cx=side*.205
 levels=[(.022,.064,.151,.071),(.04,.064,.152,.071),(.065,.062,.145,.072),(.092,.060,.126,.065),(.115,.057,.094,.044),(.142,.055,.074,.028),(.19,.057,.067,.016),(.24,.060,.067,.008)]
 N=48;verts=[]
 for z,rx,ry,cy in levels:
  for i in range(N):
   a=math.tau*i/N;verts.append((cx+rx*math.cos(a),cy+ry*math.sin(a),z))
 faces=[tuple(reversed(range(N)))]+[(k*N+i,k*N+(i+1)%N,(k+1)*N+(i+1)%N,(k+1)*N+i) for k in range(len(levels)-1) for i in range(N)]
 o=mesh('CombatBoot_'+label,verts,faces,leather,'boots');
 for v in o.data.vertices:
  z=v.co.z;mix=max(0,min(1,(z-.12)/.12))*.75
  for bone,w in [('foot.'+label,1-mix),('lowerleg02.'+label,mix)]:
   vg=o.vertex_groups.get(bone) or o.vertex_groups.new(name=bone)
   if w:vg.add([v.index],w,'REPLACE')
 mod=o.modifiers.new('BootAnkleSkin','ARMATURE');mod.object=rig
 # sole rim and rubber bottom, real tread on underside
 ring('Sole_Rim_'+label,(cx,.071,.036),.065,.153,.019,rubber,'boots','foot.'+label)
 for yy in np.linspace(-.052,.195,9):
  width=.116*math.sqrt(max(.01,1-((yy-.071)/.151)**2))*.9
  box('Sole_Tread_'+label+str(yy),(cx,yy,.021),(width,.014,.009),rubber,'boots','foot.'+label,.002)
 def boot_front(z,dx):
  k=next((k for k in range(len(levels)-1) if levels[k][0]<=z<=levels[k+1][0]),len(levels)-2)
  q=(z-levels[k][0])/(levels[k+1][0]-levels[k][0]);rx,ry,cy=[levels[k][t]*(1-q)+levels[k+1][t]*q for t in [1,2,3]]
  return cy+ry*math.sqrt(max(.01,1-(dx/rx)**2))
 for j in range(7):
  z=.092+j*.020;yy=boot_front(z,.032)
  for sign in [-1,1]:sphere('Lace_Eye_'+label,(cx+sign*.032,yy+.001,z),(.004,.002,.0035),metal,'boots','foot.'+label,12,8)
  if j<6:
   zn=z+.020;yn=boot_front(zn,.032)
   for sign in [-1,1]:tube('Lace_'+label+str(j)+str(sign),[(cx+sign*.032,yy+.003,z),(cx,boot_front(z+.010,0)+.004,z+.01),(cx-sign*.032,yn+.003,zn)],.0015,nylon,'boots','foot.'+label)
 for sign in [-1,1]:
  pts=[(cx+sign*.039,boot_front(z,.039)+.002,z) for z in np.linspace(.10,.23,25)]
  tube('Leather_AnkleSeam_'+label+str(sign),pts,.0009,stitch,'boots','foot.'+label)
 tube('Boot_ToeSeam_'+label,[(cx+.057*math.cos(a),.09+.11*math.sin(a),.088) for a in np.linspace(0,math.pi,30)],.00085,stitch,'boots','foot.'+label)
# Helmet retained: high-cut shell with real rim and plain mounting blank. No goggles or night-vision device.
N=72;rows=20;verts=[]
for j in range(rows+1):
 for i in range(N):
  a=math.tau*i/N
  # front lower rim protects brow; high-cut side opening above ears
  side=abs(math.cos(a));front=max(0,math.sin(a));back=max(0,-math.sin(a))
  theta_end=1.43-.06*side+.27*back
  t=.018+(theta_end-.018)*j/rows
  verts.append((.118*math.sin(t)*math.cos(a),.045+.146*math.sin(t)*math.sin(a),1.704+.132*math.cos(t)))
faces=[(j*N+i,j*N+(i+1)%N,(j+1)*N+(i+1)%N,(j+1)*N+i) for j in range(rows) for i in range(N)]
faces.append(tuple(reversed(range(N))))
o=mesh('Helmet_HighCut_Shell',verts,faces,polymer,'helmet','head');m=o.modifiers.new('BallisticShell_Thickness','SOLIDIFY');m.thickness=.0045;apply(o,m)
tube('Helmet_Rubber_Rim',verts[-N:],.003,rubber,'helmet','head',True)
# Plain frontal mount blank only, no complex attachments.
box('Helmet_Front_BlankMount',(0,.184,1.753),(.048,.012,.043),polymer,'helmet','head',.006)
# simple side velcro panels follow shell curvature, no equipment
for side in [-1,1]:
 box('Helmet_SideVelcro_'+str(side),(side*.116,.018,1.756),(.005,.066,.032),webbing,'helmet','head',.004)
 # chin straps and buckle. Under-chin line doesn't pass through cheeks.
 tube('ChinStrapFront_'+str(side),[(side*.098,.13,1.705),(side*.092,.142,1.62),(side*.054,.139,1.565)],.004,webbing,'helmet','head')
 tube('ChinStrapBack_'+str(side),[(side*.109,-.023,1.72),(side*.105,.017,1.625),(side*.054,.139,1.565)],.0035,webbing,'helmet','head')
box('ChinStrap_Buckle',(.047,.143,1.57),(.025,.009,.016),polymer,'helmet','head',.002)
# Eyeballs at the actual source bone positions, iris faces +Y.
for label in ['L','R']:
 b=rig.data.bones['eye.'+label];c=rig.matrix_world@b.head_local;c.y+=.004
 print('EYE',label,tuple(c))
 # source eye bones lie at the eyeball centre
 sphere('Eyeball_'+label,c,(.0138,.0138,.0138),eye_white,'face','eye.'+label,40,20)
 sphere('Iris_'+label,(c.x,c.y+.0126,c.z),(.0055,.00125,.0055),iris,'face','eye.'+label,32,16)
 sphere('Pupil_'+label,(c.x,c.y+.0136,c.z),(.0026,.00065,.0026),pupil,'face','eye.'+label,24,12)
# Eyebrow hair geometry follows the source brow line.
for side,label in [(-1,'L'),(1,'R')]:
 for k in range(36):
  u=k/35;xx=side*(.016+.043*u);zz=1.706+.006*math.sin(u*math.pi)-.003*u;yy=.150-.012*u
  tube('Brow_'+label+str(k),[(xx,yy,zz),(xx+side*.003,yy+.001,zz+.002)],.00032,hairmat,'face','head')
# Optional opaque short hair cap. Under helmet; removable for bare-head inspection.
head=groups['head'][0]
# Crop scalp from actual head vertex faces rather than floating sphere.
vs=[];fs=[];lookup={}
for p in head.data.polygons:
 coords=[head.matrix_world@head.data.vertices[i].co for i in p.vertices]
 if all(c.z>1.72 or (c.z>1.68 and c.y<.04) for c in coords):
  face=[]
  for index,c in zip(p.vertices,coords):
   if index not in lookup:
    n=(head.matrix_world.to_3x3().inverted().transposed()@head.data.vertices[index].normal).normalized();lookup[index]=len(vs);vs.append(tuple(c+n*.0016))
   face.append(lookup[index])
  fs.append(face)
if fs:mesh('ShortHair_Scalp',vs,fs,hairmat,'face','head')
# Source has no portrait likeness sculpt; do not claim a photoreal identity match.
# Layer optional mask, independently hidden by default to inspect anatomy.
maskverts=[];maskfaces=[];N=36
for j in range(7):
 z=1.565+j*.010
 for i in range(N+1):
  a=math.pi*(i/N);maskverts.append((.093*math.cos(a),.078+.088*math.sin(a)+(z-1.59)*.25,z))
for j in range(6):
 for i in range(N):k=j*(N+1)+i;maskfaces.append((k,k+1,k+N+2,k+N+1))
o=mesh('Optional_Fabric_FaceCover',maskverts,maskfaces,nylon,'mask','head');o.hide_render=True;o.hide_viewport=True
# No hidden source blocks/helpers in final model.
for o in list(bpy.data.objects):
 if o.type=='MESH' and o not in ASSETS:bpy.data.objects.remove(o,do_unlink=True)
# Save input fingerprint and honest deliverable state.
triangles=sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in ASSETS if not o.hide_render)
report={'stage':'reference reconstruction candidate / not final art','source_commit':'eb0cceb183c893f64cdd26bc71e7f2e0ccc4013c','bones':len(rig.data.bones),'objects':len(ASSETS),'triangles_authoring':triangles,'helmet_retained':True,'goggles':False,'complex_helmet_devices':False,'body_reused':'MPFB CC0-derived head, shirt, trousers and gloves, modified appearance and folds','new_geometry':'helmet shell and rim/straps, carrier/webbing/pouches, belt/holster, pockets/collar, hard kneepads, boots/soles/laces, eye/hair layers','not_accepted':['portrait likeness and final skin/hair','Godot animation deformation','production replacement','LOD/target hardware performance','existing main verify 804/3']}
(ROOT/'qa/candidate-report.json').write_text(json.dumps(report,ensure_ascii=False,indent=2))
# Blender source remains exact skeleton and packed procedural raster albedo; shader bump is Blender-only pending bake.
for im in bpy.data.images:
 if im.name.startswith('Ref_'):im.pack()
scene['candidate_status']='UNACCEPTED: actual 3D candidate, not final reference quality'
rig.data.pose_position='REST'
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'reference_operator.generated.blend'))
# Export selected character for offline viewer; skeleton-safe runtime packager runs independently.
bpy.ops.object.select_all(action='DESELECT');rig.select_set(True)
for o in ASSETS:
 if not o.hide_render:o.hide_set(False);o.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(OUT/'reference_operator_preview.glb'),export_format='GLB',use_selection=True,export_animations=False,export_yup=True,export_skins=True,export_all_influences=True,export_apply=False,export_materials='EXPORT',export_extras=True)
# Camera and studio are for labelled offline previews, not game screenshot evidence.
if A.render:
 scene.render.engine='CYCLES';scene.cycles.samples=24;scene.cycles.use_denoising=True;scene.render.threads_mode='FIXED';scene.render.threads=8
 if scene.world is None:scene.world=bpy.data.worlds.new('StudioWorld')
 scene.world.color=(.24,.24,.24)
 floor=box('StudioFloor',(0,0,-.012),(200,200,.018),material('StudioGrey',(.19,.20,.20),.9),'studio',None,0)
 def area(name,loc,power,size):
  bpy.ops.object.light_add(type='AREA',location=loc);o=bpy.context.object;o.name=name;o.data.energy=power;o.data.shape='DISK';o.data.size=size;o.rotation_euler=(Vector((0,0,1.0))-o.location).to_track_quat('-Z','Y').to_euler()
 area('Studio_Key',(2,3.5,4),420,3.0);area('Studio_Fill',(-2,2,2.6),270,2.5);area('Studio_Rim',(-1,-2,3.5),480,2)
 bpy.ops.object.camera_add(location=(3.2,6,2.65));camera=bpy.context.object;scene.camera=camera;camera.data.type='ORTHO';camera.data.ortho_scale=2.10
 camera.rotation_euler=(Vector((0,0,.94))-camera.location).to_track_quat('-Z','Y').to_euler()
 scene.render.resolution_x=960;scene.render.resolution_y=1200;scene.render.resolution_percentage=100
 scene.view_settings.view_transform='AgX'
 scene.render.filepath=str(OUT/'candidate-front-threequarter.png');bpy.ops.render.render(write_still=True)
print('REFERENCE_CANDIDATE_CREATED',json.dumps(report,ensure_ascii=False))
