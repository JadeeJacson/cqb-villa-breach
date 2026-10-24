#!/usr/bin/env python3
"""Compose AK support deltas from a CLEAN reference and absolute authored targets.
Usage: rebase_support_grip.py FIXTURE INPUT_SHAPES OUTPUT_SHAPES
Never infer a clean reference from an evaluator that may already have layered the grip.
"""
import json,sys,pathlib,numpy as np
from handlib import quat_to_m,m_to_quat
def compose(reference,targets):
 out={}
 for bone,q in targets.items():
  if not bone.endswith('.L') or not bone.startswith(('finger','metacarpal')):raise ValueError('support hand only')
  r=np.asarray(reference[bone],float);t=np.asarray(q,float)
  if r.shape!=(4,) or t.shape!=(4,) or not np.isfinite(np.r_[r,t]).all() or min(np.linalg.norm(r),np.linalg.norm(t))<.99:raise ValueError('invalid rotation')
  q=m_to_quat(quat_to_m(r/np.linalg.norm(r)).T@quat_to_m(t/np.linalg.norm(t)));q/=np.linalg.norm(q);out[bone]=q.tolist()
 return out
if __name__=='__main__':
 fixture,src,out=sys.argv[1:];f=json.loads(pathlib.Path(fixture).read_text(encoding="utf-8"));data=json.loads(pathlib.Path(src).read_text(encoding="utf-8"));data['shapes']['grip_L'].update(compose(f['reference_local_rotations'],f['target_local_rotations']));pathlib.Path(out).write_text(json.dumps(data,indent=1))
