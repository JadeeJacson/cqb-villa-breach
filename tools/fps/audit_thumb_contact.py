#!/usr/bin/env python3
"""Thumb pad audit on actual CPU-skinned vertices and named grip surfaces.
Not bone-anchor error or proximity to arbitrary weapon parts. Nonfinite/missing data fail closed.
Usage: audit_thumb_contact.py DUMP_DIR FIXTURE_JSON OUT_JSON
"""
import argparse,json,pathlib
import numpy as np
from handlib import Rig,tris,signed

def evaluate(values,gates):
    failures=[]
    for k,limit in [('pad_min_gap_mm',gates['pad_min_gap_mm']),('pad_median_abs_distance_mm',gates['pad_median_abs_distance_mm']),('thumb_max_pen_mm',gates['thumb_max_pen_mm'])]:
        v=values.get(k)
        if not isinstance(v,(int,float)) or not np.isfinite(v) or v>limit:failures.append(k)
    if values.get('pad_vertices',0)<gates['pad_vertices_min']:failures.append('pad_vertices')
    return failures

def audit(dump,fixture):
    R=Rig(dump);out={'scope':'actual skinned thumb pad vs named contact mesh; no optical/production/hardware acceptance','samples':[],'failed':0}
    for s in R.H['samples']:
        if s['label']=='rest':continue
        pts=np.fromfile(pathlib.Path(dump)/f"{s['label']}-FPS_Gloves.f32",np.float32).reshape(-1,3)
        meshes=tris(dump,s)
        for side in 'RL':
            f=fixture['grips'][side];pad=np.array(f['pad_vertex_indices'],int);dom=R.mesh['FPS_Gloves']['dominant'];thumb=np.char.startswith(dom.astype(str),'finger1-')&np.char.endswith(dom.astype(str),'.'+side)
            targets=[m for m in meshes if m['path'].split('/')[-1] in f['target_mesh_names']]
            r={'label':s['label'],'side':side,'pad_vertices':len(pad)}
            if not targets or len(pad)==0 or not thumb.any() or not np.isfinite(pts).all():
                r['failures']=['missing_or_invalid_geometry']
            else:
                sd,_=signed(pts[pad],targets);all_sd,_=signed(pts[thumb],meshes)
                positive=sd[sd>=0]
                r.update(pad_min_gap_mm=float(positive.min()*1000) if len(positive) else 1e9,pad_median_abs_distance_mm=float(np.median(np.abs(sd))*1000),thumb_max_pen_mm=float(max(0,-all_sd.min())*1000))
                r['failures']=evaluate(r,fixture['gates'])
            out['samples'].append(r);out['failed']+=bool(r['failures'])
    if not out['samples']:out['failed']+=1
    out['passed']=out['failed']==0
    return out

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('dump');p.add_argument('fixture');p.add_argument('output');a=p.parse_args()
    report=audit(a.dump,json.loads(pathlib.Path(a.fixture).read_text(encoding="utf-8")));pathlib.Path(a.output).write_text(json.dumps(report,indent=2,allow_nan=False));print(json.dumps(report,allow_nan=False));return int(not report['passed'])
if __name__=='__main__':raise SystemExit(main())
