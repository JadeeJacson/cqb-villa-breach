"""Reusable external-game-art primitives. Extracted from the project's existing builder.
No firearm internals or fabrication geometry. Blender-only authoring utilities.
AR/AK builders are intentionally not migrated in this isolated candidate change.
"""
import bpy,bmesh,math,json,pathlib,base64,random,sys,struct,copy
from mathutils import Vector

def initialize(family, project_root):
 global FAMILY,ROOT,SRC,OUT,DEST,mats,objects,root,body,mag,groups,active
 assert bpy.app.version[:3]==(4,5,4)
 FAMILY=family;ROOT=pathlib.Path(project_root);SRC=ROOT/'art_sources/weapons/realism_v1';OUT=ROOT/'assets/models/weapons/realism_v1';DEST=OUT/FAMILY
 DEST.mkdir(parents=True,exist_ok=True);(SRC/'source').mkdir(parents=True,exist_ok=True)
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 bpy.context.scene.unit_settings.system='METRIC';bpy.context.scene.unit_settings.scale_length=1
 mats={};objects=[]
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
 root=empty('WPN_Realistic_'+FAMILY.upper());body=empty('WPN_Body',root);mag=empty('WPN_Magazine',root,(0,.110,-.040))
 groups={n:empty('ART_'+n,body if n!='magazine' else mag) for n in ('receiver','foreend','furniture','magazine','optic')}
 active='receiver'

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

def empty(name,parent=None,pos=(0,0,0)):
 o=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(o);o.parent=parent;o.location=pos;o.empty_display_type='ARROWS';o.empty_display_size=.03;return o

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
