"""Static asset/schema checks, distinct from engine/locomotion/render QA."""
from pathlib import Path
import json,hashlib,base64,struct,math
R=Path(__file__).resolve().parents[2];A=R/'assets/environment/villa_rooms/batch1'
s=json.loads((R/'data/levels/villa_rooms/batch1.json').read_text(encoding="utf-8"));m=json.loads((A/'manifest.json').read_text(encoding="utf-8"))
assert m['baseline']==s['baseline']=='8084d8e6596fd15f93524d29eb1a5b8cf2bcfea6'
assert m['spec_sha256']==hashlib.sha256((R/'data/levels/villa_rooms/batch1.json').read_bytes()).hexdigest()
assert m['generator_sha256']==hashlib.sha256((R/'tools/art/villa_rooms/build_batch1.py').read_bytes()).hexdigest()
assert len({r['id'] for r in s['collisions']})==len(s['collisions'])
assert s['door']['width']==1.2 and s['door']['gap']==.018
assert s['door']['hinge']==[4.6,3.4,-5]
for r in s['geometry']+s['collisions']:
 assert all(math.isfinite(v) for v in r['center']+r['size']) and min(r['size'])>0
# Architectural meshes and collision contract share dimensions, not vertex colliders.
byid={r['id']:r for r in s['collisions']}
for r in s['geometry']:
 assert r['center']==byid[r['id']]['center'] and r['size']==byid[r['id']]['size']
report={'scope':'Static only; does not establish actual traversal, appearance or hardware performance.','assets':[],'geometry_modules':0,'catalogs':0,'images_embedded':0,'triangles':0,'simple_colliders':len(s['collisions'])+1}
for entry in m['assets']:
 p=A/entry['file'];raw=p.read_bytes();assert hashlib.sha256(raw).hexdigest()==entry['sha256'];d=json.loads(raw)
 assert d['asset']['version']=='2.0'
 buffers=[]
 for b in d['buffers']:
  assert b['uri'].startswith('data:application/octet-stream;base64,')
  data=base64.b64decode(b['uri'].split(',',1)[1],validate=True);assert len(data)==b['byteLength'];buffers.append(data)
 arrays=[];sizes={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16};types={5121:'B',5123:'H',5125:'I',5126:'f'}
 for ac in d['accessors']:
  v=d['bufferViews'][ac['bufferView']];fmt='<'+types[ac['componentType']]*sizes[ac['type']];stride=v.get('byteStride',struct.calcsize(fmt));start=v.get('byteOffset',0)+ac.get('byteOffset',0)
  ar=[struct.unpack_from(fmt,buffers[v['buffer']],start+i*stride) for i in range(ac['count'])]
  assert all(math.isfinite(t) for vec in ar for t in vec);arrays.append(ar)
 for mesh in d['meshes']:
  for prim in mesh['primitives']:
   at=prim['attributes'];assert {'POSITION','NORMAL','TEXCOORD_0'}<=set(at)
   pos=arrays[at['POSITION']];norm=arrays[at['NORMAL']];assert len(pos)==len(norm)
   assert all(abs(sum(t*t for t in n)-1)<.02 for n in norm)
   assert max(v[0] for v in arrays[prim['indices']])<len(pos)
   report['triangles']+=len(arrays[prim['indices']])//3
 for image in d.get('images',[]):assert 'bufferView' in image;report['images_embedded']+=1
 report['geometry_modules' if entry['type']=='geometry' else 'catalogs']+=1
 report['assets'].append({'id':entry['id'],'sha256':entry['sha256'],'bytes':len(raw)})
assert report['geometry_modules']==11 and report['catalogs']==5 and report['images_embedded']==15
print(json.dumps(report,indent=2))
