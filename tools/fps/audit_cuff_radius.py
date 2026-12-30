#!/usr/bin/env python3
"""Same H3 radial measurement as audit_hand_surface, without the unrelated collision pass.
Usage: audit_cuff_radius.py DUMP OUTPUT. Frozen H3 >=0.70; no redefinition of the cohort.
"""
import json,pathlib,sys,numpy as np
from handlib import Rig

def audit(dump):
    R=Rig(dump);dom=R.mesh['FPS_Sleeves']['dominant'];rest=R.sample('rest')
    def radial(s,side):
        pts=np.fromfile(R.d/(s['label']+'-FPS_Sleeves.f32'),np.float32).reshape(-1,3);j=s['joints'];w=np.array(j['wrist.'+side][:3]);e=np.array(j['lowerarm01.'+side][:3]);axis=w-e;axis/=np.linalg.norm(axis)
        rel=pts-w;axial=rel@axis;radius=np.linalg.norm(rel-np.outer(axial,axis),axis=1);mask=(axial>-.045)&(axial<.005)&np.char.endswith(dom.astype(str),'.'+side)
        if not mask.any():raise ValueError('empty cuff cohort')
        return float(np.percentile(radius[mask],10))
    result={'scope':'H3 cuff radial screen only, not a visual/seam/collision acceptance','threshold':.70,'samples':[]}
    for s in R.H['samples']:
        if s['label']=='rest':continue
        for side in ['R','L']:
            ratio=radial(s,side)/radial(rest,side);result['samples'].append({'label':s['label'],'side':side,'p10_ratio':ratio,'passed':bool(np.isfinite(ratio) and ratio>=.70)})
    result['passed']=bool(result['samples']) and all(x['passed'] for x in result['samples'])
    return result
if __name__=='__main__':
    report=audit(sys.argv[1]);pathlib.Path(sys.argv[2]).write_text(json.dumps(report,indent=2));print(json.dumps(report));sys.exit(0 if report['passed'] else 1)
