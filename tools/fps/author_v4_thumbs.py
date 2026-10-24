#!/usr/bin/env python3
"""Author rotation-only FPS v4 right-thumb candidates from explicit world-space two-link goals.
Not acceptance: run the actual skinned-triangle self-contact audit and prop audit afterwards.
"""
import json,pathlib,sys,numpy as np
from handlib import *
def align(a,b):
 a=a/np.linalg.norm(a);b=b/np.linalg.norm(b);v=np.cross(a,b);s=np.linalg.norm(v);c=np.clip(a@b,-1,1)
 return np.eye(3) if s<1e-10 and c>0 else axis_angle(v if s>1e-10 else [1,0,0],np.arctan2(s,c))
def author(dump,shapes,output):
 R=Rig(dump);S=R.sample('ads');SG=m34(S['skeleton_global']);base=R.local(S);doc=json.loads(pathlib.Path(shapes).read_text(encoding="utf-8"))
 goals={'R':([.039,1.530,-.145],[.075,1.550,-.085],[0,0,-1])}
 for side,(target,pole,direction) in goals.items():
  L=[a.copy() for a in base];ids=[R.idx[f'finger1-{k}.{side}'] for k in (1,2,3)]
  def world():return [SG@g for g in R.fk(L)]
  def set_basis(i,B):
   G=world();L[i][:3,:3]=G[R.parent[i]][:3,:3].T@B
  G=world();A,B,C=[G[i][:3,3].copy() for i in ids];l1=np.linalg.norm(B-A);l2=np.linalg.norm(C-B);direction=np.array(direction,float);direction/=np.linalg.norm(direction);want_C=np.array(target)-direction*.019;u=want_C-A;d=np.linalg.norm(u);u/=d
  if not abs(l1-l2)<d<l1+l2:raise ValueError((side,'unreachable',d,l1+l2))
  p=np.array(pole)-A;v=p-u*(p@u);v/=np.linalg.norm(v);along=(l1*l1-l2*l2+d*d)/(2*d);want_B=A+u*along+v*np.sqrt(max(0,l1*l1-along*along))
  set_basis(ids[0],align(B-A,want_B-A)@G[ids[0]][:3,:3]);G=world();set_basis(ids[1],align(G[ids[2]][:3,3]-G[ids[1]][:3,3],want_C-G[ids[1]][:3,3])@G[ids[1]][:3,:3]);G=world();set_basis(ids[2],align(G[ids[2]][:3,1],direction)@G[ids[2]][:3,:3])
  for i in ids:
   n=R.names[i];old=doc['shapes']['grip_'+side].get(n,[0,0,0,1]);doc['shapes']['grip_'+side][n]=m_to_quat(quat_to_m(old)@base[i][:3,:3].T@L[i][:3,:3]).tolist()
 doc['v4_thumb_authoring']={'scope':'rotation-only right thumb on near side; left authoring unchanged; no third-person change','goals_world_m':goals,'status':'requires self/prop audit'};pathlib.Path(output).write_text(json.dumps(doc,indent=1))
if __name__=='__main__':author(*sys.argv[1:])
