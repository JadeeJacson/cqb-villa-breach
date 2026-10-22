#!/usr/bin/env python3
"""Offline v4 distal-only candidate solver; never acceptance.
Usage: refine_v4_tips.py DUMP SHAPES OUTPUT REPORT
Author candidates are rejected when full hand surface/self-contact checks fail.
"""
import sys,json,pathlib,numpy as np
sys.path.insert(0,'tools/fps')
from handlib import *
from scipy.optimize import differential_evolution,minimize
D=sys.argv[1];R=Rig(D);S=R.sample('ads');SG=m34(S['skeleton_global']);L=R.local(S);meshes=tris(D,S);doc=json.load(open(sys.argv[2]));report={}
for side,f in [('L',2),('L',4),('R',3)]:
 name=f'finger{f}-3.{side}';bone=R.idx[name];dom=R.mesh['FPS_Gloves']['dominant'];mask=dom==name
 def pose(x):
  A=[a.copy() for a in L];A[bone][:3,:3]=L[bone][:3,:3]@axis_angle([1,0,0],np.deg2rad(x[0]))@axis_angle([0,0,1],np.deg2rad(x[1]));return A
 p0=R.skin('FPS_Gloves',R.fk(L),SG,mask);bounds=[(-45,45),(-45,45)]
 def cost(x):
  q=R.skin('FPS_Gloves',R.fk(pose(x)),SG,mask);sd,_=signed(q,meshes);pen=np.maximum(-sd,0);return np.max(pen)**2*1e9+np.mean(pen**2)*1e8+np.maximum(sd.min()-.001,0)**2*1e6+np.mean((q-p0)**2)*1e4+np.mean(np.array(x)**2)*.00003
 opt=differential_evolution(cost,bounds,seed=384,popsize=5,maxiter=14,polish=False);opt2=minimize(cost,opt.x,method='Powell',bounds=bounds,options={'maxiter':8,'xtol':.02,'ftol':1e-5});x=opt2.x if opt2.fun<opt.fun else opt.x;A=pose(x);q=R.skin('FPS_Gloves',R.fk(A),SG,mask);sd,_=signed(q,meshes);shape=doc['shapes']['grip_'+side];shape[name]=m_to_quat(quat_to_m(shape.get(name,[0,0,0,1]))@L[bone][:3,:3].T@A[bone][:3,:3]).tolist();report[name]={'degrees':x.tolist(),'max_pen_mm':float(max(0,-sd.min())*1000),'objective':float(cost(x))};print(name,report[name],flush=True)
pathlib.Path(sys.argv[3]).write_text(json.dumps(doc,indent=1));pathlib.Path(sys.argv[4]).write_text(json.dumps(report,indent=2))
