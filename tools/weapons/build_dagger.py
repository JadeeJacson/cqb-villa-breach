#!/usr/bin/env python3
"""Original stylised FPS prop, meters, +Y blade. No external assets/textures.
Deterministic self-contained glTF; flat bevel normals, grip panels/rivets/ribs.
"""
import base64, json, math, struct, hashlib
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
buf=bytearray();views=[];acc=[];meshes=[];nodes=[];triangles=0
materials=[('DLC blade',[.115,.15,.18,1],.8,.28),('Honed edge',[.58,.67,.73,1],.85,.22),('Satin steel',[.24,.29,.32,1],.8,.34),('G10 olive',[.19,.23,.16,1],.05,.83),('Black grip',[.035,.045,.04,1],.0,.92),('Fastener',[.34,.38,.36,1],.75,.3)]
def accessor(data,kind,n,component=5126):
 while len(buf)%4:buf.append(0)
 start=len(buf);fmt='f' if component==5126 else 'I';flat=[a for row in data for a in row] if kind!='SCALAR' else data
 buf.extend(struct.pack('<'+fmt*len(flat),*flat));v=len(views);views.append({'buffer':0,'byteOffset':start,'byteLength':len(buf)-start})
 a={'bufferView':v,'componentType':component,'count':len(data),'type':kind}
 if kind=='VEC3':a.update(min=[min(x[k] for x in data) for k in range(3)],max=[max(x[k] for x in data) for k in range(3)])
 acc.append(a);return len(acc)-1
def mesh(name,verts,faces,mat):
 global triangles
 ps=[];ns=[]
 for face in faces:
  for j in range(1,len(face)-1):
   a,b,c=[verts[i] for i in (face[0],face[j],face[j+1])];u=[b[k]-a[k] for k in range(3)];v=[c[k]-a[k] for k in range(3)]
   n=[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]];l=math.sqrt(sum(x*x for x in n))
   if l<1e-12:continue
   ps.extend([a,b,c]);ns.extend([[x/l for x in n]]*3);triangles+=1
 mi=len(meshes);meshes.append({'name':name,'primitives':[{'attributes':{'POSITION':accessor(ps,'VEC3',3),'NORMAL':accessor(ns,'VEC3',3)},'material':mat}]});nodes.append({'name':name,'mesh':mi})
def rings(name,rows,mat):
 v=[p for row in rows for p in row];n=len(rows[0]);f=[]
 for j in range(len(rows)-1):
  for k in range(n):f.append([j*n+k,j*n+(k+1)%n,(j+1)*n+(k+1)%n,(j+1)*n+k])
 f.extend([list(reversed(range(n))),list(range((len(rows)-1)*n,len(rows)*n))]);mesh(name,v,f,mat)
def box(name,c,s,mat):
 v=[[c[0]+x*s[0]/2,c[1]+y*s[1]/2,c[2]+z*s[2]/2] for x,y,z in [(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]]
 mesh(name,v,[[0,3,2,1],[4,5,6,7],[0,1,5,4],[3,7,6,2],[0,4,7,3],[1,2,6,5]],mat)
def oval(y,rx,rz,n=12):return [(math.cos(k*math.tau/n)*rx,y,math.sin(k*math.tau/n)*rz) for k in range(n)]
# Broad central ridge and separate bevel strips, closed tip.
sections=[(.057,.014,.0036),(.075,.016,.0036),(.197,.012,.0030),(.237,.0003,.0003)]
for sign in [1,-1]:
 for wing in [-1,1]:
  v=[]
  for y,w,t in sections:v.extend([(0,y,sign*t),(wing*w*.62,y,sign*t*.77),(wing*w,y,sign*.0003)])
  for strip in [0,1]:
   f=[]
   for j in range(len(sections)-1):
    q=[j*3+strip,j*3+strip+1,(j+1)*3+strip+1,(j+1)*3+strip]
    if wing*sign<0:q.reverse()
    f.append(q)
   mesh('Blade_%s_%s_%s'%(sign,wing,strip),v,f,0 if strip==0 else 1)
box('Ricasso',(0,.056,0),(.025,.016,.006),2)
rings('Guard',[oval(y,rx,rz) for y,rx,rz in [(.043,.028,.011),(.047,.031,.012),(.053,.028,.011)]],2)
rings('Handle_Core',[oval(y,rx,rz) for y,rx,rz in [(-.088,.014,.012),(-.075,.016,.013),(.023,.015,.012),(.044,.014,.011)]],4)
# Flared grip scales and inset fasteners, both sides of broad face.
for side in [-1,1]:
 box('G10_Scale_%s'%side,(0,-.025,side*.011),(.023,.112,.004),3)
 for j in range(12):box('Grip_Rib_%s_%s'%(side,j),(0,-.074+j*.008,side*.0135),(.022,.0018,.001),4)
 for j,y in enumerate([-.063,.013]):
  # low-poly button + recessed slot; decoration, not mechanical internals.
  box('Rivet_%s_%s'%(side,j),(0,y,side*.014),(.006,.006,.0017),5)
  box('Rivet_Slot_%s_%s'%(side,j),(0,y,side*.015),(.0038,.0008,.0003),4)
rings('Pommel',[oval(y,rx,rz) for y,rx,rz in [(-.094,.015,.013),(-.089,.018,.014),(-.082,.016,.013)]],2)
mesh_count=len(meshes)
nodes.extend([{'name':'WPN_Grip_R','translation':[.022,-.020,.0]},{'name':'WPN_BladeTip','translation':[0,.237,0]},{'name':'WPN_BladeBase','translation':[0,.06,0]}])
doc={'asset':{'version':'2.0','generator':'CQB original dagger builder v1'},'scene':0,'scenes':[{'nodes':list(range(len(nodes)))}],'nodes':nodes,'meshes':meshes,'materials':[{'name':n,'pbrMetallicRoughness':{'baseColorFactor':c,'metallicFactor':m,'roughnessFactor':rough},'doubleSided':False} for n,c,m,rough in materials],'bufferViews':views,'accessors':acc,'buffers':[{'byteLength':len(buf),'uri':'data:application/octet-stream;base64,'+base64.b64encode(buf).decode()}]}
out=ROOT/'assets/fps/knife';out.mkdir(parents=True,exist_ok=True);p=out/'dagger.gltf';p.write_text(json.dumps(doc,separators=(',',':'))+'\n')
(out/'build_manifest.json').write_text(json.dumps({'original_asset':True,'generator':'tools/weapons/build_dagger.py','mesh_count':mesh_count,'triangles':triangles,'materials':len(materials),'height_m':.331,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()},indent=2)+'\n')
print('dagger:',mesh_count,'meshes',triangles,'triangles')
