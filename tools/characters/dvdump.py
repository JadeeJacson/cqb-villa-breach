import json,sys,numpy as np
fr=json.load(open(sys.argv[1]));seg=sys.argv[2]
idx=[i for i,f in enumerate(fr) if f['seg']==seg]
R=np.array([fr[i]['rot'] for i in idx])
def ang(a,b):return np.degrees(2*np.arccos(np.abs(np.sum(a*b,-1)).clip(0,1)))
v=ang(R[1:],R[:-1]);acc=np.abs(np.diff(v,axis=0))[:,:6].max(1)
for j in np.argsort(-acc)[:int(sys.argv[3]) if len(sys.argv)>3 else 12]:
    f=fr[idx[j+1]];x=f['x']
    print(round(f['t'],3),round(acc[j],1),'ph',round(x['ph'],2),{k[5:]:round(w,2) for k,w in x['w'].items() if w>.03},x['st'],[round(o,3) for o in x['off']])
