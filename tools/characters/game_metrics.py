import json,sys,numpy as np
from collections import OrderedDict
fr=json.load(open(sys.argv[1]));P=np.array([f[sys.argv[2] if len(sys.argv)>2 else 'pts'] for f in fr]);R=np.array([f['rot'] for f in fr]);seg=[f['seg'] for f in fr]
def ang(a,b):return np.degrees(2*np.arccos(np.abs(np.sum(a*b,-1)).clip(0,1)))
out=OrderedDict()
for s in OrderedDict.fromkeys(seg):
    idx=np.array([i for i,x in enumerate(seg) if x==s])
    if len(idx)<10:continue
    slip=0;ct=0;fast=0
    for side in (0,2):
        S=P[idx][:,side:side+2,:];lo=np.argmin(S[:,:,1],1);pt=S[np.arange(len(S)),lo]
        c=pt[:,1]<.012;d=np.linalg.norm(np.diff(pt[:,[0,2]],axis=0),axis=1);ok=c[1:]&c[:-1]&(lo[1:]==lo[:-1])
        slip+=d[ok].sum();ct+=ok.sum();fast+=(d[ok]>.004).sum()
    r=R[idx]
    v=ang(r[1:],r[:-1])            # deg/frame per bone
    acc=np.abs(np.diff(v,axis=0))  # change of angular speed: jitter proxy
    legacc=acc[:,:6]
    # sign flips of per-frame knee-angle velocity = shake
    out[s]={"slip_cm_per_s_contact":round(100*slip/max(ct/60,1e-6),2),"slip_frames_gt4mm":int(fast),
            "leg_dv_p99":round(float(np.percentile(legacc.max(1),99)),2),"leg_dv_max":round(float(legacc.max()),2),
            "pen_mm":round(-1000*min(0,float(P[idx][:,:,1].min())),1)}
for k,v in out.items():print(k.ljust(18),v)
