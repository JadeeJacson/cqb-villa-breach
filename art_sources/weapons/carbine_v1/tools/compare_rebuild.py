"""Compare referenced glTF arrays by semantic, not unstable accessor allocation ID."""
import argparse,base64,hashlib,json,pathlib,struct

def read(d,index):
 a=d['accessors'][index];v=d['bufferViews'][a['bufferView']];raw=base64.b64decode(d['buffers'][v['buffer']]['uri'].split(',')[1]);fmt='<'+{5126:'f',5123:'H',5125:'I'}[a['componentType']]*{'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']];size=struct.calcsize(fmt);start=v.get('byteOffset',0)+a.get('byteOffset',0)
 return [struct.unpack_from(fmt,raw,start+i*v.get('byteStride',size)) for i in range(a['count'])]
def triangles(d,p):
 vs=read(d,p['attributes']['POSITION']);ns=read(d,p['attributes']['NORMAL']);ix=[v[0] for v in read(d,p['indices'])];out=[]
 for i in range(0,len(ix),3):
  t=tuple(vs[ix[i+j]]+ns[ix[i+j]] for j in range(3));out.append(min(t,t[1:]+t[:1],t[2:]+t[:2]))
 return sorted(out)
def main():
 p=argparse.ArgumentParser();p.add_argument('delivered',type=pathlib.Path);p.add_argument('rebuilt',type=pathlib.Path);p.add_argument('--report',type=pathlib.Path,required=True);args=p.parse_args();a=json.loads((args.delivered/'carbine_v1.gltf').read_text(encoding="utf-8"));b=json.loads((args.rebuilt/'carbine_v1.gltf').read_text(encoding="utf-8"));other={m['name']:m for m in b['meshes']};diff=[];comparisons=0;surface_equal=True
 for m in a['meshes']:
  assert m['name'] in other and len(m['primitives'])==len(other[m['name']]['primitives'])
  for x,y in zip(m['primitives'],other[m['name']]['primitives']):
   assert set(x['attributes'])==set(y['attributes']);surface_equal=surface_equal and triangles(a,x)==triangles(b,y)
   for role in list(x['attributes'])+['indices']:
    comparisons+=1;xx=read(a,x['indices'] if role=='indices' else x['attributes'][role]);yy=read(b,y['indices'] if role=='indices' else y['attributes'][role]);assert len(xx)==len(yy)
    if xx!=yy:
     diff.append({'mesh':m['name'],'semantic':role,'maximum_difference':max(abs(i-j) for row1,row2 in zip(xx,yy) for i,j in zip(row1,row2))})
 files={f:{'delivered_sha256':hashlib.sha256((args.delivered/f).read_bytes()).hexdigest(),'rebuilt_sha256':hashlib.sha256((args.rebuilt/f).read_bytes()).hexdigest(),'byte_equal':(args.delivered/f).read_bytes()==(args.rebuilt/f).read_bytes()} for f in ['carbine_v1.gltf','interface.json']}
 report={'files':files,'semantic_array_comparisons':comparisons,'differences':diff,'geometry_indices_normals_equal':surface_equal and all(d['semantic'] in ['TEXCOORD_0','indices'] for d in diff),'nodes_materials_scenes_equal':all(a[k]==b[k] for k in ['nodes','materials','scenes','scene','asset']),'limits':'Blender-generated unused UVs, equivalent duplicate-vertex index choices and accessor allocation order differ. Oriented triangle position/normal semantics are compared independently. No textures use these UVs in this study. Runtime/blend byte-for-byte determinism is NOT claimed.'}
 args.report.write_text(json.dumps(report,indent=2)+'\n');assert report['geometry_indices_normals_equal'] and report['nodes_materials_scenes_equal'] and files['interface.json']['byte_equal'];print('CARBINE_REBUILD_COMPARE_DONE semantic_arrays=%d raw_array_differences=%d; oriented triangle semantics and interface exact, byte determinism NOT claimed'%(comparisons,len(diff)))
if __name__=='__main__':main()
