#!/usr/bin/env python3
"""Bounded rotation-only left pinky refinement against named wood handguards.
Usage: refine_support_pinky.py DUMP INPUT_SHAPES OUTPUT_SHAPES REPORT
Coordinate search stays within +/-12deg of the input per local axis. A candidate
is rejected on full-weapon pinky penetration >3mm. Independent full hand/visual QA still required.
"""
import sys,json,pathlib,numpy as np
sys.path.insert(0,str(pathlib.Path(__file__).parent))
from handlib import *
dump,shape_path,shape_out,report_path=sys.argv[1:];R=Rig(dump);s=R.sample('ads');L=R.local(s);SG=m34(s['skeleton_global']);dom=R.mesh['FPS_Gloves']['dominant'];meshes=tris(R.d,s);wood=[m for m in meshes if m['path'].split('/')[-1] in ['WoodLowerHandguard','WoodUpperHandguard']];T=np.concatenate([m['T'] for m in wood]);tip=dom=='finger5-3.L';mask=np.char.startswith(dom.astype(str),'finger5-')&np.char.endswith(dom.astype(str),'.L');idx=[R.idx[f'finger5-{k}.L'] for k in (1,2,3)];params=[(i,ax) for i in idx for ax in [[1,0,0],[0,0,1]]]
def pose(x):
 A=[m.copy() for m in L]
 for a,(i,axis) in zip(x,params):A[i][:3,:3]=A[i][:3,:3]@axis_angle(axis,np.deg2rad(a))
 return A
def evaluate(x):
 G=R.fk(pose(x));P=R.skin('FPS_Gloves',G,SG,tip);sd,_=signed(P,wood);allp=R.skin('FPS_Gloves',G,SG,mask);allsd,_=signed(allp,wood);pen=max(0,-allsd.min());dist=np.abs(sd)
 cost=(max(float(dist.min())-.001,0)**2*4e6+np.mean(np.maximum(dist-.005,0)**2)*1e6+max(pen-.001,0)**2*1e8+np.mean(np.array(x)**2)*.001)
 return cost, {'gap_mm':max(0,float(sd.min()))*1000,'median_abs_mm':float(np.median(dist))*1000,'wood_pen_mm':float(pen)*1000}
x=np.zeros(6);initial=evaluate(x)
for step in [6,4,2]:
 for k in range(6):
  cand=[]
  for sign in [-1,0,1]:
   v=x.copy();v[k]=np.clip(v[k]+sign*step,-12,12);cand.append((evaluate(v)[0],v))
  x=min(cand,key=lambda v:v[0])[1]
A=pose(x);P=R.skin('FPS_Gloves',R.fk(A),SG,mask);sd,_=signed(P,meshes);out={'initial':initial[1],'candidate':evaluate(x)[1],'degrees':x.tolist(),'all_weapon_max_pen_mm':float(max(0,-sd.min())*1000),'local_rotations':{R.names[i]:m_to_quat(A[i][:3,:3]).tolist() for i in idx}};out['sample']='ads';out['status']='preview_candidate_requires_independent_audit';pathlib.Path(report_path).write_text(json.dumps(out,indent=2));print(json.dumps({k:v for k,v in out.items() if k!='local_rotations'}))

assert out['all_weapon_max_pen_mm']<=3.0, 'pinky penetration gate failed'
data=json.loads(pathlib.Path(shape_path).read_text(encoding="utf-8"))
for bone,q in out['local_rotations'].items():
    old=quat_to_m(data['shapes']['grip_L'].get(bone,[0,0,0,1]));start=R.local(s)[R.idx[bone]][:3,:3];delta=m_to_quat(old@start.T@quat_to_m(q));delta/=np.linalg.norm(delta)
    if delta[3]<0:delta=-delta
    data['shapes']['grip_L'][bone]=[round(float(x),8) for x in delta]
data['pinky_preview']={'algorithm':'bounded local coordinate descent','target_mesh_names':['WoodLowerHandguard','WoodUpperHandguard'],'degrees':x.tolist(),'status':'lab preview, independently audit before adoption'}
pathlib.Path(shape_out).write_text(json.dumps(data,indent=1))
