"""Static glTF/interface QA; not a replacement for Godot or visual QA."""
import json,base64,struct,math,pathlib,hashlib
import numpy as np
P=pathlib.Path(__file__).resolve().parents[3]/'assets/models/weapons/realism_v1/ar';report={};allnames=[];tri_total=0
meta=json.loads((P/'interface.json').read_text(encoding="utf-8"));core=None;frames={};world_points={'body':[],'magazine_seated':[]}
for part in ['core','foreend','furniture','magazine','optic']:
 path=P/(part+'.gltf');d=json.loads(path.read_text(encoding="utf-8"));assert d['asset']['version']=='2.0'
 buffers=[base64.b64decode(b['uri'].split(',',1)[1],validate=True) for b in d['buffers']]
 for b,raw in zip(d['buffers'],buffers):assert b['byteLength']==len(raw)
 for im in d.get('images',[]):assert base64.b64decode(im['uri'].split(',',1)[1],validate=True).startswith(b'\x89PNG')
 for v in d['bufferViews']:assert v.get('byteOffset',0)+v['byteLength']<=len(buffers[v['buffer']])
 def acc(i):
  a=d['accessors'][i];v=d['bufferViews'][a['bufferView']];n={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']];fmt={5126:'f',5125:'I',5123:'H',5121:'B'}[a['componentType']];size=struct.calcsize('<'+fmt*n);step=v.get('byteStride',size);offset=v.get('byteOffset',0)+a.get('byteOffset',0);raw=buffers[v['buffer']]
  assert a['count']==0 or a.get('byteOffset',0)+(a['count']-1)*step+size<=v['byteLength']
  return [struct.unpack_from('<'+fmt*n,raw,offset+j*step) for j in range(a['count'])]
 for ai in range(len(d['accessors'])):
  rows=acc(ai);assert all(math.isfinite(x) for row in rows for x in row)
  a=d['accessors'][ai]
  if a['componentType']==5126 and 'min' in a:
   assert all(abs(min(v[k] for v in rows)-a['min'][k])<1e-6 and abs(max(v[k] for v in rows)-a['max'][k])<1e-6 for k in range(len(rows[0])))
 for mesh in d['meshes']:
  for pr in mesh['primitives']:
   if 'NORMAL' in pr['attributes']:
    assert all(abs(sum(x*x for x in n)-1)<1e-4 for n in acc(pr['attributes']['NORMAL']))
 seen=set()
 def visit(i):
  assert i not in seen,'Cycle or multiple-parent node';seen.add(i)
  for ch in d['nodes'][i].get('children',[]):visit(ch)
 for i in d['scenes'][0]['nodes']:visit(i)
 assert len(seen)==len(d['nodes']),'Orphan nodes'
 def transform(n):
  if 'matrix' in n:return np.array(n['matrix']).reshape(4,4).T
  x,y,z,w=n.get('rotation',[0,0,0,1]);R=np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
  M=np.eye(4);M[:3,:3]=R@np.diag(n.get('scale',[1,1,1]));M[:3,3]=n.get('translation',[0,0,0]);return M
 def world(i,parent):
  n=d['nodes'][i];M=parent@transform(n)
  if part=='core':frames[n['name']]=M
  if 'mesh' in n:
   key='magazine_seated' if part=='magazine' else 'body'
   for pr in d['meshes'][n['mesh']]['primitives']:
    for v in acc(pr['attributes']['POSITION']):world_points[key].append((M@np.array([*v,1]))[:3])
  for ch in n.get('children',[]):world(ch,M)
 module_frame=np.eye(4) if part=='core' else frames['ART_'+part]
 for i in d['scenes'][0]['nodes']:world(i,module_frame)
 tris=0
 for m in d['meshes']:
  for pr in m['primitives']:
   assert pr.get('mode',4)==4;vs=acc(pr['attributes']['POSITION']);ii=[x[0] for x in acc(pr['indices'])];assert len(ii)%3==0
   assert all(math.isfinite(c) for v in vs for c in v)
   for j in range(0,len(ii),3):
    a,b,c=[vs[ii[j+k]] for k in range(3)];u=[b[k]-a[k] for k in range(3)];v=[c[k]-a[k] for k in range(3)];cross=[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]];assert sum(x*x for x in cross)>1e-24,(part,m.get('name'),j)
   tris+=len(ii)//3
 names=[n.get('name','') for n in d['nodes']];allnames+=names
 if part=='core':core=d
 else:assert not any(n.startswith(('WPN_','ART_')) for n in names),'Semantic hierarchy duplicated in module'
 tri_total+=tris;report[part]={'meshes':len(d['meshes']),'triangles':tris,'bytes':path.stat().st_size,'sha256':hashlib.sha256(path.read_bytes()).hexdigest()}
for key,points in world_points.items():
 lo=np.min(points,axis=0);hi=np.max(points,axis=0);src=meta['source_bounds'][key];sl=src['min'];sh=src['max'];assert np.allclose(lo,[sl[0],sl[2],-sh[1]],atol=1e-6) and np.allclose(hi,[sh[0],sh[2],-sl[1]],atol=1e-6),(key,lo,hi)
 report[key+'_assembled_bounds']={'min':lo.tolist(),'max':hi.tolist()}
assert len(allnames)==len(set(allnames)),'Duplicate node names'
nodes={n['name']:n for n in core['nodes']};parents={core['nodes'][c]['name']:n['name'] for n in core['nodes'] for c in n.get('children',[])}
for name in ['WPN_Bolt','WPN_ChargeHandle','WPN_Selector','WPN_OpticSocket','WPN_EjectionPort'] :assert name in nodes
for name,row in meta['anchors'].items():
 n=nodes[name];assert parents[name]==row['parent'];assert all(abs(a-b)<1e-6 for a,b in zip(n.get('translation',[0,0,0]),row['position']));assert n.get('rotation',[0,0,0,1])==[0,0,0,1]
assert parents['WPN_Body']==parents['WPN_Magazine'];assert all(abs(a-b)<1e-6 for a,b in zip(nodes['WPN_Magazine']['translation'],meta['magazine_installed']))
assert tri_total==meta['triangles'];assert sum(v['meshes'] for v in report.values() if 'meshes' in v)==meta['mesh_count']
# Rail and mechanical-sight geometry must survive optic removal.
for part,prefixes in [('core',['ReceiverRail','RearSight']),('foreend',['HandguardTopRail','SideRail','BottomRail','FrontSight'])]:
 d=json.loads((P/(part+'.gltf')).read_text(encoding="utf-8"));names=[n['name'] for n in d['nodes']]
 for prefix in prefixes:assert any(n.startswith(prefix) for n in names)
assert meta['effects']['ejection_local_direction']==[1,0,0]
assert set(meta['attachment_slots']['optic']['compatible'])=={'none','embedded','sq01_frameless','sq02_thinframe'}
report['total_triangles']=tri_total;report['result']='PASS: static checks only';(pathlib.Path(__file__).resolve().parent/'static-qa.json').write_text(json.dumps(report,indent=2)+'\n')
print(json.dumps(report,indent=2))
