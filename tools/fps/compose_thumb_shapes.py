#!/usr/bin/env python3
"""Compose offline thumb solution onto existing rotation deltas, not onto rest.
Usage: compose_thumb_shapes.py OLD_SHAPES START_DUMP OUTPUT SOLUTION_JSON...
START_DUMP must be sampled with OLD_SHAPES. Leaves all non-thumb channels untouched.
"""
import json,pathlib,sys,numpy as np
from handlib import Rig,quat_to_m,m_to_quat

def compose(source,dump,out,solutions):
    data=json.loads(pathlib.Path(source).read_text(encoding="utf-8"));R=Rig(dump)
    for file in solutions:
        solution=json.loads(pathlib.Path(file).read_text(encoding="utf-8"));key='grip_'+solution['side'];s=R.sample(solution['sample'])
        for bone,q in solution['local_rotations'].items():
            assert bone.startswith('finger1-') and bone.endswith('.'+solution['side'])
            old=quat_to_m(data['shapes'][key].get(bone,[0,0,0,1]));start=quat_to_m(s['local_pose'][R.idx[bone]][3:7]);target=quat_to_m(q)
            delta=m_to_quat(old@start.T@target);delta/=np.linalg.norm(delta)
            if delta[3]<0:delta=-delta
            data['shapes'][key][bone]=[round(float(x),8) for x in delta]
        data.setdefault('thumb_sources',{})[key]={'solver':pathlib.Path(file).name,'seed':solution['seed'],'sample':solution['sample'],'target_names':solution['target_names'],'status':'candidate_requires_surface_and_visual_acceptance'}
    pathlib.Path(out).write_text(json.dumps(data,indent=1))
if __name__=='__main__':compose(*sys.argv[1:4],sys.argv[4:])
