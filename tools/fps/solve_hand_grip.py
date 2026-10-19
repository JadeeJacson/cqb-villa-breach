#!/usr/bin/env python3
"""Offline grip solver on CPU-skinned glove vertices (not bone anchors).
Usage: solve_hand_grip.py DUMP_DIR SAMPLE SIDE GROUPS OUT_JSON [--trigger-discipline] [--no-standoff]
1) palm standoff: translate the hand rigidly out of the gripped surface (<=1mm palm penetration);
2) finger wrap: proximal->distal, rotation-only flexion about each joint's detected curl axis until the
   phalanx skin contacts (<=2mm gap) without exceeding 1mm penetration, within anatomical limits.
Outputs a wrist-local standoff and absolute local rotations for finger bones. Bone origins/lengths untouched.
"""
import sys,json,math,pathlib,numpy as np
sys.path.insert(0,str(pathlib.Path(__file__).parent));from handlib import *
a=sys.argv[1:];dump,label,side,groups,out=a[0],a[1],a[2],a[3].split(','),pathlib.Path(a[4]);trigger='--trigger-discipline' in a;standoff='--no-standoff' not in a
R=Rig(dump);S=R.sample(label);L=R.local(S);SG=m34(S['skeleton_global']);T=tris(dump,S,groups)
G=R.fk(L);check=R.skin('FPS_Gloves',G,SG);ref=np.fromfile(pathlib.Path(dump)/f'{label}-FPS_Gloves.f32',np.float32).reshape(-1,3)
fk_err=float(np.abs(check-ref).max());assert fk_err<1e-4,f'offline FK/skin mismatch {fk_err}'
dom=R.mesh['FPS_Gloves']['dominant'];PEN=0.001;GAP=0.002
def mask(names):return np.isin(dom,names)
wrist=R.idx['wrist.'+side];hand_bones=R.subtree(wrist)
def pose_world(L):return R.fk(L)
shift=np.zeros(3)
def apply_shift(G,shift):
    Gs=list(G);t=np.eye(4);t[:3,3]=np.linalg.inv(SG[:3,:3])@shift
    for i in hand_bones:Gs[i]=t@G[i]
    return Gs
log=[]
if standoff:
    # Smallest rigid hand translation that clears the palm (<=1mm) while it still touches (<=3mm gap).
    palm=mask(['wrist.'+side]+[f'metacarpal{k}.{side}' for k in range(1,5)])
    def palm_eval(sh):
        P=R.skin('FPS_Gloves',apply_shift(R.fk(L),sh),SG,palm);sd,_=signed(P,T);return float(-sd.min() if (sd<0).any() else 0.0),float(sd[sd>=0].min() if (sd>=0).any() else 0.0)
    pen0,gap0=palm_eval(np.zeros(3));log.append({'palm_pen_m':pen0,'palm_gap_m':gap0})
    if pen0>PEN:
        dirs=[];
        for x in (-1,0,1):
            for y in (-1,0,1):
                for z in (-1,0,1):
                    if (x,y,z)!=(0,0,0):dirs.append(np.array([x,y,z],float)/np.linalg.norm([x,y,z]))
        best=None
        for dv in dirs:
            lo,hi=0.0,0.035
            if palm_eval(dv*hi)[0]>PEN:continue
            for _ in range(7):
                mid=(lo+hi)/2
                if palm_eval(dv*mid)[0]>PEN:lo=mid
                else:hi=mid
            pen,gap=palm_eval(dv*hi);log.append({'dir':dv.tolist(),'shift_m':hi,'pen_m':pen,'gap_m':gap})
            if gap<=0.003 and (best is None or hi<best[0]):best=(hi,dv)
        if best is not None:shift=best[1]*best[0]
fingers=[]
for n in range(1,6):
    chain=[f'finger{n}-{k}.{side}' for k in (1,2,3)]
    if all(c in R.idx for c in chain):fingers.append((n,chain))
limits={1:[(-60,35),(-30,60),(-30,70)]}
default=[(-45,95),(-30,105),(-30,80)]
palm_center=lambda G:np.mean([(SG@G[R.idx[f'metacarpal{k}.{side}']])[:3,3] for k in range(1,5)],0)
result={'side':side,'sample':label,'groups':groups,'offline_fk_skin_max_error_m':fk_err,'standoff_log':log,'fingers':{}}
def flex_angle(L,i,axis):
    rest=np.eye(3) # local rotation delta is measured relative to the starting authored pose
    return 0.0
start={i:L[i].copy() for i in range(len(L))}
for n,chain in fingers:
    lim=limits.get(n,default);info=[]
    for k,bn in enumerate(chain):
        i=R.idx[bn];sub=R.subtree(i);verts=mask(chain[k:]) # this phalanx and everything it carries
        # curl axis: local axis whose rotation moves the chain tip toward the palm centre
        tip_bone=R.idx[chain[-1]]
        def tip(Lx):
            Gx=apply_shift(R.fk(Lx),shift);t=SG@Gx[tip_bone];return t[:3,3]+t[:3,1]*0.018
        best=None
        for ax in ([1,0,0],[-1,0,0],[0,0,1],[0,0,-1]):
            Lx=list(L);Lx[i]=L[i].copy();Lx[i][:3,:3]=L[i][:3,:3]@axis_angle(ax,math.radians(10))
            dd=np.linalg.norm(tip(Lx)-palm_center(apply_shift(R.fk(Lx),shift)))
            if best is None or dd<best[0]:best=(dd,ax)
        ax=best[1]
        def evaluate(deg):
            Lx=list(L);Lx[i]=L[i].copy();Lx[i][:3,:3]=L[i][:3,:3]@axis_angle(ax,math.radians(deg))
            P=R.skin('FPS_Gloves',apply_shift(R.fk(Lx),shift),SG,verts);s,_=signed(P,T);return Lx,float(-s.min() if (s<0).any() else 0.0),float(s[s>=0].min() if (s>=0).any() else 0.0)
        lo,hi=lim[k];_,pen0,gap0=evaluate(0)
        chosen=0
        if pen0>PEN:
            bestpen=(pen0,0)
            for deg in range(-2,lo-1,-2):
                _,pen,_=evaluate(deg)
                if pen<bestpen[0]:bestpen=(pen,deg)
                if pen<=PEN:break
            chosen=bestpen[1]
        elif not (trigger and n==2):
            chosen=0;bestgap=gap0
            for deg in range(2,hi+1,2):
                _,pen,gap=evaluate(deg)
                if pen>PEN:break
                if gap<bestgap-1e-5:bestgap=gap;chosen=deg  # only keep flexion that actually closes the gap
                elif gap>bestgap+0.003:break
                if gap<=GAP*.5:break
        L,pen,gap=evaluate(chosen)
        info.append({'bone':bn,'axis':ax,'delta_deg':chosen,'pen_m':pen,'gap_m':gap,'initial_pen_m':pen0,'initial_gap_m':gap0})
    result['fingers'][f'finger{n}']=info
wl=SG[:3,:3]@R.fk(L)[wrist][:3,:3]
result['standoff_world_m']=shift.tolist();result['standoff_wrist_local_m']=(wl.T@shift).tolist()
result['local_rotations']={R.names[i]:m_to_quat(L[i][:3,:3]/np.linalg.norm(L[i][:3,:3],axis=0)).tolist() for i in range(len(L)) if R.names[i].startswith(('finger','metacarpal')) and R.names[i].endswith('.'+side) and not np.allclose(L[i],start[i])}
out.write_text(json.dumps(result,indent=1));print(json.dumps({k:v for k,v in result.items() if k!='local_rotations'})[:3000])
