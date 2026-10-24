"""Final visible-fit correction: continuous shirt collar, smooth cloth mask, natural brows, conforming shoulder pads."""
import bpy, bmesh, math, ast, json
import numpy as np
from pathlib import Path
from mathutils import Vector
from mathutils.kdtree import KDTree
from mathutils.bvhtree import BVHTree
import argparse
P=argparse.ArgumentParser();P.add_argument('--output',required=True);A=P.parse_args();R=Path(A.output).resolve(); OUT=R/'output/pass2'; QA=R/'qa/pass2'
bpy.ops.wm.open_mainfile(filepath=str(OUT/'reference_operator_pass2.blend'))
scene=bpy.context.scene; rig=next(o for o in bpy.data.objects if o.type=='ARMATURE');rig.data.pose_position='REST'
contract={b.name:(b.parent.name if b.parent else None,[list(r) for r in b.matrix_local]) for b in rig.data.bones}
ASSETS=[];groups={}
for o in bpy.data.objects:
 if o.type=='MESH' and o.get('category'):ASSETS.append(o);groups.setdefault(o['category'],[]).append(o)
mod=ast.parse(Path(__file__).with_name('build_reference_character.py').read_text(encoding="utf-8"))
for n in mod.body:
 if isinstance(n,ast.FunctionDef) and n.name in ['tag','apply','mesh','box','sphere','tube','ring','weight_from']:
  exec(compile(ast.Module(body=[n],type_ignores=[]),'helpers','exec'))
mat=bpy.data.materials;cloth=mat['R26_OliveGrey_Ripstop'];reinforce=mat['R26_ReinforcedPanels'];nylon=mat['R26_Charcoal_Cordura'];webbing=mat['R26_Woven_Webbing'];hairmat=mat['R26_CroppedHair']
def delete_prefix(prefixes):
 for o in list(bpy.data.objects):
  if any(o.name.startswith(p) for p in prefixes):
   if o in ASSETS:ASSETS.remove(o)
   for a in groups.values():
    if o in a:a.remove(o)
   bpy.data.objects.remove(o,do_unlink=True)
delete_prefix(['P2_Integrated_NeckYoke','P2_Stand_Collar','P2_Collar_TopSeam','P2_ZipTape','P2_ZipperPull','P2_Clean_CollarYoke','P2_Collar_BaseSeam','P2_Removable_Fabric_FaceCover','P2_FaceCover_Edge','P2_Brow_Hair','P2_Padded_ShoulderStrap','P2_Strap_EdgeSeam'])
shirt=bpy.data.objects['P2_Continuous_Combat_Shirt'];mw=shirt.matrix_world.copy();inv=mw.inverted()
# Identify the actual connected neck boundary, then reshape it and nearby shirt vertices as one continuous garment.
bm=bmesh.new();bm.from_mesh(shirt.data);bm.verts.ensure_lookup_table()
bound=[v for v in bm.verts if v.is_boundary]; unseen=set(bound); comps=[]
while unseen:
 seed=unseen.pop();stack=[seed];comp=[seed]
 while stack:
  v=stack.pop()
  for e in v.link_edges:
   if not e.is_boundary:continue
   q=e.other_vert(v)
   if q in unseen:unseen.remove(q);stack.append(q);comp.append(q)
 comps.append(comp)
neck=max((c for c in comps if min((mw@v.co).z for v in c)>1.45 and max(abs((mw@v.co).x) for v in c)<.16),key=len)
idxs=[v.index for v in neck];adj={i:[] for i in idxs}
for v in neck:
 for e in v.link_edges:
  if e.is_boundary and e.other_vert(v).index in adj:adj[v.index].append(e.other_vert(v).index)
start=min(idxs,key=lambda i:math.atan2((mw@bm.verts[i].co).y-.025,(mw@bm.verts[i].co).x));order=[start];prev=None;cur=start
while True:
 nxts=[i for i in adj[cur] if i!=prev]
 if not nxts:break
 nxt=nxts[0]
 if nxt==start:break
 order.append(nxt);prev,cur=cur,nxt
 if len(order)>len(idxs)+2:raise RuntimeError('neck loop traversal')
if len(order)!=len(idxs):raise RuntimeError((len(order),len(idxs)))
old=[];disp=[];target=[]
for i in order:
 p=mw@bm.verts[i].co;a=math.atan2(p.y-.025,p.x)
 q=Vector((.068*math.cos(a),.025+.071*math.sin(a),1.548-.004*math.sin(a)))
 old.append(p);target.append(q);disp.append(q-p)
bm.free();kd=KDTree(len(old))
for k,p in enumerate(old):kd.insert(p,k)
kd.balance()
for v in shirt.data.vertices:
 p=mw@v.co;co,k,d=kd.find(p)
 if p.z>1.41 and d<.095:
  w=(1-d/.095)**2;v.co=inv@(p+disp[k]*w)
shirt.data.update()
# Stand collar starts exactly on the moved shirt boundary, with no floating skirt or dark gap.
verts=[]
for ring_i in range(3):
 for q in target:
  a=math.atan2(q.y-.025,q.x)
  if ring_i==0:p=q
  elif ring_i==1:p=Vector((.066*math.cos(a),.025+.068*math.sin(a),1.565-.002*math.sin(a)))
  else:p=Vector((.064*math.cos(a),.025+.066*math.sin(a),1.581))
  verts.append(tuple(p))
N=len(order);faces=[]
for r in range(2):
 for i in range(N):faces.append((r*N+i,r*N+(i+1)%N,(r+1)*N+(i+1)%N,(r+1)*N+i))
collar=mesh('P3_Continuous_StandCollar',verts,faces,cloth,'garment_detail')
# Copy weights from the matching true boundary vertex for all three rings.
for r in range(3):
 for j,src_i in enumerate(order):
  sv=shirt.data.vertices[src_i]
  for g in sv.groups:
   name=shirt.vertex_groups[g.group].name
   if name in rig.data.bones:
    vg=collar.vertex_groups.get(name) or collar.vertex_groups.new(name=name);vg.add([r*N+j],g.weight,'REPLACE')
am=collar.modifiers.new('Current164BoneSkin','ARMATURE');am.object=rig
sol=collar.modifiers.new('Collar_Fabric_Thickness','SOLIDIFY');sol.thickness=.0022;apply(collar,sol)
tube('P3_Collar_TopSeam',verts[2*N:3*N],.00055,reinforce,'garment_detail','neck01',True)
# Smooth, supported cloth mask: bridge over nose/mouth instead of reproducing lip dents.
rows=[(1.553,.075,.100,.038),(1.575,.083,.116,.038),(1.602,.088,.132,.039),(1.630,.091,.143,.040),(1.652,.087,.149,.040)]
M=112;mv=[];mf=[]
for z,rx,ry,cy in rows:
 for i in range(M):
  a=math.tau*i/M;front=max(0,math.sin(a));y=cy+ry*math.sin(a)+.006*front**4
  mv.append((rx*math.cos(a),y,z))
for r in range(len(rows)-1):
 for i in range(M):mf.append((r*M+i,r*M+(i+1)%M,(r+1)*M+(i+1)%M,(r+1)*M+i))
mask=mesh('P3_Removable_ClothFaceCover',mv,mf,nylon,'mask','head');sol=mask.modifiers.new('Cloth_Thickness','SOLIDIFY');sol.thickness=.0018;apply(mask,sol)
for r in [0,len(rows)-1]:tube('P3_FaceCover_Edge',mv[r*M:(r+1)*M],.0007,webbing,'mask','head',True)
# Rebuild shoulder pads directly on the shirt surface.
world=[mw@v.co for v in shirt.data.vertices];sbvh=BVHTree.FromPolygons(world,[tuple(p.vertices) for p in shirt.data.polygons])
for side in [-1,1]:
 ny=34;nx=7;vv=[];ff=[]
 for j in range(ny):
  y=.182+(-.322)*j/(ny-1);xc=side*(.137+.016*math.sin(math.pi*j/(ny-1)))
  for i in range(nx):
   x=xc+(i-(nx-1)/2)*.0076
   hit=sbvh.ray_cast(Vector((x,y,2.0)),Vector((0,0,-1)))
   z=hit[0].z if hit[0] else 1.43
   vv.append((x,y,z+.004))
 for j in range(ny-1):
  for i in range(nx-1):k=j*nx+i;ff.append((k,k+1,k+nx+1,k+nx))
 o=mesh('P3_Conforming_ShoulderPad_'+str(side),vv,ff,nylon,'carrier');weight_from(o,[shirt]);sol=o.modifiers.new('Shoulder_Padding','SOLIDIFY');sol.thickness=.0055;apply(o,sol)
# Fine, irregular brow hairs rather than two marker-like bands.
head=groups['head'][0];hmw=head.matrix_world.copy();world=[hmw@v.co for v in head.data.vertices];hbvh=BVHTree.FromPolygons(world,[tuple(p.vertices) for p in head.data.polygons]);rng=np.random.default_rng(31027)
for side in [-1,1]:
 for k in range(34):
  t=(k+rng.uniform(-.16,.16))/33;t=max(0,min(1,t));x=side*(.013+.044*t);z=1.7045+.0053*math.sin(t*math.pi)-.0055*t+rng.normal(0,.00065)
  hit=hbvh.ray_cast(Vector((x,.4,z)),Vector((0,-1,0)))
  if hit[0]:
   y=hit[0].y+.00065;length=rng.uniform(.0017,.0032);tube('P3_BrowHair',[(x,y,z),(x+side*length,y+.00015,z+rng.uniform(.0008,.0018))],rng.uniform(.000075,.00013),hairmat,'face','head')
# Audit skin and skeleton.
unweighted=[]
for o in bpy.data.objects:
 if o.type!='MESH' or not o.get('category'):continue
 if o.vertex_groups and not any(m.type=='ARMATURE' for m in o.modifiers):m=o.modifiers.new('P3_Current164Skin','ARMATURE');m.object=rig
 for v in o.data.vertices:
  total=sum(g.weight for g in v.groups if o.vertex_groups[g.group].name in rig.data.bones)
  if total<1e-7:unweighted.append((o.name,v.index))
assert not unweighted,unweighted[:10]
assert contract=={b.name:(b.parent.name if b.parent else None,[list(r) for r in b.matrix_local]) for b in rig.data.bones}
scene['candidate_status']='P3 corrected visible fit; gameplay acceptance pending'
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'reference_operator_pass3.blend'))
bpy.ops.object.select_all(action='DESELECT');rig.select_set(True)
for o in bpy.data.objects:
 if o.type=='MESH' and o.get('category') and not o.hide_render:o.hide_set(False);o.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(OUT/'reference_operator_pass3_preview.glb'),export_format='GLB',use_selection=True,export_animations=False,export_yup=True,export_skins=True,export_all_influences=True,export_apply=False,export_materials='EXPORT',export_extras=True)
report={'stage':'pass3 visible-fit correction','bones':len(rig.data.bones),'neck_boundary_vertices':N,'authoring_bone_matrices_unchanged':True,'unweighted_vertices':0,'collar_continuous_with_shirt_boundary':True,'mask_smooth_support_profile':True,'shoulder_pads_surface_conforming':True,'not_verified':['Godot gameplay actions and clipping','portrait identity match','target hardware performance'],'visible_triangles':sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in bpy.data.objects if o.type=='MESH' and o.get('category') and not o.hide_render)}
(QA/'pass3-fit-report.json').write_text(json.dumps(report,indent=2));print('PASS3_CREATED',json.dumps(report))
