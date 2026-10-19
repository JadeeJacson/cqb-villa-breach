#!/usr/bin/env python3
"""Surface audit of CPU-skinned glove+sleeve vertices against weapon/magazine triangles.
Measures skin surface, not bone anchors. Usage: audit_hand_surface.py DUMP_DIR OUT_JSON [LABELS,...]
Penetration = per-closed-mesh 3-ray parity (majority); depth = distance to nearest surface. It is an
engineering screen on the actual meshes, not a certified collision proof (open lens quad excluded).
"""
import sys,json,pathlib,numpy as np
sys.path.insert(0,str(pathlib.Path(__file__).parent));from handlib import *
d=pathlib.Path(sys.argv[1]);R=Rig(d);want=sys.argv[3].split(',') if len(sys.argv)>3 else None
gdom=R.mesh['FPS_Gloves']['dominant'];sdom=R.mesh['FPS_Sleeves']['dominant']
def load(label,name):return np.fromfile(d/f'{label}-{name}.f32',np.float32).reshape(-1,3).astype(float)
def cuff(sample,side,pts):
    j=sample['joints'];w=np.array(j['wrist.'+side][:3]);e=np.array(j['lowerarm01.'+side][:3]);ax=(w-e)/np.linalg.norm(w-e)
    rel=pts-w;axial=rel@ax;radial=np.linalg.norm(rel-np.outer(axial,ax),axis=1)
    m=(axial>-0.045)&(axial<0.005)&np.char.endswith(sdom.astype(str),'.'+side);return radial[m]
rest=next((s for s in R.H['samples'] if s['label']=='rest'),None)
report={'scope':'CPU linear-blend skinned glove/sleeve vertices vs actual weapon+magazine triangles; per-mesh parity penetration screen','samples':[]}
for s in R.H['samples']:
    if s['label']=='rest' or (want and s['label'] not in want):continue
    g=load(s['label'],'FPS_Gloves');sl=load(s['label'],'FPS_Sleeves');meshes=tris(d,s);res={'label':s['label'],'sides':{}}
    for side in ['R','L']:
        r={}
        if rest is not None:
            rr=cuff(s,side,sl);r0=cuff(rest,side,load('rest','FPS_Sleeves'))
            r['sleeve_cuff_radius_p10_ratio']=float(np.percentile(rr,10)/np.percentile(r0,10));r['sleeve_cuff_radius_p50_ratio']=float(np.median(rr)/np.median(r0))
        gm=np.char.endswith(gdom.astype(str),'.'+side);hand=g[gm];names=gdom[gm]
        if meshes:
            sd,_=signed(hand,meshes);pen=np.where(sd<0,-sd,0.0)
            r['penetration_max_m']=float(pen.max());r['penetration_p99_m']=float(np.percentile(pen,99));r['penetrating_vertices_over_1mm']=int((pen>0.001).sum());r['vertices']=int(len(hand))
            byb={}
            for n,pv in zip(names,pen):
                if pv>0.001:byb[str(n)]=round(max(byb.get(str(n),0.0),float(pv)),5)
            r['penetration_by_bone_m']=dict(sorted(byb.items(),key=lambda x:-x[1]))
            fing={}
            for f in range(1,6):
                for k in (1,2,3):
                    t=names==f'finger{f}-{k}.{side}'
                    if t.any():fing[f'finger{f}-{k}']={'min_gap_m':float(max(sd[t].min(),0.0)),'max_pen_m':float(pen[t].max())}
            r['phalanges']=fing
            palm=np.isin(names,[f'metacarpal{k}.{side}' for k in range(1,5)]+[f'wrist.{side}'])
            r['palm_min_gap_m']=float(max(sd[palm].min(),0.0));r['palm_max_pen_m']=float(pen[palm].max())
        res['sides'][side]=r
    res['contact_error_m']=s.get('contact_error');report['samples'].append(res)
pathlib.Path(sys.argv[2]).write_text(json.dumps(report,indent=1))
for s in report['samples']:
    for k,v in s['sides'].items():print(s['label'],k,'pen_max_mm=%.1f n>1mm=%s cuff_p10=%.2f palm_pen_mm=%.1f'%(v.get('penetration_max_m',0)*1000,v.get('penetrating_vertices_over_1mm'),v.get('sleeve_cuff_radius_p10_ratio',0),v.get('palm_max_pen_m',0)*1000),{a:round(b*1000,1) for a,b in list(v.get('penetration_by_bone_m',{}).items())[:8]})
