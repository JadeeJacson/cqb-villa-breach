import json,struct,numpy as np
from pathlib import Path
import argparse
P=argparse.ArgumentParser();P.add_argument('--project',required=True);P.add_argument('--output',required=True);A=P.parse_args();PROJECT=Path(A.project).resolve();R=Path(A.output).resolve();b=(R/'output/pass2/reference_operator_pass3_164_candidate.glb').read_bytes();l,_=struct.unpack_from('<II',b,12);j=json.loads(b[20:20+l]);raw=b[28+l:]
DT={5120:'i1',5121:'u1',5122:'<i2',5123:'<u2',5125:'<u4',5126:'<f4'};N={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
def a(i):
 q=j['accessors'][i];v=j['bufferViews'][q['bufferView']];dt=np.dtype(DT[q['componentType']]);n=N[q['type']];data=np.ndarray((q['count'],n),dtype=dt,buffer=raw,offset=v.get('byteOffset',0)+q.get('byteOffset',0),strides=(v.get('byteStride',n*dt.itemsize),dt.itemsize)).copy()
 if q.get('normalized') and dt.kind!='f':data=data/np.iinfo(dt).max
 return data
verts=0;worst=0.;unweighted=0;nonfinite=0;max_joint=0;tris=0
for mesh in j['meshes']:
 for p in mesh['primitives']:
  attrs=p['attributes'];pos=a(attrs['POSITION']);verts+=len(pos);nonfinite+=int((~np.isfinite(pos)).sum());w=np.zeros(len(pos))
  for k in sorted(x[8:] for x in attrs if x.startswith('WEIGHTS_')):
   if 'WEIGHTS_'+k in attrs:
    w+=a(attrs['WEIGHTS_'+k]).sum(axis=1);max_joint=max(max_joint,int(a(attrs['JOINTS_'+k]).max()))
  
  if (w<.999).any():print('UNWEIGHTED',mesh.get('name'),int((w<.999).sum()),len(pos), 'range',float(w.min()),float(w.max()))
  unweighted+=int((w<.999).sum());worst=max(worst,float(np.max(np.abs(w-1))));tris+=j['accessors'][p['indices']]['count']//3
report={'vertices_with_surface_splits':verts,'triangles':tris,'unweighted_vertices':unweighted,'nonfinite_position_components':nonfinite,'max_joint_index':max_joint,'max_weight_sum_error':worst,'bone_count':164,'passed':unweighted==0 and nonfinite==0 and max_joint<164 and worst<.0001,'limit':'Finite normalized skin data is not a garment clipping or gameplay deformation acceptance.'}
(R/'qa/pass2/pass3-weight-validation.json').write_text(json.dumps(report,indent=2));print(json.dumps(report,indent=2))
assert report['passed']
