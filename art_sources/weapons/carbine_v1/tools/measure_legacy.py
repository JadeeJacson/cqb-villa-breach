import json,base64,struct,pathlib,argparse,numpy as np
ROOT=pathlib.Path(__file__).resolve().parents[4]
p=argparse.ArgumentParser();p.add_argument('--primary',type=pathlib.Path,default=ROOT/'assets/characters/v2/parts/00_Skin_HeadNeck.gltf');p.add_argument('--training',type=pathlib.Path,default=ROOT/'assets/characters/v2/parts/10_TrainingRifle.gltf');p.add_argument('--report',type=pathlib.Path,required=True);args=p.parse_args()
a=json.loads(args.primary.read_text(encoding="utf-8"));g=json.loads(args.training.read_text(encoding="utf-8"))
def acc(d,i):
 x=d['accessors'][i]; v=d['bufferViews'][x['bufferView']]; b=base64.b64decode(d['buffers'][v['buffer']]['uri'].split(',')[1]);types={5126:'f4',5123:'u2',5125:'u4',5121:'u1'};n={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[x['type']];dt=np.dtype('<'+types[x['componentType']]);return np.ndarray((x['count'],n),dtype=dt,buffer=b,offset=v.get('byteOffset',0)+x.get('byteOffset',0),strides=(v.get('byteStride',dt.itemsize*n),dt.itemsize)).copy()
def mat(t,q,s):
 x,y,z,w=q; r=np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]]);m=np.eye(4);m[:3,:3]=r@np.diag(s);m[:3,3]=t;return m
report={'main':'b4889297e2d3ecf9ac008feb6901c4999ddc9f1f','source_units':'metre','clips':{}}
for clip in ['aim_idle','ready_idle']:
 nodes=a['nodes'];trs=[{k:n.get(k,default) for k,default in [('translation',[0,0,0]),('rotation',[0,0,0,1]),('scale',[1,1,1])]} for n in nodes];anim=next(x for x in a['animations'] if x['name']==clip)
 for c in anim['channels']:
  sm=anim['samplers'][c['sampler']];trs[c['target']['node']][c['target']['path']]=acc(a,sm['output'])[0].tolist()
 parent={ch:i for i,n in enumerate(nodes) for ch in n.get('children',[])}; cache={}
 def glob(i):
  if i not in cache:cache[i]=(glob(parent[i]) if i in parent else np.eye(4))@mat(**{'t':trs[i]['translation'],'q':trs[i]['rotation'],'s':trs[i]['scale']})
  return cache[i]
 skin=g['skins'][0]; ib=acc(g,skin['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1);positions=[]
 for mesh in g['meshes']:
  for pr in mesh['primitives']:
   v=acc(g,pr['attributes']['POSITION']);js=acc(g,pr['attributes']['JOINTS_0']).astype(int);ws=acc(g,pr['attributes']['WEIGHTS_0']);vh=np.c_[v,np.ones(len(v))];out=np.zeros((len(v),4))
   for slot in range(4):
    for joint in np.unique(js[:,slot]):
     use=js[:,slot]==joint;out[use]+=(vh[use]@(glob(skin['joints'][joint])@ib[joint]).T)*ws[use,slot,None]
   positions.extend(out[:,:3])
 pts=np.array(positions);r={name:glob(next(i for i,n in enumerate(nodes) if n.get('name')==name)).tolist() for name in ['wrist.R','wrist.L','finger3-1.R']};r['training_aabb']={'min':pts.min(0).tolist(),'max':pts.max(0).tolist(),'size':np.ptp(pts,axis=0).tolist()};report['clips'][clip]=r
args.report.write_text(json.dumps(report,indent=2));print(json.dumps({k:{'wrist.R':v['wrist.R'],'aabb':v['training_aabb']} for k,v in report['clips'].items()},indent=2))
