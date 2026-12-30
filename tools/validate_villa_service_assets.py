#!/usr/bin/env python3
"""Validate service glTF payloads; this does not replace Godot import/visual QA."""
import base64,hashlib,json,math,pathlib,struct,argparse
ROOT=pathlib.Path(__file__).resolve().parents[1]
FORMATS={5120:('b',1),5121:('B',1),5122:('h',2),5123:('H',2),5125:('I',4),5126:('f',4)}
COUNTS={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
def check(doc):
 assert doc['asset']['version']=='2.0'
 buffers=[]
 for b in doc['buffers']:
  uri=b['uri'];assert uri.startswith('data:application/octet-stream;base64,');raw=base64.b64decode(uri.split(',',1)[1],validate=True);assert len(raw)==b['byteLength'];buffers.append(raw)
 for v in doc.get('bufferViews',[]):assert 0<=v.get('byteOffset',0) and v.get('byteOffset',0)+v['byteLength']<=len(buffers[v['buffer']])
 values=[]
 for a in doc['accessors']:
  assert 'sparse' not in a and 'bufferView' in a
  view=doc['bufferViews'][a['bufferView']];fmt,size=FORMATS[a['componentType']];n=COUNTS[a['type']];width=n*size;stride=view.get('byteStride',width);offset=view.get('byteOffset',0)+a.get('byteOffset',0);count=a['count'];assert count>0 and stride>=width
  assert a.get('byteOffset',0)+(count-1)*stride+width<=view['byteLength']
  rows=[struct.unpack_from('<'+fmt*n,buffers[view['buffer']],offset+i*stride) for i in range(count)]
  assert all(math.isfinite(x) for r in rows for x in r);values.append(rows)
 triangles=0
 for mesh in doc['meshes']:
  for p in mesh['primitives']:
   assert p.get('mode',4)==4;attrs=p['attributes'];positions=values[attrs['POSITION']];assert len(positions)>0
   normals=values[attrs['NORMAL']];assert len(normals)==len(positions)
   assert all(.95<sum(x*x for x in n)<1.05 for n in normals)
   assert 'TEXCOORD_0' in attrs and len(values[attrs['TEXCOORD_0']])==len(positions)
   indices=[x[0] for x in values[p['indices']]] if 'indices' in p else list(range(len(positions)))
   assert len(indices)%3==0 and min(indices)>=0 and max(indices)<len(positions);triangles+=len(indices)//3
 return triangles

def main():
 directory=ROOT/'assets/environment/villa_service';manifest=json.loads((directory/'manifest.json').read_text(encoding="utf-8"));rows=[]
 for relative,sha in manifest['source_sha256'].items():assert hashlib.sha256((ROOT/relative).read_bytes()).hexdigest()==sha,relative
 for row in manifest['assets']:
  path=directory/row['file'];raw=path.read_bytes();assert len(raw)==row['bytes'] and hashlib.sha256(raw).hexdigest()==row['sha256'];tri=check(json.loads(raw));assert tri==row['triangles'];rows.append({'asset':row['id'],'triangles':tri,'validated':True})
 spec=json.loads((ROOT/'data/levels/villa_service_wing.json').read_text(encoding="utf-8"));assert sum(r['triangles'] for r in rows)<=spec['budget']['service_triangles']
 assert sum(r['bytes'] for r in manifest['assets'])<=spec['budget']['service_gltf_bytes']
 assert sum(r['meshes'] for r in manifest['assets'])<=spec['budget']['service_mesh_instances']
 negative=[]
 doc=json.loads((directory/manifest['assets'][0]['file']).read_text(encoding="utf-8"));doc['buffers'][0]['byteLength']+=1
 try:check(doc)
 except AssertionError:negative.append({'fixture':'wrong_buffer_length','rejected':True})
 else:raise AssertionError('wrong buffer length accepted')
 doc=json.loads((directory/manifest['assets'][0]['file']).read_text(encoding="utf-8"));doc['accessors'][0]['count']=10**9
 try:check(doc)
 except AssertionError:negative.append({'fixture':'accessor_overrun','rejected':True})
 else:raise AssertionError('accessor overrun accepted')
 result={'scope':'glTF_payload_and_source_fingerprints_only','assets':rows,'negative_fixtures':negative,'Godot_import':'not_run'}
 parser=argparse.ArgumentParser();parser.add_argument('--report',type=pathlib.Path);args=parser.parse_args()
 if args.report:args.report.write_text(json.dumps(result,indent=2)+'\n')
 print(json.dumps(result))
if __name__=='__main__':main()
