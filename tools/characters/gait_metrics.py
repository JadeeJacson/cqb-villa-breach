import json,sys,numpy as np
d=json.load(open(sys.argv[1]))
def ang(a,b):
    c=np.sum(a*b,-1)/np.linalg.norm(a,axis=-1)/np.linalg.norm(b,axis=-1);return np.degrees(np.arccos(np.clip(c,-1,1)))
out={}
for m,v in d.items():
    B={b:i for i,b in enumerate(v['bones'])};F=np.array(v['frames']);dt=v['dt'];vel=np.array(v['velocity'])
    P=lambda b:F[:,B[b],:]
    sp=np.linalg.norm(vel);fwd=vel/sp if sp>1e-6 else np.array([0,0,-1.])
    r={}
    # foot contact & slip: use ankle(foot) and ball(toe2-1); contact when lowest of the two within 1.2cm of global min
    slip=[];pen=[];steps=[]
    for s in 'LR':
        if 'heel.'+s in B:
            H=P('heel.'+s);Bl=P('ball.'+s);S=np.stack([H,Bl],1)
            lo=np.argmin(S[:,:,1],1);pt=S[np.arange(len(S)),lo];cont=pt[:,1]<0.008
            d=np.linalg.norm(np.diff(pt[:,[0,2]],axis=0),axis=1);ok=cont[1:]&cont[:-1]&(lo[1:]==lo[:-1])
            r['sole_slip_cm_per_cycle_'+s]=round(100*float(np.sum(d[ok]))/2.0,2)
            r['sole_pen_mm_'+s]=round(-1000*float(min(0,S[:,:,1].min())),1)
            r['sole_contact_frac_'+s]=round(float(cont.mean()),2)
        ank=P('foot.'+s);ball=P('toe2-1.'+s)
        low=np.minimum(ank[:,1],ball[:,1]);floor=low.min()
        c=low<floor+0.012
        hv=np.linalg.norm(np.diff(ball[:,[0,2]],axis=0),axis=1)/dt
        hva=np.linalg.norm(np.diff(ank[:,[0,2]],axis=0),axis=1)/dt
        cc=c[1:]&c[:-1]
        # slip: horizontal speed of the lower contact point during contact
        lowball=(ball[1:,1]<ank[1:,1]+0.0)
        spd=np.minimum(hv,hva)
        slip.append(float(np.sum(spd[cc])*dt)/2.0)  # per cycle (2 cycles sampled)
        r['contact_frac_'+s]=float(c.mean())
        r['ankle_min_y_'+s]=float(ank[:,1].min())
    r['slip_cm_per_cycle']=round(100*max(slip),2)
    pel=P('pelvis');hl=P('upperleg01.L');hr=P('upperleg01.R')
    r['pelvis_vert_cm']=round(100*np.ptp(pel[:,1]),2)
    lat=np.cross([0,1,0],fwd);lat=lat/np.linalg.norm(lat)
    rel=pel-np.outer(np.arange(len(pel))*dt,vel)
    r['pelvis_lateral_cm']=round(100*np.ptp(rel@lat),2)
    hip=hr-hl
    r['pelvis_list_deg']=round(float(np.ptp(np.degrees(np.arctan2(hip[:,1],np.linalg.norm(hip[:,[0,2]],axis=1))))),2)
    yaw=np.degrees(np.unwrap(np.arctan2(hip[:,0],hip[:,2])))
    r['pelvis_yaw_deg']=round(float(np.ptp(yaw)),2)
    for s in 'L':
        th=P('lowerleg01.'+s)-P('upperleg01.'+s);sh=P('foot.'+s)-P('lowerleg01.'+s)
        k=ang(th,sh);r['knee_min_deg']=round(float(k.min()),1);r['knee_max_deg']=round(float(k.max()),1)
        ft=P('toe2-1.'+s)-P('foot.'+s);a=ang(sh,ft);r['ankle_range_deg']=round(float(np.ptp(a)),1)
        toe=P('toe2-3.'+s)-P('toe2-1.'+s);r['toe_bend_range_deg']=round(float(np.ptp(ang(ft,toe))),1)
        kL=k
    th=P('lowerleg01.R')-P('upperleg01.R');sh=P('foot.R')-P('lowerleg01.R');kR=ang(th,sh)
    n=len(kL)//2;sh2=n//2
    r['symmetry_knee_rms_deg']=round(float(np.sqrt(np.mean((kL[:n]-np.roll(kR[:n],sh2))**2))),2)
    for b in ['spine02','head','wrist.R']:
        x=P(b)-np.outer(np.arange(len(pel))*dt,vel)
        r[b+'_vert_cm']=round(100*np.ptp(x[:,1]),2)
        j=np.diff(x,3,axis=0)/dt**3
        r[b+'_jerk_rms']=round(float(np.sqrt(np.mean(np.sum(j**2,1)))),1)
    j=np.diff(rel,3,axis=0)/dt**3;r['pelvis_jerk_rms']=round(float(np.sqrt(np.mean(np.sum(j**2,1)))),1)
    kj=np.diff(kL,3)/dt**3;r['knee_ang_jerk_rms']=round(float(np.sqrt(np.mean(kj**2))),0)
    out[m]=r
json.dump(out,open(sys.argv[2],'w'),indent=1) if len(sys.argv)>2 else None
keys=list(next(iter(out.values())).keys())
print('metric'.ljust(24)+''.join(m[:14].rjust(15) for m in out))
for k in keys:print(k.ljust(24)+''.join(str(out[m][k]).rjust(15) for m in out))
