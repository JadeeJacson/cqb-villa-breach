#!/usr/bin/env python3
"""Offline structural audit of self-contained glTF library; not a collision proof."""
import json,base64,struct,math,sys,hashlib
from pathlib import Path
R=Path(sys.argv[1] if len(sys.argv)>1 else '.').resolve()
OUT=Path(sys.argv[2]) if len(sys.argv)>2 else None
F=R/'assets/models/optics/square_reflex_v1'
records=[]
for stem in ['sq01_frameless','sq02_thinframe','ak_dustcover_toprail']:
 p=F/(stem+'.gltf');g=json.loads(p.read_text(encoding="utf-8"));buffers=[]
 for b in g['buffers']:
  assert b['uri'].startswith('data:application/octet-stream;base64,'),'external dependency'
  raw=base64.b64decode(b['uri'].split(',',1)[1],validate=True);assert len(raw)==b['byteLength'];buffers.append(raw)
 def values(i):
  a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];t={5126:'f',5125:'I',5123:'H',5121:'B'}[a['componentType']];n={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']];fmt='<'+t*n;size=struct.calcsize(fmt);stride=v.get('byteStride',size);offset=v.get('byteOffset',0)+a.get('byteOffset',0)
  return [struct.unpack_from(fmt,buffers[v['buffer']],offset+k*stride) for k in range(a['count'])]
 names={n.get('name','') for n in g['nodes']}
 assert not any(any(bad in name for bad in ['SideRail','SideMount','Cantilever','OpenBore']) for name in names)
 assert all(all(abs(float(x)-1)<1e-7 for x in n.get('scale',[1,1,1])) for n in g['nodes'])
 if stem!='ak_dustcover_toprail':assert {'OPTIC_Mount','OPTIC_Aperture','LensReticleSurface'}<=names
 if stem=='sq01_frameless':assert 'ThinSquareProtectionFrame' not in names
 if stem=='sq02_thinframe':assert 'ThinSquareProtectionFrame' in names
 triangles=0;degenerate=0
 for mesh in g['meshes']:
  for q in mesh['primitives']:
   assert q.get('mode',4)==4
   pos=values(q['attributes']['POSITION']);assert all(math.isfinite(c) for v in pos for c in v)
   ids=[v[0] for v in values(q['indices'])] if 'indices' in q else list(range(len(pos)))
   assert len(ids)%3==0 and all(0<=i<len(pos) for i in ids)
   for i in range(0,len(ids),3):
    a,b,c=(pos[v] for v in ids[i:i+3]);u=[b[j]-a[j] for j in range(3)];v=[c[j]-a[j] for j in range(3)];cross=[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]]
    if sum(x*x for x in cross)<1e-26:degenerate+=1
   triangles+=len(ids)//3
 assert degenerate==0,(stem,degenerate)
 records.append({'model':stem,'triangles':triangles,'meshes':len(g['meshes']),'degenerate_triangles':degenerate,'external_buffers':0,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()})
report={'scope':'finite positions, indices, triangle area, identity scales, named interfaces, self-contained buffers; not watertightness/collision/LOD certification','passed':True,'records':records}
if OUT:OUT.write_text(json.dumps(report,indent=2))
print(json.dumps(report))
