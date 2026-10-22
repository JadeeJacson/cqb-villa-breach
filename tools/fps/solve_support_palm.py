#!/usr/bin/env python3
"""Offline bounded support-palm fit. Needs scipy.
Usage: solve_support_palm.py DUMP SHAPES PROFILE OUT_SHAPES OUT_PROFILE REPORT
Use a dump made with the input profile; fixed patch contacts do not certify anatomy.
Full-weapon/finger audits and all ADS states must be tested independently.
"""
import sys,json,pathlib,numpy as np
from handlib import *
from scipy.optimize import least_squares
from scipy.spatial.transform import Rotation
D,shape_in,profile_in,shape_out,profile_out,report_out=sys.argv[1:];R=Rig(D);S=R.sample('ads');L=R.local(S);SG=m34(S['skeleton_global']);G0=R.fk(L);assert np.max(np.abs(R.skin('FPS_Gloves',G0,SG)-np.fromfile(pathlib.Path(D)/'ads-FPS_Gloves.f32',np.float32).reshape(-1,3)))<.0001,'FK/skin mismatch';W=SG@G0[R.idx['wrist.L']];dom=R.mesh['FPS_Gloves']['dominant'];palm=np.where(np.isin(dom,['wrist.L']+[f'metacarpal{k}.L' for k in range(1,5)]))[0];heel=np.array([1805,1809,794]);centre=np.array([455,458,864,867,869,1586,1590,1591,1649]);chosen=np.unique(np.r_[palm,heel,centre]);iheel=np.searchsorted(chosen,heel);icentre=np.searchsorted(chosen,centre);wood=[m for m in tris(D,S) if m['path'].endswith('WoodLowerHandguard')];T=wood[0]['T'];met=[R.idx[f'metacarpal{k}.L'] for k in range(1,5)]
def pose(x):
 A=[a.copy() for a in L]
 for i,v in zip(met,x[6:]):A[i][:3,:3]=A[i][:3,:3]@axis_angle([0,0,1],v)
 return A
def points(x):
 P=R.skin('FPS_Gloves',R.fk(pose(x)),SG,chosen);q=(W[:3,:3].T@(P-W[:3,3]).T).T
 return (W[:3,:3]@Rotation.from_rotvec(x[:3]).as_matrix()@q.T).T+W[:3,3]+x[3:6]
def fun(x):
 P=points(x);sd,q=signed(P,wood)
 return np.r_[sd[iheel]*100,sd[icentre]*65,np.minimum(sd+.0005,0)*900,x[:3]*.04,x[3:6]*5,x[6:]*.04]
x=np.r_[np.zeros(6),np.ones(4)*-.12];sol=least_squares(fun,x,max_nfev=70,bounds=(np.r_[[-.1]*3,[-.010]*3,[-.2]*4],np.r_[[.1]*3,[.010]*3,[.2]*4]),diff_step=1e-4);x=sol.x;print(sol.cost,x,flush=True)
profile=json.load(open(profile_in));local=np.eye(4);local[:3,:3]=quat_to_m(profile['wrist_weapon_quaternion_xyzw']);local[:3,3]=profile['wrist_weapon_origin_m'];weapon_world=W@np.linalg.inv(local);desired=W.copy();desired[:3,:3]=W[:3,:3]@Rotation.from_rotvec(x[:3]).as_matrix();desired[:3,3]+=x[3:6];desired=np.linalg.inv(weapon_world)@desired;profile['wrist_weapon_origin_m']=desired[:3,3].tolist();profile['wrist_weapon_quaternion_xyzw']=m_to_quat(desired[:3,:3]).tolist();profile['calibration']={'method':'fixed heel and centre patches + palm penetration; wrist rigid pose and four palm-bone rotations','heel_ids':heel.tolist(),'centre_ids':centre.tolist(),'delta_rotvec':x[:3].tolist(),'metacarpal_local_z_rad':x[6:].tolist()};profile.pop('rotation_wrist_local',None);profile.pop('translation_wrist_local_m',None);profile.pop('cost',None);json.dump(profile,open(profile_out,'w'),indent=2)
shapes=json.load(open(shape_in));A=pose(x)
for i in met:
 old=quat_to_m(shapes['shapes']['grip_L'].get(R.names[i],[0,0,0,1]));q=m_to_quat(old@L[i][:3,:3].T@A[i][:3,:3]);shapes['shapes']['grip_L'][R.names[i]]=q.tolist()
json.dump(shapes,open(shape_out,'w'),indent=1)
sd,_=signed(points(x),wood);json.dump({'heel_mm':(sd[iheel]*1000).tolist(),'centre_mm':(sd[icentre]*1000).tolist(),'palm_pen_mm':max(0,float(-sd.min()))*1000,'params':x.tolist(),'cost':float(sol.cost)},open(report_out,'w'),indent=2);print('heel',sd[iheel]*1000,'centre',sd[icentre]*1000,'palmPen',max(0,-sd.min())*1000)
