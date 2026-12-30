#!/usr/bin/env python3
"""Measure explicit light-isolation witness cards; never a gameplay/FPS test."""
from pathlib import Path
import argparse,json,hashlib
from PIL import Image
LIGHTS=['UpperSconce','UpperGallery']
def luminance(path):
 with Image.open(path) as im:
  assert im.size==(640,360),('unexpected viewport',im.size)
  pixels=list(im.convert('RGB').crop((128,72,512,288)).getdata())
 def linear(x):
  x=x/255
  return x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4
 return sum(.2126*linear(r)+.7152*linear(g)+.0722*linear(b) for r,g,b in pixels)/len(pixels)
def evaluate(m):
 rows=[]
 for light in LIGHTS:
  get=lambda mode:m[light+'_back_'+mode]
  off=get('off');old=get('legacy');balanced=get('fixed_balanced');low=get('fixed_low');no_wall=get('no_wall')
  row={'light':light,'off_luminance':off,'legacy_luminance':old,'fixed_balanced_luminance':balanced,'fixed_low_luminance':low,'no_wall_luminance':no_wall,'legacy_leak_detected':old-off>.02,'balanced_restores_dark_baseline':abs(balanced-off)<.002,'low_restores_dark_baseline':abs(low-off)<.002,'removing_wall_restores_light':no_wall-off>.02,'front_fixed_luminance':m[light+'_front_fixed_balanced']}
  row['passed']=all(row[k] for k in ['legacy_leak_detected','balanced_restores_dark_baseline','low_restores_dark_baseline','removing_wall_restores_light']) and row['front_fixed_luminance']>.1
  rows.append(row)
 return rows

def main():
 p=argparse.ArgumentParser();p.add_argument('--captures',type=Path,required=True);p.add_argument('--report',type=Path,required=True);a=p.parse_args();metrics={};files={}
 for light in LIGHTS:
  for suffix in ['front_fixed_balanced','back_off','back_legacy','back_fixed_balanced','back_fixed_low','back_no_wall']:
   name=light+'_'+suffix;f=a.captures/(name+'.png');metrics[name]=luminance(f);files[f.name]=hashlib.sha256(f.read_bytes()).hexdigest()
 rows=evaluate(metrics);negative=[]
 for label,key,source in [('unfixed_shadow','back_fixed_balanced','back_legacy'),('missing_receiver_control','back_no_wall','back_off')]:
  fixture=metrics.copy()
  for light in LIGHTS:fixture[light+'_'+key]=metrics[light+'_'+source]
  rejected=not all(r['passed'] for r in evaluate(fixture));assert rejected,label;negative.append({'fixture':label,'rejected':rejected})
 report={'scope':'central60percent_linear_luminance_of_explicit_neutral_witness_not_full_gameplay','thresholds':{'legacy_and_no_wall_min_increment':.02,'fixed_max_absolute_delta':.002,'front_min_luminance':.1},'rows':rows,'passed':all(r['passed'] for r in rows),'negative_metrics_fixtures':negative,'files_sha256':files,'metrics':metrics}
 a.report.write_text(json.dumps(report,indent=2)+'\n');assert report['passed'],'isolation measurements failed';print(json.dumps({'passed':report['passed'],'lights':len(rows),'negative_fixtures':negative}))
if __name__=='__main__':main()
