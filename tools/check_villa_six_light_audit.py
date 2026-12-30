#!/usr/bin/env python3
"""QA instrument luminance only; no gameplay, whole-floor or hardware certification."""
from pathlib import Path
import argparse,json,hashlib,copy
from PIL import Image
LIGHTS=['LivingFloorLamp','EntrySconce','GallerySconce','StairSconceA','StairSconceB','GardenLow']
MODES=['off','current_balanced','current_low','candidate_balanced','candidate_low','removed_wall','front_candidate']
THRESHOLDS={'positive_control_min_linear_increment':.0001,'suppression_max_fraction_of_control':.02,'absolute_tolerance_floor':.00001,'front_min_increment_over_off':.0001}
def luminance(path):
 with Image.open(path) as im:
  if im.size!=(640,360):raise ValueError(f'invalid viewport {im.size}')
  pixels=list(im.convert('RGB').crop((128,72,512,288)).get_flattened_data())
 lut=[(x/255)/12.92 if x/255<=.04045 else ((x/255+.055)/1.055)**2.4 for x in range(256)]
 return sum(.2126*lut[r]+.7152*lut[g]+.0722*lut[b] for r,g,b in pixels)/len(pixels)
def evaluate(metrics):
 rows=[]
 for light in LIGHTS:
  m=metrics[light];off=m['off'];control=m['removed_wall']-off;tol=max(THRESHOLDS['absolute_tolerance_floor'],control*THRESHOLDS['suppression_max_fraction_of_control'])
  valid=control>THRESHOLDS['positive_control_min_linear_increment']
  original_leak=valid and all(m[k]-off>control*.5 for k in ['current_balanced','current_low'])
  suppressed=all(abs(m[k]-off)<=tol for k in ['candidate_balanced','candidate_low'])
  front=m['front_candidate']-off>THRESHOLDS['front_min_increment_over_off']
  rows.append({'light':light,'linear_luminance':m,'positive_control_increment':control,'tolerance':tol,'valid_receiver_control':valid,'current_balanced_and_low_leak_detected':original_leak,'candidate_balanced_and_low_suppressed':suppressed,'front_still_lit':front,'passed':valid and original_leak and suppressed and front})
 return rows
def main():
 p=argparse.ArgumentParser();p.add_argument('--captures',type=Path,required=True);p.add_argument('--report',type=Path,required=True);p.add_argument('--integrated',action='store_true');a=p.parse_args();meta=json.loads((a.captures/'captures.json').read_text(encoding="utf-8"));metrics={};hashes={}
 for light in LIGHTS:
  metrics[light]={}
  for mode in MODES:
   actual_mode={'current_balanced':'baseline_balanced','current_low':'baseline_low','candidate_balanced':'policy_balanced','candidate_low':'policy_low','front_candidate':'front_policy'}.get(mode,mode) if a.integrated else mode
   f=a.captures/f'{light}_{actual_mode}.png';metrics[light][mode]=luminance(f);hashes[f.name]=hashlib.sha256(f.read_bytes()).hexdigest()
 rows=evaluate(metrics);neg=[]
 for light in LIGHTS:
  for fixture,updates in [('unfixed_candidate',{'candidate_balanced':'current_balanced','candidate_low':'current_low'}),('dead_receiver',{'removed_wall':'off'}),('front_dark',{'front_candidate':'off'})]:
   m=copy.deepcopy(metrics)
   for dst,src in updates.items():m[light][dst]=m[light][src]
   rejected=not next(r for r in evaluate(m) if r['light']==light)['passed'];neg.append({'light':light,'fixture':fixture,'rejected':rejected})
 passed=meta['failed']==0 and all(r['passed'] for r in rows) and all(n['rejected'] for n in neg)
 report={'integrated_policy_not_manual_candidate':a.integrated,'scope':'central 60% linear light from explicit QA witness behind audited imported opaque mesh; not physical photometry or full-scene acceptance','thresholds':THRESHOLDS,'runtime_checks':meta['checks'],'runtime_failed':meta['failed'],'rows':rows,'negative_metric_fixtures':neg,'files_sha256':hashes,'passed':passed};a.report.write_text(json.dumps(report,indent=2)+'\n')
 for row in rows: print(row['light'], 'pass',row['passed'],'valid',row['valid_receiver_control'],'leak',row['current_balanced_and_low_leak_detected'],'suppressed',row['candidate_balanced_and_low_suppressed'],'front',row['front_still_lit'],'lum', {k:round(v,7) for k,v in row['linear_luminance'].items()})
 print('OVERALL',passed,'runtime_failed',meta['failed'],'negative',sum(n['rejected'] for n in neg),'/',len(neg))
 raise SystemExit(0 if passed else 1)
if __name__=='__main__':main()
