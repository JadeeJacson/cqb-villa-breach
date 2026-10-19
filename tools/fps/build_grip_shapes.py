#!/usr/bin/env python3
"""Convert solve_hand_grip.py results into rotation-only delta shapes for fps_hand_pose.gd.
Usage: build_grip_shapes.py OUT_JSON name=DUMP_DIR:GRIP_JSON [name=...]
delta = baked_local^-1 * solved_local (post-multiplied in the engine, origins untouched)."""
import json,sys,pathlib,numpy as np
sys.path.insert(0,str(pathlib.Path(__file__).parent))
from handlib import Rig,quat_to_m,m_to_quat
out=pathlib.Path(sys.argv[1]);res={"format":"cqb-fps-hand-shapes-v1","shapes":{},"standoff_wrist_local_m":{},"sources":{}}
for arg in sys.argv[2:]:
    name,spec=arg.split('=',1);dump,grip=spec.split(':',1)
    R=Rig(dump);g=json.load(open(grip));S=R.sample(g['sample']);idx=R.idx
    shape={}
    for bone,q in g['local_rotations'].items():
        p=S['local_pose'][idx[bone]];A=quat_to_m(p[3:7]);B=quat_to_m(q)
        d=m_to_quat(A.T@B);d=d/np.linalg.norm(d)
        if d[3]<0:d=-d
        shape[bone]=[round(float(x),7) for x in d]
    res['shapes'][name]=shape
    if g.get('standoff_wrist_local_m') is not None and any(abs(x)>1e-9 for x in g['standoff_wrist_local_m']):
        res['standoff_wrist_local_m'][name]=[round(float(x),6) for x in g['standoff_wrist_local_m']]
    res['sources'][name]={"sample":g['sample'],"side":g['side'],"groups":g['groups'],"fingers":{k:[{kk:s[kk] for kk in ('bone','delta_deg','pen_m','gap_m')} for s in v] for k,v in g['fingers'].items()}}
out.parent.mkdir(parents=True,exist_ok=True);out.write_text(json.dumps(res,indent=1));print(out,{k:len(v) for k,v in res['shapes'].items()})
