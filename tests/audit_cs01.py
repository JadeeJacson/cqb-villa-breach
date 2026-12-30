"""Read genuine glTF buffers and verify geometry, transforms and semantic ownership."""
import json,base64,struct,math,pathlib,hashlib
import numpy as np
ROOT=pathlib.Path(__file__).resolve().parents[1];F=ROOT/'assets/models/weapons/realism_v1/cs01';report={};allnames=[];tris=0
for part in ('core','foreend','furniture','magazine','optic'):
 p=F/(part+'.gltf');d=json.loads(p.read_text(encoding="utf-8"));buffers=[base64.b64decode(b['uri'].split(',',1)[1]) for b in d['buffers']]
 assert all(len(b)==x['byteLength'] for b,x in zip(buffers,d['buffers'])),part
 def acc(k):
  a=d['accessors'][k];v=d['bufferViews'][a['bufferView']];dtype={5126:'<f4',5125:'<u4',5123:'<u2',5121:'u1'}[a['componentType']];n={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']];stride=v.get('byteStride',np.dtype(dtype).itemsize*n)
  return np.ndarray((a['count'],n),dtype=dtype,buffer=buffers[v['buffer']],offset=v.get('byteOffset',0)+a.get('byteOffset',0),strides=(stride,np.dtype(dtype).itemsize))
 for v in d['bufferViews']:assert v.get('byteOffset',0)+v['byteLength']<=len(buffers[v['buffer']])
 tri=0;vertices=0;minarea=1
 for mesh in d['meshes']:
  for pr in mesh['primitives']:
   assert pr.get('mode',4)==4
   pos=acc(pr['attributes']['POSITION']).astype(np.float64);uv=acc(pr['attributes']['TEXCOORD_0']);normal=acc(pr['attributes']['NORMAL']);idx=acc(pr['indices']).reshape(-1)
   assert np.isfinite(pos).all() and np.isfinite(uv).all() and np.isfinite(normal).all()
   assert len(uv)==len(pos)==len(normal) and len(idx)%3==0 and idx.max()<len(pos)
   assert (np.linalg.norm(normal,axis=1)>.9).all()
   xyz=pos[idx.reshape(-1,3)];areas=np.linalg.norm(np.cross(xyz[:,1]-xyz[:,0],xyz[:,2]-xyz[:,0]),axis=1)/2
   assert (areas>1e-12).all(),(part,mesh['name'],float(areas.min()))
   minarea=min(minarea,float(areas.min()));tri+=len(idx)//3;vertices+=len(pos)
 for im in d.get('images',[]):assert im['uri'].startswith('data:image/png;base64,')
 names=[n.get('name','') for n in d['nodes']];semantic=[n for n in names if n.startswith('WPN_')];allnames+=semantic
 if part!='core':assert not semantic,(part,semantic)
 else:
  index={n.get('name'):i for i,n in enumerate(d['nodes'])};parents={c:i for i,n in enumerate(d['nodes']) for c in n.get('children',[])}
  for name in ('WPN_Body','WPN_Realistic_CS01'):
   n=d['nodes'][index[name]];assert n.get('translation',[0,0,0])==[0,0,0] and n.get('scale',[1,1,1])==[1,1,1]
  c=json.loads((F/'interface.json').read_text(encoding="utf-8"))
  for name,v in c['anchors'].items():
   n=d['nodes'][index[name]];assert d['nodes'][parents[index[name]]]['name']==v['parent'];assert np.allclose(n.get('translation',[0,0,0]),v['position'],atol=1e-7)
 report[part]={'triangles':tri,'export_vertices':vertices,'meshes':len(d['meshes']),'min_triangle_area_m2':minarea,'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()};tris+=tri
assert len(allnames)==len(set(allnames)),'duplicate semantic node'
assert tris==json.loads((F/'interface.json').read_text(encoding="utf-8"))['triangles']
result={'status':'pass','triangles':tris,'unique_semantic_nodes':len(allnames),'modules':report,'scope':'all exported primitives checked; no gameplay acceptance'}
qa=ROOT/'docs/qa/weapon-cs01-2026-10-23';qa.mkdir(parents=True,exist_ok=True);(qa/'static-audit.json').write_text(json.dumps(result,indent=2)+'\n')
print('CS01_STATIC_PASS',tris,'triangles;',len(allnames),'unique semantic nodes; every primitive finite/indexed/UV/normal/nondegenerate')
