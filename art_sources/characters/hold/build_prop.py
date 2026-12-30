#!/usr/bin/env python3
"""Local stock-comb fit correction to the existing study prop. No new weapon/gameplay."""
from pathlib import Path
import json,base64,hashlib,copy,os
import numpy as np
ROOT=Path(__file__).resolve().parents[3]
SOURCE=ROOT/'assets/characters/v2/parts/10_TrainingRifle.gltf'
OUT=ROOT/'assets/characters/hold'
SHA='57614de82badbdb7b08606e2e0c907f7e139310fed9c30c9c095834a12ce2cbc'
DT={5126:np.dtype('<f4'),5123:np.dtype('<u2'),5121:np.dtype('u1'),5125:np.dtype('<u4')}
SIZE={'VEC3':3,'VEC4':4,'SCALAR':1,'VEC2':2,'MAT4':16}
def main():
 raw=SOURCE.read_bytes();assert hashlib.sha256(raw).hexdigest()==SHA,'Changed input study rifle'
 d=json.loads(raw);binary=bytearray(base64.b64decode(d['buffers'][0]['uri'].split(',')[1]))
 frame=json.loads((Path(__file__).parent/'reference-frame.json').read_text(encoding="utf-8"))
 M=np.array(frame['reference_skin_matrix']);inv=np.linalg.inv(M)
 def read(index):
  a=d['accessors'][index];v=d['bufferViews'][a['bufferView']]
  return np.frombuffer(binary,dtype=DT[a['componentType']],offset=v.get('byteOffset',0)+a.get('byteOffset',0),count=a['count']*SIZE[a['type']]).reshape(a['count'],-1).copy()
 def append(a):
  a=np.array(a,dtype='<f4');binary.extend(b'\0'*((-len(binary))%4));view=len(d['bufferViews']);d['bufferViews'].append({'buffer':0,'byteOffset':len(binary),'byteLength':a.nbytes,'target':34962});binary.extend(a.tobytes());idx=len(d['accessors']);d['accessors'].append({'bufferView':view,'componentType':5126,'count':len(a),'type':'VEC3','min':a.min(0).tolist(),'max':a.max(0).tolist()});return idx
 stock_faces={};changed=[]
 for s,p in enumerate(d['meshes'][0]['primitives']):
  v=read(p['attributes']['POSITION']);posed=v@M[:3,:3].T+M[:3,3]
  faces=read(p['indices']).reshape(-1,3)
  keep=(posed[:,2]<(.34 if s==1 else .21)) if s in [1,2] else np.zeros(len(v),bool)
  face_ids=np.where(keep[faces].all(1))[0];stock_faces[str(s)]=face_ids.tolist()
  # Only original stock vertices; do not touch barrel, receiver, sights, grip or textures.
  drop=.075*keep
  moved=posed.copy();moved[:,1]-=drop
  moved[:,0]=np.where(keep,-.145+(posed[:,0]+.145)*.30,moved[:,0])
  out=(moved-M[:3,3])@inv[:3,:3].T
  normals=read(p['attributes']['NORMAL']);world_n=normals@np.linalg.inv(M[:3,:3])
  # Preserve stock length; inverse-transpose correction for narrower geometry.
  world_n[:,0]/=np.where(keep,.30,1.0)
  new_n=world_n@M[:3,:3];new_n/=np.maximum(np.linalg.norm(new_n,axis=1)[:,None],1e-12)
  if keep.any():p['attributes']['POSITION']=append(out);p['attributes']['NORMAL']=append(new_n)
  changed.append(int(keep.sum()))
 d['buffers'][0]={'byteLength':len(binary),'uri':'data:application/octet-stream;base64,'+base64.b64encode(binary).decode()}
 d['asset']['generator']='CQB M3 existing training prop stock-comb fit, no gameplay changes'
 OUT.mkdir(parents=True,exist_ok=True);dest=OUT/'TrainingRifle_HoldStudy.gltf';dest.write_text(json.dumps(d,separators=(',',':')))
 manifest=json.loads((ROOT/'assets/characters/wardrobe/manifest.json').read_text(encoding="utf-8"))
 for row in manifest['modules']:
  old=(ROOT/'assets/characters/wardrobe'/row['path']).resolve()
  if row['node']=='TrainingRifle':row.update(path=dest.name,bytes=dest.stat().st_size,sha256=hashlib.sha256(dest.read_bytes()).hexdigest())
  else:row['path']=os.path.relpath(old,OUT)
 manifest['name']='M3 isolated hold and transition study';manifest['source_variant']='../wardrobe'
 (OUT/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
 # Existing study prop only: lower comb 75mm, preserve length, narrow stock to 30%.
 # Sight and muzzle geometry remain unchanged. This is not a production weapon asset.
 wrist=np.array(frame['reference_wrist_matrix'])
 frame['butt']=(np.array(frame['butt'])+np.linalg.inv(wrist[:3,:3])@np.array([0,-.075,0])).tolist()
 frame['source_prop_sha256']=SHA;frame['stock_face_indices']=stock_faces;frame['stock_drop_m']=.075;frame['butt_extension_m']=0.0;frame['stock_width_factor']=.30;frame['changed_vertices']=changed
 (OUT/'prop-contract.json').write_text(json.dumps(frame,indent=2)+'\n')
 print('HOLD_PROP_BUILD_DONE',json.dumps({'changed_vertices':changed,'stock_triangles':sum(map(len,stock_faces.values())),'output_sha256':hashlib.sha256(dest.read_bytes()).hexdigest()}))
if __name__=='__main__':main()
