#!/usr/bin/env python3
"""Audit actual 240-frame ADS lab capture. No illustrated or synthetic frames.
Pixel gate covers clearly aligned and clearly outside-eye-box frames only.
It does not certify skin contact, optical physics, motion taste or production gameplay.
"""
import argparse,json,pathlib,hashlib,sys
import numpy as np
from PIL import Image
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('frames',type=pathlib.Path);p.add_argument('report',type=pathlib.Path);a=p.parse_args();data=json.loads((a.frames/'capture.json').read_text(encoding="utf-8"));records=[];issues=[];hashes={}
 for f in data['frame_states']:
  path=a.frames/('frame-%04d.png'%f['frame']);im=Image.open(path)
  if im.size!=(1280,720):issues.append({'frame':f['frame'],'reason':'wrong dimensions'})
  hashes[path.name]=hashlib.sha256(path.read_bytes()).hexdigest()
  if max(f['contact_error'].values())>.002:issues.append({'frame':f['frame'],'reason':'contact exceeds2mm'})
  if f['amount']!=1:continue
  off=float(np.linalg.norm(f['eye_offset']));kind='aligned' if off<.015 else 'outside' if off>=.030 else None
  if kind is None:continue
  pixel=np.asarray(im.convert('RGB'),dtype=float)[345:375,625:655]
  mask=(pixel[:,:,0]>170)&(pixel[:,:,0]>pixel[:,:,1]*1.6)&(pixel[:,:,0]>pixel[:,:,2]*1.6);y,x=np.nonzero(mask)
  error=None if not len(x) else float(np.linalg.norm([x.mean()+625.5-640,y.mean()+345.5-360]))
  passed=(len(x)>0 and error<=1) if kind=='aligned' else len(x)==0
  records.append({'frame':f['frame'],'case':kind,'red_pixels':len(x),'centroid_error_px':error,'passed':passed})
  if not passed:issues.append({'frame':f['frame'],'reason':'rendered reticle presence/centroid'})
 if data.get('solver_failures'):issues.append({'reason':'IK solver failures'})
 if len(data['frame_states'])!=240 or len(list(a.frames.glob('frame-*.png')))!=240:issues.append({'reason':'not exactly240frames'})
 if len(records)<100:issues.append({'reason':'insufficient optical frames'})
 result={'scope':__doc__,'frames':len(data['frame_states']),'pixel_tested_frames':len(records),'issues':issues,'records':records,'frame_sha256':hashes,'passed':not issues};a.report.write_text(json.dumps(result,indent=2));print(json.dumps({'passed':result['passed'],'frames':result['frames'],'pixel_tested_frames':len(records),'issues':len(issues)}));return int(not result['passed'])
if __name__=='__main__':sys.exit(main())
