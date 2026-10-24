#!/usr/bin/env python3
"""Author a relaxed thumb resting along the near upper edge, not a full-width wrap.
Usage: pose_thumb_to_edge.py DUMP CLEAN_REFERENCE SHAPES OUTPUT_SHAPES REPORT
Rotation-only two-link reach + distal direction; no runtime optimization or finger scaling.
"""
import argparse,json,pathlib,numpy as np
from handlib import *
from rebase_support_grip import compose
def main():
 parser=argparse.ArgumentParser(description=__doc__)
 for name in ('dump','reference','shapes','out','report'):parser.add_argument(name)
 parser.add_argument('--target',type=float,nargs=3,default=[-.031,.094,-.273])
 parser.add_argument('--pole',type=float,nargs=3,default=[-.04,.095,-.235])
 parser.add_argument('--root-roll-deg',type=float,default=30.0)
 parser.add_argument('--weapon-origin',type=float,nargs=3,default=[0,1.4854,-.10344],help='world ADS weapon origin for the scoped isolated lab; never infer it from a previously shaped hand')
 args=parser.parse_args();author(args)
def author(args):
 dump,reference,shapes,out,report=args.dump,args.reference,args.shapes,args.out,args.report

 R=Rig(dump);S=R.sample('ads');L=R.local(S);SG=m34(S['skeleton_global']);ref=json.loads(pathlib.Path(reference).read_text(encoding="utf-8"))['reference_local_rotations'];data=json.loads(pathlib.Path(shapes).read_text(encoding="utf-8"));original=json.loads(pathlib.Path('assets/fps/ak/hands_v2/grip_shapes.json').read_text(encoding="utf-8"));names=[f'finger1-{k}.L' for k in (1,2,3)];ids=[R.idx[n] for n in names]
 # Begin from the restrained pre-preview authored thumb, not the overwrapped result.
 for n,i in zip(names,ids):L[i][:3,:3]=quat_to_m(ref[n])@quat_to_m(original['shapes']['grip_L'].get(n,[0,0,0,1]))
 def global_pose():return [SG@x for x in R.fk(L)]
 def align(a,b):
  a=a/np.linalg.norm(a);b=b/np.linalg.norm(b);v=np.cross(a,b);s=np.linalg.norm(v);c=np.clip(a@b,-1,1)
  return np.eye(3) if s<1e-8 and c>0 else axis_angle(v if s>1e-8 else [1,0,0],np.arctan2(s,c))
 def set_world(i,B):
  G=global_pose();parent=R.parent[i];P=SG[:3,:3] if parent<0 else G[parent][:3,:3];L[i][:3,:3]=P.T@B
 G=global_pose();A,B,C=[G[i][:3,3].copy() for i in ids];l1=np.linalg.norm(B-A);l2=np.linalg.norm(C-B)
 # Weapon runtime coordinates: thumb stays on the player's/left side. No opposite-side wrap.
 weapon_origin=np.array(args.weapon_origin);target=weapon_origin+np.array(args.target);direction=np.array([0,.25,-1.]);direction/=np.linalg.norm(direction)
 P=R.skin('FPS_Gloves',R.fk(L),SG);dom=R.mesh['FPS_Gloves']['dominant'];tip=dom==names[-1];offset=G[ids[-1]][:3,:3].T@(P[tip].mean(0)-C)
 end_basis=align(G[ids[-1]][:3,1],direction)@G[ids[-1]][:3,:3];want_C=target-end_basis@offset;u=want_C-A;distance=np.linalg.norm(u);u/=distance
 if not abs(l1-l2)+.001<distance<l1+l2-.001:raise ValueError('thumb target out of reach')
 pole=weapon_origin+np.array(args.pole);v=pole-A-u*((pole-A)@u);v/=np.linalg.norm(v);along=(l1*l1-l2*l2+distance*distance)/(2*distance);want_B=A+u*along+v*np.sqrt(max(0,l1*l1-along*along))
 set_world(ids[0],align(G[ids[0]][:3,1],want_B-A)@G[ids[0]][:3,:3]);G=global_pose();set_world(ids[1],align(G[ids[1]][:3,1],want_C-G[ids[1]][:3,3])@G[ids[1]][:3,:3]);set_world(ids[2],end_basis)
 roll=axis_angle([0,1,0],np.deg2rad(args.root_roll_deg));L[ids[0]][:3,:3]=L[ids[0]][:3,:3]@roll;L[ids[1]][:3,:3]=roll.T@L[ids[1]][:3,:3]
 targets={n:m_to_quat(L[i][:3,:3]).tolist() for n,i in zip(names,ids)};data['shapes']['grip_L'].update(compose(ref,targets));data['thumb_edge_preview']={'intent':'thumb rests on near upper handguard edge, no full-width wrap','target_weapon_m':(target-weapon_origin).tolist(),'status':'static preview; full-hand numerical audit and visual review required','authored_target':'docs/qa/fps-hands-feel/thumb-edge-authoring.json','root_roll_compensation_degrees':args.root_roll_deg};data['support_preview']['status']='WIP: thumb edge/contact numerically screened; close-up anatomy/skin not accepted as final';pathlib.Path(out).write_text(json.dumps(data,indent=1));G=global_pose();P=R.skin('FPS_Gloves',R.fk(L),SG);tip_points=P[tip]-weapon_origin
 result={'algorithm':'rotation-only analytic two-link reach; restrained source thumb; distal along guard; root axial roll counter-rotated at child to preserve distal pose','reference_local_rotations':{n:ref[n] for n in names},'target_local_rotations':targets,'target_tip_weapon_m':(target-weapon_origin).tolist(),'predicted_tip_centroid_weapon_m':tip_points.mean(0).tolist(),'tip_x_max_m':float(tip_points[:,0].max()),'tip_y_max_m':float(tip_points[:,1].max()),'tip_z_bounds_m':[float(tip_points[:,2].min()),float(tip_points[:,2].max())],'joint_reach_error_m':float(np.linalg.norm(G[ids[2]][:3,3]-want_C)),'root_roll_degrees':args.root_roll_deg,'pole_weapon_m':args.pole,'weapon_origin_world_m':args.weapon_origin,'scope':'three thumb rotations only; actual mixed-weight wrist/palm skin must be audited as well as the thumb; visual acceptance is separate'};pathlib.Path(report).write_text(json.dumps(result,indent=2));print(json.dumps({k:v for k,v in result.items() if 'rotations' not in k}))

if __name__=="__main__":main()
