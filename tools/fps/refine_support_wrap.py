#!/usr/bin/env python3
"""Bounded per-finger rotation fit after a separately calibrated support palm.
Usage: refine_support_wrap.py DUMP INPUT_SHAPES OUTPUT_SHAPES REPORT [--local-repair]
Offline authoring: exact wood triangles + conservative convex hull collision constraints.
Full-weapon triangle/parity audit and real renders remain mandatory.
"""
import sys,json,pathlib,numpy as np
from scipy.optimize import least_squares
from scipy.spatial import ConvexHull, QhullError
from handlib import *
dump,shape_path,shape_out,report_path=sys.argv[1:5];local_repair="--local-repair" in sys.argv[5:];R=Rig(dump);s=R.sample('ads');L=R.local(s);SG=m34(s['skeleton_global']);dom=R.mesh['FPS_Gloves']['dominant'];meshes=tris(dump,s);wood=[m for m in meshes if m['path'].split('/')[-1] in ['WoodLowerHandguard','WoodUpperHandguard']];data=json.loads(pathlib.Path(shape_path).read_text(encoding="utf-8"));report={'scope':'rotation-only support fingers, named wood surface fit; independent audit required','fingers':{}}
for n in ([2,3,4] if local_repair else [2,3,4,5,1]):
 names=[f'finger{n}-{k}.L' for k in (1,2,3)];idx=[R.idx[b] for b in names];mask=np.isin(dom,names);ds=dom[mask];tip=ds==names[-1]
 P0=R.skin('FPS_Gloves',R.fk(L),SG,mask);lo=P0.min(0)-.08;hi=P0.max(0)+.08
 near=[m for m in meshes if np.all((m['T'].reshape(-1,3).max(0)>lo)&(m['T'].reshape(-1,3).min(0)<hi))]
 hulls=[]
 for m in near:
  if not m['closed']:continue
  try:hulls.append(np.unique(np.round(ConvexHull(m['T'].reshape(-1,3)).equations,7),axis=0))
  except QhullError:pass
 wood_T=np.concatenate([m['T'] for m in wood])
 params=[(i,ax) for i in idx for ax in [[1,0,0],[0,0,1]]]
 if n==1:params.insert(1,(idx[0],[0,1,0]))
 def pose(x):
  A=[m.copy() for m in L]
  for a,(i,axis) in zip(x,params):A[i][:3,:3]=A[i][:3,:3]@axis_angle(axis,a)
  return A
 def evaluate(x):
  P=R.skin('FPS_Gloves',R.fk(pose(x)),SG,mask);sd,_=signed(P,wood)
  return sd
 def fun(x):
  P=R.skin('FPS_Gloves',R.fk(pose(x)),SG,mask);gap,_=closest(P,wood_T)
  full=np.min(np.stack([np.max(P@h[:,:3].T+h[:,3],axis=1) for h in hulls]),axis=0)
  return np.r_[np.minimum(full+.0004,0)*1600,np.maximum(gap[tip]-.004,0)*100,np.maximum(gap-.012,0)*20,np.array(x)*.025]
 best=None
 starts=[np.zeros(len(params))]
 # The proximal Z axis bends the forward-running fingers across the guard, not along it.
 alt=np.zeros(len(params));alt[1 if n!=1 else 2]=-.7;
 if not local_repair:starts.append(alt)
 for start in starts:
  sol=least_squares(fun,start,max_nfev=30 if local_repair else 55,diff_step=1e-4,bounds=(-.45,.45) if local_repair else (-1.35,1.35))
  if best is None or sol.cost<best.cost:best=sol
 x=best.x;A=pose(x);sd=evaluate(x);P=R.skin('FPS_Gloves',R.fk(A),SG,mask);full,_=signed(P,meshes)
 report['fingers'][str(n)]={'degrees':np.rad2deg(x).tolist(),'wood_pen_mm':max(0,float(-sd.min()))*1000,'tip_min_gap_mm':max(0,float(sd[tip].min()))*1000,'tip_median_abs_mm':float(np.median(np.abs(sd[tip])))*1000,'full_weapon_pen_mm':max(0,float(-full.min()))*1000,'cost':best.cost}
 for i in idx:
  old=quat_to_m(data['shapes']['grip_L'].get(R.names[i],[0,0,0,1]));q=m_to_quat(old@L[i][:3,:3].T@A[i][:3,:3]);q/=np.linalg.norm(q);data['shapes']['grip_L'][R.names[i]]=q.tolist()
 print(n,report['fingers'][str(n)],flush=True)
pathlib.Path(shape_out).write_text(json.dumps(data,indent=1));pathlib.Path(report_path).write_text(json.dumps(report,indent=2))
