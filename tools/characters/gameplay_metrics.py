import json,sys,numpy as np
from collections import OrderedDict
fr=json.load(open(sys.argv[1]))
P=np.array([f['pts'] for f in fr]);R=np.array([f['rot'] for f in fr]);seg=[f['seg'] for f in fr]
dt=fr[1]['t']-fr[0]['t']
floor=0.0
out=OrderedDict()
# per-frame per-bone rotation change (deg)
dots=np.abs(np.sum(R[1:]*R[:-1],-1)).clip(0,1);dang=np.degrees(2*np.arccos(dots))  # (F-1,B)
pel=np.array([f['pelvis'] for f in fr])
for s in OrderedDict.fromkeys(seg):
    idx=np.array([i for i,x in enumerate(seg) if x==s])
    slip=0.0;cont_t=0
    for side in (0,2):
        S=P[idx][:,side:side+2,:];lo=np.argmin(S[:,:,1],1);pt=S[np.arange(len(S)),lo]
        c=pt[:,1]<floor+0.012
        d=np.linalg.norm(np.diff(pt[:,[0,2]],axis=0),axis=1);ok=c[1:]&c[:-1]&(lo[1:]==lo[:-1])
        slip+=float(d[ok].sum());cont_t+=int(ok.sum())
    i2=idx[idx>0]-1
    da=dang[i2]
    jerk=np.diff(pel[idx],3,axis=0)/dt**3
    out[s]={"sole_slip_cm":round(100*slip,1),"slip_cm_per_contact_s":round(100*slip/max(cont_t*dt,1e-6),2),
            "pen_mm":round(-1000*min(0,float(P[idx][:,:,1].min())),1),
            "max_bone_deg_per_frame":round(float(da.max()),1),"p99_bone_deg_per_frame":round(float(np.percentile(da.max(1),99)),1),
            "pelvis_jerk_rms":round(float(np.sqrt(np.mean(np.sum(jerk**2,1)))),1),
            "clips":sorted(set(fr[i]['move'] for i in idx)),"steps":fr[idx[-1]]['steps']-fr[idx[0]]['steps']}
json.dump(out,open(sys.argv[2],'w'),indent=1)
for k,v in out.items():print(k.ljust(16),{a:b for a,b in v.items() if a!='clips'})
