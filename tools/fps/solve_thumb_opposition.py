#!/usr/bin/env python3
"""Experimental rotation-only thumb opposition solver; named grip geometry, not palm-centre curl.
An offline candidate generator, NOT acceptance: only major weapon solids constrain the search.
No palm self-collision, thumb-web topology or anatomical joint limits are proven.
Independent full-mesh audit and multi-angle visual rejection are mandatory.
Usage: solve_thumb_opposition.py DUMP FIXTURE SIDE OUTPUT [--seed N]
"""
import argparse,json,pathlib,numpy as np
from scipy.optimize import differential_evolution,minimize
from handlib import Rig,m34,axis_angle,closest,signed,m_to_quat

def solve(dump,fixture,side,seed=20261020):
    R=Rig(dump);S=R.sample('ads');L=R.local(S);SG=m34(S['skeleton_global']);G=R.fk(L)
    from handlib import tris
    meshes=tris(dump,S);solids=[m for m in meshes if m['path'].split('/')[-1] in ['StampedReceiver','DustCover','BakeliteGrip','CurvedMagazineShell','WoodLowerHandguard','WoodUpperHandguard','WoodFixedStock','BarrelOutside','GasTubeOutside','RoundedTriggerGuard']];f=fixture['grips'][side];target=[m for m in meshes if m['path'].split('/')[-1] in f['target_mesh_names']];T=np.concatenate([m['T'] for m in target])
    dom=R.mesh['FPS_Gloves']['dominant'];ids=np.array(f['pad_vertex_indices'],int);pad=np.zeros(len(dom),bool);pad[ids]=True
    mask=np.char.startswith(dom.astype(str),'finger1-')&np.char.endswith(dom.astype(str),'.'+side)
    bones=[R.idx[f'finger1-{k}.{side}'] for k in (1,2,3)]
    # Base: flexion, opposition, modest axial rotation. Other joints: flexion with modest abduction.
    params=[(0,[1,0,0]),(0,[0,0,1]),(0,[0,1,0]),(1,[1,0,0]),(1,[0,0,1]),(2,[1,0,0])]
    bounds=[(-110,110),(-110,110),(-70,70),(-100,110),(-35,35),(-70,110)]
    lo=T.reshape(-1,3).min(0);hi=T.reshape(-1,3).max(0)
    # Contact patch position selected in actual grip frame, independent of candidate thumb transforms.
    aim=(lo+hi)/2
    if side=='R':aim=np.array([hi[0]+0.001,hi[1]-0.026,(lo[2]+hi[2])/2])
    else:aim=np.array([lo[0]-0.001,(lo[1]+hi[1])/2,(lo[2]+hi[2])/2])
    def pose(x):
        A=[m.copy() for m in L]
        for value,(j,ax) in zip(x,params):A[bones[j]][:3,:3]=A[bones[j]][:3,:3]@axis_angle(ax,np.deg2rad(value))
        return A
    calls=0
    def cost(x):
        nonlocal calls;calls+=1
        Gx=R.fk(pose(x));P=R.skin('FPS_Gloves',Gx,SG,pad);dist,Q=closest(P,T)
        # Broad pad contact rather than minimum-distance cheating; centroid discourages sideways misses.
        val=np.mean(np.minimum(dist,0.12)**2)*1e6+np.linalg.norm(P.mean(0)-aim)**2*2e5
        # Target solid penetration penalised on all thumb skin, not just the selected patch.
        allp=R.skin('FPS_Gloves',Gx,SG,mask);sd,_=signed(allp,solids);pen=np.maximum(-sd-0.0007,0)
        val+=np.mean(pen**2)*4e7+np.max(pen)**2*1e8
        val+=np.mean((x/90)**2)*0.03
        return val
    result=differential_evolution(cost,bounds,seed=seed,popsize=6,maxiter=42,tol=0.0005,polish=False,workers=1,updating='immediate')
    opt=minimize(cost,result.x,method='Powell',bounds=bounds,options={'maxiter':18,'xtol':0.1,'ftol':1e-5})
    x=opt.x if opt.fun<result.fun else result.x;A=pose(x);Gx=R.fk(A);P=R.skin('FPS_Gloves',Gx,SG,pad);sd,_=signed(P,target)
    rotations={R.names[b]:m_to_quat(A[b][:3,:3]).tolist() for b in bones}
    return {'status':'candidate_not_acceptance','side':side,'sample':'ads','seed':seed,'calls':calls,'degrees':x.tolist(),'objective':float(cost(x)),'pad_target_distances_mm':(np.percentile(sd,[0,25,50,90])*1000).tolist(),'local_rotations':rotations,'target_names':f['target_mesh_names'],'collision_solids':[m['path'].split('/')[-1] for m in solids]}

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('dump');p.add_argument('fixture');p.add_argument('side',choices=['R','L']);p.add_argument('output');p.add_argument('--seed',type=int,default=20261020);a=p.parse_args()
    r=solve(a.dump,json.loads(pathlib.Path(a.fixture).read_text(encoding="utf-8")),a.side,a.seed);pathlib.Path(a.output).write_text(json.dumps(r,indent=2));print(json.dumps({k:v for k,v in r.items() if k!='local_rotations'}))
if __name__=='__main__':main()
