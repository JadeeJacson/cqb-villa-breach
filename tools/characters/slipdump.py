import json,sys,numpy as np
fr=json.load(open(sys.argv[1]));seg=sys.argv[2];key=sys.argv[3] if len(sys.argv)>3 else 'pts'
P=np.array([f[key] for f in fr])
idx=[i for i,f in enumerate(fr) if f['seg']==seg]
for i in idx[1:]:
    for side in (0,2):
        S=P[i-1:i+1,side:side+2,:];lo=np.argmin(S[:,:,1],1)
        a=S[0,lo[0]];b=S[1,lo[1]]
        if a[1]<.012 and b[1]<.012 and lo[0]==lo[1]:
            d=np.linalg.norm((b-a)[[0,2]])
            if d>.002:
                x=fr[i]['x'];print(round(fr[i]['t'],2),'LR'[side//2],'heel' if lo[0]==0 else 'ball',round(d*100,2),'ph',round(x['ph'],2),{k[5:]:round(v,2) for k,v in x['w'].items() if v>.02},'st',x['st'],'off',[round(o,3) for o in x['off']],'lock',round(x['lock'],2))
