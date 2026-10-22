#!/usr/bin/env python3
"""ADS-only near-edge thumb screen on actual dumped skin. Not anatomy/self-collision approval.
Usage: audit_thumb_edge.py DUMP OUT_JSON [--weapon-origin X Y Z]
Full-hand and mixed-weight palm gates must also pass; thumb-only clearance is insufficient.
"""
import argparse,hashlib,json,pathlib,numpy as np
from handlib import Rig,tris,signed,closest

def evaluate(centroid,max_x,min_wood_gap,max_pen):
 return {'near_side_only':bool(max_x<-.005),'upper_edge_region':bool(-.045<centroid[0]<-.020 and .080<centroid[1]<.104 and -.290<centroid[2]<-.250),'wood_contact':bool(min_wood_gap<=.003),'thumb_penetration':bool(max_pen<=.003)}

def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('dump');p.add_argument('out');p.add_argument('--weapon-origin',type=float,nargs=3,default=[0,1.4854,-.10344]);a=p.parse_args();R=Rig(a.dump);s=R.sample('ads')
 digest=hashlib.sha256((R.d/'rig-FPS_Gloves-vertex.f32').read_bytes()).hexdigest()
 if digest!='d52ea7e21665da1edf53c48cc14d8372d8d2b60aa1e357d537bbbfd298325a25':raise ValueError('unexpected original glove mesh')
 P=np.fromfile(R.d/'ads-FPS_Gloves.f32',np.float32).reshape(-1,3).astype(float);dom=R.mesh['FPS_Gloves']['dominant'];tip=P[dom=='finger1-3.L'];mask=np.isin(dom,[f'finger1-{k}.L' for k in (1,2,3)]);meshes=tris(R.d,s);wood=[m for m in meshes if m['path'].endswith(('WoodLowerHandguard','WoodUpperHandguard'))]
 if len(wood)!=2:raise ValueError('actual upper/lower wood pieces required')
 sd,_=signed(P[mask],meshes);pen=np.maximum(-sd,0);dist,_=closest(tip,np.concatenate([m['T'] for m in wood]));local=tip-np.array(a.weapon_origin);centroid=local.mean(0);g=evaluate(centroid,float(local[:,0].max()),float(dist.min()),float(pen.max()))
 report={'scope':'actual ADS CPU-skinned left thumb vs real prop triangles; fixed near-side spatial screen, not biological joint limits, self-collision or visual approval','glove_vertices_sha256':digest,'weapon_origin_world_m':a.weapon_origin,'tip_centroid_weapon_m':centroid.tolist(),'tip_max_x_weapon_m':float(local[:,0].max()),'tip_max_y_weapon_m':float(local[:,1].max()),'tip_wood_min_gap_mm':float(dist.min()*1000),'thumb_max_pen_mm':float(pen.max()*1000),'thumb_vertices_over_1mm':int((pen>.001).sum()),'gates':g,'passed':all(g.values())};pathlib.Path(a.out).write_text(json.dumps(report,indent=2));print(json.dumps(report))
if __name__=='__main__':main()
