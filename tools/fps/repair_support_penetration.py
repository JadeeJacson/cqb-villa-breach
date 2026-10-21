#!/usr/bin/env python3
"""Small rotation-only repair against ALL nearby closed weapon parts, after wood wrap fit.
Usage: repair_support_penetration.py DUMP SHAPES OUT_SHAPES REPORT [FINGERS] [--wide-repair]
Does not change palm calibration, magazine grip, or bone positions/scales.
"""
import sys,json,pathlib,numpy as np
from scipy.optimize import least_squares
from handlib import *
dump,shapes,out,report=sys.argv[1:5];fingers=[int(x) for x in sys.argv[5].split(',')] if len(sys.argv)>5 else [1,2,3,4,5];R=Rig(dump);S=R.sample('ads');L=R.local(S);SG=m34(S['skeleton_global']);dom=R.mesh['FPS_Gloves']['dominant'];allmeshes=tris(dump,S);wood=[m for m in allmeshes if m['path'].split('/')[-1] in ['WoodLowerHandguard','WoodUpperHandguard']];data=json.load(open(shapes));results={}
for n in fingers:
 names=[f'finger{n}-{k}.L' for k in (1,2,3)];mask=np.isin(dom,names);tip=dom[mask]==names[-1];idx=[R.idx[x] for x in names];par=[(i,a) for i in idx for a in [[1,0,0],[0,0,1]]];P=R.skin('FPS_Gloves',R.fk(L),SG,mask);lo=P.min(0)-.035;hi=P.max(0)+.035;meshes=[m for m in allmeshes if np.all((m['T'].reshape(-1,3).max(0)>lo)&(m['T'].reshape(-1,3).min(0)<hi))]
 def pose(x):
  A=[m.copy() for m in L]
  for a,(i,axis) in zip(x,par):A[i][:3,:3]=A[i][:3,:3]@axis_angle(axis,a)
  return A
 def sd(x):
  P=R.skin('FPS_Gloves',R.fk(pose(x)),SG,mask);s,_=signed(P,meshes);w,_=signed(P[tip],wood);return s,w
 def fun(x):
  s,w=sd(x);return np.r_[np.minimum(s+.0005,0)*1600,np.maximum(w-.005,0)*40,x*.07]
 initial=sd(np.zeros(6));sol=least_squares(fun,np.zeros(6),max_nfev=35 if "--wide-repair" in sys.argv else 25,bounds=(-.60,.60) if "--wide-repair" in sys.argv else (-.20,.20),diff_step=1e-4);A=pose(sol.x);s,w=sd(sol.x)
 for i in idx:
  old=quat_to_m(data['shapes']['grip_L'].get(R.names[i],[0,0,0,1]));data['shapes']['grip_L'][R.names[i]]=m_to_quat(old@L[i][:3,:3].T@A[i][:3,:3]).tolist()
 results[str(n)]={'before_pen_mm':max(0,float(-initial[0].min()))*1000,'pen_mm':max(0,float(-s.min()))*1000,'tip_gap_mm':max(0,float(w.min()))*1000,'tip_median_abs_mm':float(np.median(np.abs(w)))*1000,'degrees':np.rad2deg(sol.x).tolist()};print(n,results[str(n)],flush=True)
pathlib.Path(out).write_text(json.dumps(data,indent=1));pathlib.Path(report).write_text(json.dumps(results,indent=2))
