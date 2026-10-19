#!/usr/bin/env python3
"""Audit the real continuous stage-3 capture log (capture.json written by fps_ak_reload_lab.gd).
Checks the recorded rules timeline, not pixels: event order, refusals, cancel/reset outcome,
conservation per frame, magazine continuity (reset frame excluded), IK/contact maxima.
Usage: audit_reload_capture.py CAPTURE_DIR OUT_JSON"""
import json,sys,math,pathlib,hashlib
d=pathlib.Path(sys.argv[1]);c=json.load(open(d/'capture.json'));fs=c['frame_states'];res={'checks':{},'values':{}}
ev=[e['event'] for e in c['events']]
res['checks']['events']=ev==['mag_release','mag_stow','mag_draw','mag_seat','reload_end','mag_release','mag_return','reload_abort']
hist=c['rules_history'];res['checks']['full_refused']=any((not h['ok']) and h['detail']=='magazine_full' for h in hist)
res['checks']['no_request_failures']=not c['request_failures'];res['checks']['no_solver_failures']=not c['solver_failures']
reset_frames={int(k) for k,v in c['actions'].items() if v['action']=='reset'}
consume=min(int(k) for k,v in c['actions'].items() if v['action']=='consume')
res['checks']['conservation']=all(f['rules']['total']==(73 if (f['frame']<consume or f['frame']>=min(reset_frames)) else 72) for f in fs)
step=0;worst=None
for a,b in zip(fs,fs[1:]):
    if b['frame'] in reset_frames:continue
    for k in a['mag_world']:
        s=math.dist(a['mag_world'][k],b['mag_world'][k])
        if s>step:step=s;worst=(b['frame'],k)
res['values']['mag_step_mm_30fps_max']=round(step*1000,2);res['values']['mag_step_worst']=worst
res['checks']['mag_step_30fps_le_60mm']=step<=0.060  # = R7 30mm@60Hz scaled to the 30 fps capture step
res['values']['support_goal_mm_max']=max(f['support_goal_error_m'] for f in fs)*1000
res['values']['R_contact_mm_max']=max(f['contact_error']['R'] for f in fs)*1000
res['checks']['support_goal_le_1mm']=res['values']['support_goal_mm_max']<=1.0;res['checks']['R_contact_le_1mm']=res['values']['R_contact_mm_max']<=1.0
res['checks']['ads_zero_while_reloading']=all(f['amount']==0.0 for f in fs if f['phase'] not in ('ready','ads'))
last=fs[-1]['rules'];res['checks']['reset_restores']=last['location']=={'A':'weapon','B':'pouch:1','C':'pouch:2'} and last['total']==73
res['values']['frames']=len(fs);res['values']['fps']=c['fps'];res['values']['frame_files']=len(list(d.glob('frame-*.png')))
res['checks']['all_frames_saved']=res['values']['frame_files']==len(fs)
res['passed']=all(res['checks'].values());res['capture_sha256']=hashlib.sha256((d/'capture.json').read_bytes()).hexdigest()
json.dump(res,open(sys.argv[2],'w'),indent=1);print(json.dumps(res))
