#!/usr/bin/env python3
"""Audit actual two-variant 360-frame capture; no drawing or source image changes.
Pixel gate covers stable ADS with >=1mm aperture margin, not all boundary transitions.
The physical red emitter is excluded by the complete projected lens rectangle.
"""
import argparse,pathlib,json,hashlib,sys
import numpy as np
from PIL import Image
p=argparse.ArgumentParser(description=__doc__);p.add_argument('frames',type=pathlib.Path);p.add_argument('report',type=pathlib.Path);a=p.parse_args()
d=json.loads((a.frames/'capture.json').read_text(encoding="utf-8"));issues=[];rows=[];hashes={};counts={0:0,1:0};max_contact=0.;distances=[]
for f in d['frame_states']:
 path=a.frames/('frame-%04d.png'%f['frame']);im=Image.open(path).convert('RGB');hashes[path.name]=hashlib.sha256(path.read_bytes()).hexdigest()
 if im.size!=(1280,720):issues.append({'frame':f['frame'],'reason':'wrong dimensions'})
 err=max(f['contact_error'].values());max_contact=max(max_contact,err)
 if err>.002:issues.append({'frame':f['frame'],'reason':'hand target error >2mm'})
 if abs(f['fov']-75)>1e-6:issues.append({'frame':f['frame'],'reason':'FOV changed'})
 if f['amount']!=1:continue
 distances.append(f['eye_distance_m'])
 if abs(f['eye_distance_m']-.127)>1e-6:issues.append({'frame':f['frame'],'reason':'eye-plane distance is not127mm'})
 sd=f['aperture_signed_distance_m'];kind='visible' if sd<=-.001 else 'outside' if sd>=.001 else None
 if kind is None:continue
 corners=np.array(f['lens_projected_corners']);lo=np.floor(corners.min(axis=0)-1).astype(int);hi=np.ceil(corners.max(axis=0)+1).astype(int)
 x0,y0=max(0,lo[0]),max(100,lo[1]);x1,y1=min(1280,hi[0]),min(632,hi[1])
 if x0>=x1 or y0>=y1:issues.append({'frame':f['frame'],'reason':'lens off available viewport'});continue
 ar=np.array(im,dtype=float)[y0:y1,x0:x1]
 m=(ar[:,:,0]>170)&(ar[:,:,0]>ar[:,:,1]*1.6)&(ar[:,:,0]>ar[:,:,2]*1.6);yy,xx=np.nonzero(m)
 error=None if not len(xx) else float(np.linalg.norm(np.array([xx.mean()+x0+.5,yy.mean()+y0+.5])-f['dot_projected']))
 passed=(len(xx)>0 and error<=1) if kind=='visible' else len(xx)==0
 counts[f['variant']]+=1
 rows.append({'frame':f['frame'],'variant':f['variant'],'case':kind,'red_pixels_in_lens':len(xx),'centroid_error_px':error,'roi_xyxy':[int(x0),int(y0),int(x1),int(y1)],'passed':bool(passed)})
 if not passed:issues.append({'frame':f['frame'],'reason':'rendered reticle presence or centroid','case':kind,'red_pixels':len(xx),'error_px':error})
if len(d['frame_states'])!=360 or len(list(a.frames.glob('frame-*.png')))!=360:issues.append({'reason':'not exactly360actualframes'})
if d.get('solver_failures'):issues.append({'reason':'IK solver failures','details':d['solver_failures']})
if any(n<50 for n in counts.values()):issues.append({'reason':'insufficient optical frames per variant','counts':counts})
r={'scope':__doc__,'frames':len(d['frame_states']),'pixel_tested_frames':len(rows),'variant_pixel_frames':counts,'max_contact_m':max_contact,'ads_eye_distance_range_m':[min(distances),max(distances)],'issues':issues,'records':rows,'frame_sha256':hashes,'passed':not issues}
a.report.write_text(json.dumps(r,indent=2));print(json.dumps({k:r[k] for k in ['passed','frames','pixel_tested_frames','variant_pixel_frames','max_contact_m','ads_eye_distance_range_m','issues']}));sys.exit(int(not r['passed']))
