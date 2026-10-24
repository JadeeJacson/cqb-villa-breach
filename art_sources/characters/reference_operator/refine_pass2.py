"""Second actual-mesh refinement. Does not change game or bone contract."""
import bpy, math, json, ast, bmesh, shutil, argparse
import numpy as np
from pathlib import Path
from mathutils import Vector
from mathutils.kdtree import KDTree
from mathutils.bvhtree import BVHTree
import argparse
P=argparse.ArgumentParser();P.add_argument('--output',required=True);A=P.parse_args();R=Path(A.output).resolve(); OUT=R/'output/pass2'; QA=R/'qa/pass2'
bpy.ops.wm.open_mainfile(filepath=str(R/'output/reference_operator.generated.blend'))
scene=bpy.context.scene;rig=next(o for o in bpy.data.objects if o.type=='ARMATURE'); rig.data.pose_position='REST'
contract={b.name:(b.parent.name if b.parent else None, [list(r) for r in b.matrix_local]) for b in rig.data.bones}
ASSETS=[];groups={}
for o in bpy.data.objects:
 if o.type=='MESH' and o.get('category'):ASSETS.append(o);groups.setdefault(o['category'],[]).append(o)
# Reuse audited authoring helpers, not execute the original build.
mod=ast.parse(Path(__file__).with_name('build_reference_character.py').read_text(encoding="utf-8"))
for n in mod.body:
 if isinstance(n,ast.FunctionDef) and n.name in ['tag','apply','mesh','box','sphere','tube','ring','weight_from']:
  exec(compile(ast.Module(body=[n],type_ignores=[]),'helpers','exec'))
mat=bpy.data.materials
cloth=mat['R26_OliveGrey_Ripstop'];reinforce=mat['R26_ReinforcedPanels'];nylon=mat['R26_Charcoal_Cordura'];webbing=mat['R26_Woven_Webbing'];stitch=mat['R26_SeamThread'];polymer=mat['R26_Matte_Polymer'];rubber=mat['R26_Rubber_Soles'];metal=mat['R26_BlackenedMetal'];leather=mat['R26_Leather_Gloves_Boots'];skin=mat['R26_Skin'];hairmat=mat['R26_CroppedHair']
def delete_prefix(prefixes):
 for o in list(bpy.data.objects):
  if any(o.name.startswith(p) for p in prefixes):
   if o in ASSETS:ASSETS.remove(o)
   for items in groups.values():
    if o in items:items.remove(o)
   bpy.data.objects.remove(o,do_unlink=True)
def smooth_sub(o,lev=1):
 bpy.ops.object.select_all(action='DESELECT');bpy.context.view_layer.objects.active=o
 # Smooth BEFORE skin; temporarily remove and recreate skin.
 arms=[(m.name,m.object) for m in o.modifiers if m.type=='ARMATURE']
 for m in list(o.modifiers):
  if m.type=='ARMATURE':o.modifiers.remove(m)
 su=o.modifiers.new('Tailored_Surface_Subdivision','SUBSURF');su.levels=lev;su.subdivision_type='CATMULL_CLARK';apply(o,su)
 for name,arm in arms:m=o.modifiers.new(name,'ARMATURE');m.object=arm
# Seam weld shirt halves into one garment, keep weighted topology at center.
bpy.ops.object.select_all(action='DESELECT')
for o in groups['shirt']:o.hide_set(False);o.select_set(True)
bpy.context.view_layer.objects.active=groups['shirt'][0];bpy.ops.object.join();shirt=bpy.context.object;shirt.name='P2_Continuous_Combat_Shirt'; groups['shirt']=[shirt]
bm=bmesh.new();bm.from_mesh(shirt.data);bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.0013);bm.to_mesh(shirt.data);bm.free()
# Replace rolled jagged perimeter and old collar with neck yoke.
delete_prefix(['Tailored_BoundaryPiping','High_Collar','Collar_Zipper','Padded_ShoulderStrap','Conforming_SleevePocket','Brow_','Optional_Fabric_FaceCover','ChinStrap','Kneepad_Rim'])
print('Neck opening',flush=True)
# Neck opening to a tailored close-neck collar, built directly from boundary edges.
bm=bmesh.new();bm.from_mesh(shirt.data);vs=[];fs=[]
for edge in bm.edges:
 if not edge.is_boundary:continue
 pp=[shirt.matrix_world@v.co for v in edge.verts]
 if min(p.z for p in pp)<1.495 or max(abs(p.x) for p in pp)>.145:continue
 if all(abs(p.x)<.004 for p in pp):continue
 start=len(vs)
 for t in [0,.33,.67,1]:
  for p in pp:
   a=math.atan2(p.y-.025,p.x)
   goal=Vector((.067*math.cos(a),.025+.068*math.sin(a),1.564))
   q=p.lerp(goal,t);q.z+=.004*math.sin(t*math.pi);vs.append(tuple(q))
 for k in range(3):fs.append((start+2*k,start+2*k+1,start+2*k+3,start+2*k+2))
bm.free()
o=mesh('P2_Integrated_NeckYoke',vs,fs,cloth,'garment_detail');weight_from(o,[shirt]);bm=bmesh.new();bm.from_mesh(o.data);bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.0002);bm.to_mesh(o.data);bm.free();m=o.modifiers.new('NeckYoke_Thickness','SOLIDIFY');m.thickness=.0018;apply(o,m)
# Complete close-fitting collar; yoke beneath overlaps safely in neutral pose.
N=96;vs=[];fs=[]
for z,rx,ry in [(1.539,.074,.072),(1.561,.068,.069),(1.580,.065,.066)]:
 for i in range(N):
  a=math.tau*i/N;vs.append((rx*math.cos(a),.025+ry*math.sin(a),z+.001*math.cos(3*a)))
for k in range(2):
 for i in range(N):fs.append((k*N+i,k*N+(i+1)%N,(k+1)*N+(i+1)%N,(k+1)*N+i))
o=mesh('P2_Stand_Collar',vs,fs,cloth,'garment_detail');weight_from(o,[shirt]);m=o.modifiers.new('Collar_Fabric','SOLIDIFY');m.thickness=.002;apply(o,m)
tube('P2_Collar_TopSeam',vs[-N:],.00065,reinforce,'garment_detail','neck01',True)
for x in [-.003,.003]:tube('P2_ZipTape',[(x,.106,1.485),(x,.099,1.54),(x,.094,1.576)],.0015,reinforce,'garment_detail','neck01')
box('P2_ZipperPull',(0,.100,1.567),(.007,.004,.014),metal,'garment_detail','neck01',.0015)
print('Subdivision smooths',flush=True)
# Subdivision smooths faceted garment edges without altering the armature.
for o in [shirt]+groups['pants']+groups['head']:
 smooth_sub(o)
# Smooth the new yoke, then recreate shoulder ribbons along a curved padded path.
def catmull(points,steps=8):
 ps=[Vector(points[0])]+[Vector(p) for p in points]+[Vector(points[-1])]; out=[]
 for k in range(1,len(ps)-2):
  a,b,c,d=ps[k-1:k+3]
  for t in np.linspace(0,1,steps,endpoint=False):out.append(.5*((2*b)+(-a+c)*t+(2*a-5*b+4*c-d)*t*t+(-a+3*b-3*c+d)*t*t*t))
 out.append(Vector(points[-1]));return out
for side in [-1,1]:
 pts=catmull([(side*.132,.181,1.425),(side*.150,.116,1.480),(side*.158,.038,1.526),(side*.153,-.042,1.505),(side*.130,-.136,1.424)])
 vv=[]
 for p in pts:vv.extend([tuple(p+Vector((-.023,0,0))),tuple(p+Vector((.023,0,0)))])
 ff=[(2*i,2*i+1,2*i+3,2*i+2) for i in range(len(pts)-1)]
 o=mesh('P2_Padded_ShoulderStrap_'+str(side),vv,ff,nylon,'carrier');weight_from(o,[shirt]);m=o.modifiers.new('Padding','SOLIDIFY');m.thickness=.007;apply(o,m)
 for sgn in [-1,1]:
  o=tube('P2_Strap_EdgeSeam',[tuple(p+Vector((sgn*.019,0,.001))) for p in pts],.00065,webbing,'carrier');weight_from(o,[shirt])
print('Natural cloth',flush=True)
# Natural cloth fold definition on continuous subdivided garments, concentrated at flex points.
for kind in ['shirt','pants']:
 for o in groups[kind]:
  inv=o.matrix_world.inverted();nm=o.matrix_world.to_3x3().inverted().transposed()
  normals=[(nm@v.normal).normalized() for v in o.data.vertices]
  mw=o.matrix_world.copy()
  for v,n in zip(o.data.vertices,normals):
   p=mw@v.co;x,y,z=p
   if kind=='shirt':
    a=abs(x); elbow=math.exp(-((a-.37)/.065)**2)*math.exp(-((z-1.29)/.12)**2)
    cuff=math.exp(-((a-.49)/.055)**2);waist=math.exp(-((z-1.075)/.075)**2)*math.exp(-(x/.18)**4)
    d=.0033*elbow*math.sin(115*z+40*a+10*y)+.0020*cuff*math.sin(135*z+48*a)+.0022*waist*math.sin(z*110+x*18)
   else:
    knee=math.exp(-((z-.57)/.10)**2);ankle=math.exp(-((z-.27)/.065)**2);hip=math.exp(-((z-.87)/.09)**2)
    d=.0031*knee*math.sin(z*105+abs(x)*35+8*y)+.0030*ankle*math.sin(z*125+abs(x)*40)+.0018*hip*math.sin(z*75+abs(x)*23)
   v.co=inv@(p+n*d)
  o.data.update()
print('Conforming shoulder',flush=True)
# Conforming shoulder patch and sleeve pocket, evaluate actual continuous surface.
shirt.data.calc_loop_triangles(); worldvs=[shirt.matrix_world@v.co for v in shirt.data.vertices];bvh=BVHTree.FromPolygons(worldvs,[tuple(p.vertices) for p in shirt.data.polygons])
def fronty(x,z):
 hit=bvh.ray_cast(Vector((x,.6,z)),Vector((0,-1,0)));return hit[0].y if hit[0] else None
for side in [-1,1]:
 vv=[];ff=[];nx=12;nz=16
 for j in range(nz):
  z=1.345+(1.442-1.345)*j/(nz-1)
  for i in range(nx):
   x=side*(.250+.073*i/(nx-1));y=fronty(x,z);vv.append((x,(y if y is not None else .06)+.003,z))
 for j in range(nz-1):
  for i in range(nx-1):k=j*nx+i;ff.append((k,k+1,k+nx+1,k+nx))
 o=mesh('P2_Sleeve_Pocket_'+str(side),vv,ff,reinforce,'garment_detail');weight_from(o,[shirt]);m=o.modifiers.new('Pocket_Fabric','SOLIDIFY');m.thickness=.0018;apply(o,m)
 # stitch verticals follow sleeve surface
 for xx in [.253,.320]:
  pts=[]
  for z in np.linspace(1.349,1.438,36):
   y=fronty(side*xx,z)
   if y is not None:pts.append((side*xx,y+.005,z))
  if len(pts)>1:o=tube('P2_Sleeve_Stitch',pts,.00045,stitch,'garment_detail');weight_from(o,[shirt])
# Correct kneepad rim and fasteners to shell surface; preserve existing rigid binding.
delete_prefix(['Pad_Rivet'])
for side,label in [(-1,'L'),(1,'R')]:
 x=side*.155;z=.515
 tube('P2_Knee_RubberEdge_'+label,[(x+.066*math.cos(a),.132,z+.088*math.sin(a)) for a in np.linspace(0,math.tau,97)],.0032,rubber,'kneepads','lowerleg01.'+label,True)
 for dx,dz in [(-.038,-.036),(.038,-.036),(-.038,.036),(.038,.036),(0,.062)]:
  f2=(dx/.065)**2+(dz/.087)**2;y=.133+.030*(1-f2)+.003
  sphere('P2_Knee_Fastener',(x+dx,y,z+dz),(.0038,.002,.0038),metal,'kneepads','lowerleg01.'+label,20,10)
print('Tone materials',flush=True)
# Tone materials closer to charcoal/olive reference and add physically subtle weave.
for material in [cloth,reinforce,nylon,webbing,leather]:
 bs=material.node_tree.nodes.get('Principled BSDF');bs.inputs['Specular IOR Level'].default_value=.24
 if material in [cloth,reinforce,nylon,webbing]:bs.inputs['Sheen Weight'].default_value=.16;bs.inputs['Sheen Roughness'].default_value=.8
 for n in material.node_tree.nodes:
  if n.type=='BUMP':n.inputs['Strength'].default_value=.22;n.inputs['Distance'].default_value=.0003
# More neutral lips, no painted lipstick.
bs=mat['R26_Lips'].node_tree.nodes.get('Principled BSDF');bs.inputs['Base Color'].default_value=(.265,.137,.105,1);bs.inputs['Roughness'].default_value=.6
# Open source eyelids a little around actual eye bones. Bone transforms stay untouched.
head=groups['head'][0];inv=head.matrix_world.inverted()
for v in head.data.vertices:
 p=head.matrix_world@v.co
 for xc in [-.0316114,.0316114]:
  dx=p.x-xc;dz=p.z-1.68235
  if abs(dx)<.024 and abs(dz)<.019 and p.y>.125:
   fall=math.exp(-((dx/.021)**4+(dz/.014)**4));p.z+=dz*.25*fall
 v.co=inv@p
head.data.update()
print('UV-baked skin',flush=True)
# UV-baked skin color from actual surface coordinates, including restrained beard/cheek variation.
N=1024; pixels=np.ones((N,N,4),dtype=np.float32);pixels[:,:,:3]=(.30,.18,.123)
head.data.calc_loop_triangles();uv=head.data.uv_layers.active.data
rng=np.random.default_rng(6231)
for tr in head.data.loop_triangles:
 if head.data.polygons[tr.polygon_index].material_index!=0:continue
 u=np.array([tuple(uv[i].uv) for i in tr.loops])* (N-1);p=np.array([tuple(head.matrix_world@head.data.vertices[i].co) for i in tr.vertices])
 lo=np.maximum(0,np.floor(u.min(axis=0)).astype(int));hi=np.minimum(N-1,np.ceil(u.max(axis=0)).astype(int))
 if (hi<lo).any():continue
 yy,xx=np.mgrid[lo[1]:hi[1]+1,lo[0]:hi[0]+1];den=(u[1,1]-u[2,1])*(u[0,0]-u[2,0])+(u[2,0]-u[1,0])*(u[0,1]-u[2,1])
 if abs(den)<1e-10:continue
 a=((u[1,1]-u[2,1])*(xx-u[2,0])+(u[2,0]-u[1,0])*(yy-u[2,1]))/den;b=((u[2,1]-u[0,1])*(xx-u[2,0])+(u[0,0]-u[2,0])*(yy-u[2,1]))/den;c=1-a-b;inside=(a>=-.015)&(b>=-.015)&(c>=-.015)
 pos=a[...,None]*p[0]+b[...,None]*p[1]+c[...,None]*p[2];x,y,z=pos[...,0],pos[...,1],pos[...,2]
 noise=rng.normal(0,.013,xx.shape);blush=np.exp(-((abs(x)-.06)/.026)**2-((z-1.654)/.026)**2)*np.clip((y-.07)*15,0,1)
 beard=np.exp(-((z-1.603)/.037)**4)*np.clip((y-.08)*20,0,1)*np.clip((abs(x)-.018)*30+.4,0,1)
 col=np.zeros((*xx.shape,3),dtype=np.float32);col[:]=(.31,.189,.132);col*=1+noise[...,None];col+=blush[...,None]*np.array([.017,-.005,-.004]);col*=1-.12*beard[...,None]
 dots=(rng.random(xx.shape)<.10)*beard;col*=1-.30*dots[...,None]
 dest=pixels[lo[1]:hi[1]+1,lo[0]:hi[0]+1,:3];dest[inside]=col[inside]
# Linear -> sRGB image values.
pixels[:,:,:3]=np.where(pixels[:,:,:3]<=.0031308,12.92*pixels[:,:,:3],1.055*np.maximum(pixels[:,:,:3],0)**(1/2.4)-.055)
im=bpy.data.images.new('P2_Skin_BaseColor_Baked',width=N,height=N);im.pixels.foreach_set(pixels.ravel());im.pack();nodes=skin.node_tree.nodes;bs=nodes.get('Principled BSDF');tex=nodes.new('ShaderNodeTexImage');tex.image=im;skin.node_tree.links.new(tex.outputs['Color'],bs.inputs['Base Color']);bs.inputs['Roughness'].default_value=.53
print('Actual eyebrow',flush=True)
# Actual eyebrow surface placement raycasts to head instead of floating coordinate guesses.
world=[head.matrix_world@v.co for v in head.data.vertices];hbvh=BVHTree.FromPolygons(world,[tuple(p.vertices) for p in head.data.polygons])
for side in [-1,1]:
 for k in range(65):
  t=k/64;x=side*(.013+.043*t);z=1.705+.0045*math.sin(t*math.pi)-.006*t
  hit=hbvh.ray_cast(Vector((x,.4,z)),Vector((0,-1,0)))
  if hit[0]:
   y=hit[0].y+.0008;tube('P2_Brow_Hair',[(x,y,z-.001),(x+side*.002,y+.0002,z+.0016)],.00027,hairmat,'face','head')
print('Ref-like removable',flush=True)
# Ref-like removable face covering, sculpted nose bridge, chin wrap, and edge seams.
vs=[];fs=[];N=96;rows=18
for j in range(rows+1):
 t=j/rows
 for i in range(N):
  a=math.tau*i/N;front=max(0,math.sin(a));xc=math.cos(a)
  top=1.636+.023*front**10;bot=1.553+.006*front
  z=bot*(1-t)+top*t;rx=.076+.018*math.sin(t*math.pi*.7);ry=.070+.025*math.sin(t*math.pi*.75)
  y=.045+ry*math.sin(a)+front**7*(.012+.025*t)
  vs.append((rx*xc,y,z))
for j in range(rows):
 for i in range(N):k=j*N+i;fs.append((k,j*N+(i+1)%N,(j+1)*N+(i+1)%N,k+N))
o=mesh('P2_Removable_Fabric_FaceCover',vs,fs,nylon,'mask','head');m=o.modifiers.new('FaceCover_Thickness','SOLIDIFY');m.thickness=.0018;apply(o,m)
for row in [0,rows]:tube('P2_FaceCover_Edge',vs[row*N:(row+1)*N],.00085,webbing,'mask','head',True)
# Fitted flat helmet retention ribbons, not floating round rods.
for side in [-1,1]:
 paths=[[(side*.096,.120,1.715),(side*.092,.115,1.657),(side*.076,.116,1.594),(side*.042,.115,1.565)],[(side*.107,-.012,1.718),(side*.099,.015,1.641),(side*.076,.080,1.589),(side*.042,.115,1.565)]]
 for pi,path in enumerate(paths):
  pts=catmull(path,10);vv=[]
  for p in pts:vv.extend([tuple(p+Vector((-.0035,0,0))),tuple(p+Vector((.0035,0,0)))])
  ff=[(2*i,2*i+1,2*i+3,2*i+2) for i in range(len(pts)-1)];o=mesh('P2_Helmet_Retention',vv,ff,webbing,'helmet','head');m=o.modifiers.new('Strap_Thickness','SOLIDIFY');m.thickness=.0015;apply(o,m)
box('P2_Chin_Buckle',(.042,.119,1.568),(.018,.007,.014),polymer,'helmet','head',.002)
print('Correct all surviving',flush=True)
# Correct all surviving skin modifiers, normalize and audit every visible vertex.
missing=[];normalized=0;unweighted=[]
for o in bpy.data.objects:
 if o.type!='MESH' or not o.get('category'):continue
 if o.vertex_groups and not any(m.type=='ARMATURE' for m in o.modifiers):m=o.modifiers.new('P2_Preserved164Skin','ARMATURE');m.object=rig;missing.append(o.name)
 for v in o.data.vertices:
  valid=[g for g in v.groups if o.vertex_groups[g.group].name in rig.data.bones];total=sum(g.weight for g in valid)
  if total<1e-7:unweighted.append((o.name,v.index))
  elif abs(total-1)>1e-6:
   for g in valid:o.vertex_groups[g.group].add([v.index],g.weight/total,'REPLACE')
   normalized+=1
assert not unweighted,unweighted[:10]
assert contract=={b.name:(b.parent.name if b.parent else None,[list(r) for r in b.matrix_local]) for b in rig.data.bones}
scene['candidate_status']='P2 visual refinement; exact unchanged authoring skeleton; gameplay acceptance pending'
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'reference_operator_pass2.blend'))
bpy.ops.object.select_all(action='DESELECT');rig.select_set(True)
for o in bpy.data.objects:
 if o.type=='MESH' and o.get('category') and not o.hide_render:o.hide_set(False);o.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(OUT/'reference_operator_preview.glb'),export_format='GLB',use_selection=True,export_animations=False,export_yup=True,export_skins=True,export_all_influences=True,export_apply=False,export_materials='EXPORT',export_extras=True)
report={'stage':'pass2 actual mesh refinement, NOT final reference likeness','bones':len(rig.data.bones),'authoring_bone_matrices_unchanged':True,'unweighted_vertices':len(unweighted),'normalized_vertices':normalized,'restored_skin_modifiers':missing,'mask_removable':True,'not_verified':['Godot animation and clipping','reference portrait likeness','target hardware performance'],'visible_triangles':sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in bpy.data.objects if o.type=='MESH' and o.get('category') and not o.hide_render)}
(QA/'refinement-report.json').write_text(json.dumps(report,indent=2));print('PASS2_CREATED',json.dumps(report))