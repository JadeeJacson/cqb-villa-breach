#!/usr/bin/env python3
"""Evaluate frozen stage-3 hand gates (H1-H3) on audit_hand_surface.py output.
Usage: evaluate_stage3_hands.py GATES_JSON AUDIT_ADS_JSON OUT_JSON"""
import json,sys
g=json.load(open(sys.argv[1]))['hands'];a=json.load(open(sys.argv[2]));res={'gates':{},'values':{}}
S={s['label']:s for s in a['samples']}
def gap(side,ph):return S['ads']['sides'][side]['phalanges'].get(ph,{}).get('min_gap_m',1)
for lab in g['H1_samples']:
    for side in 'RL':
        v=S[lab]['sides'][side];res['values'][f'H1_{lab}_{side}']=[round(v['penetration_max_m']*1000,2),v['penetrating_vertices_over_1mm']]
        res['gates'][f'H1_{lab}_{side}']=v['penetration_max_m']*1000<=g['H1_pen_max_mm'] and v['penetrating_vertices_over_1mm']<=g['H1_verts_over_1mm_max']
L=S['ads']['sides']['L'];lim=g['H2_contact_gap_mm']/1000
long=[n for n in (2,3,4,5) if gap('L',f'finger{n}-3')<=lim];res['values']['H2_L_palm_gap_mm']=round(L['palm_min_gap_m']*1000,2);res['values']['H2_L_distal_contact']=long
res['gates']['H2_L']=L['palm_min_gap_m']*1000<=g['H2_L_palm_gap_mm'] and len(long)>=g['H2_L_long_fingers_in_contact_min']
rr=[n for n in (3,4,5) if gap('R',f'finger{n}-3')<=lim or gap('R',f'finger{n}-2')<=lim];res['values']['H2_R_contact']=rr;res['gates']['H2_R']=len(rr)>=g['H2_R_mid_ring_pinky_in_contact_min']
for lab in ('hip','ads'):
    for side in 'RL':
        v=S[lab]['sides'][side]['sleeve_cuff_radius_p10_ratio'];res['values'][f'H3_{lab}_{side}']=round(v,3);res['gates'][f'H3_{lab}_{side}']=v>=g['H3_cuff_p10_ratio_min']
res['passed']=all(res['gates'].values());res['failed']=[k for k,v in res['gates'].items() if not v]
json.dump(res,open(sys.argv[3],'w'),indent=1);print(json.dumps(res))
