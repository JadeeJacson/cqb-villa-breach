#!/usr/bin/env python3
"""Fixed-vertex heel + centre contact against named lower wood, never nearest whole-palm point.
Usage: audit_support_palm.py DUMP OUT_JSON
Reports area gaps separately from full-palm penetration; this does not certify anatomy.
"""
import sys,json,pathlib,hashlib,numpy as np
from handlib import *
EXPECTED_GLOVE_VERTEX_SHA256="d52ea7e21665da1edf53c48cc14d8372d8d2b60aa1e357d537bbbfd298325a25"
HEEL=[1805,1809,794];CENTRE=[455,458,864,867,869,1586,1590,1591,1649]
def patch(sd):
 return {'vertices':len(sd),'min_gap_mm':float(max(0,sd.min())*1000),'median_abs_mm':float(np.median(np.abs(sd))*1000),'p90_abs_mm':float(np.percentile(np.abs(sd),90)*1000),'max_abs_mm':float(np.max(np.abs(sd))*1000),'max_pen_mm':float(max(0,-sd.min())*1000)}
def evaluate(heel,centre,palm):
 h=patch(heel);c=patch(centre);pen=float(max(0,-palm.min())*1000)
 heel_ok=h['min_gap_mm']<=3 and h['median_abs_mm']<=6 and h['max_abs_mm']<=12
 centre_ok=c['min_gap_mm']<=3 and c['median_abs_mm']<=6 and c['p90_abs_mm']<=10
 return {'heel':h,'centre':c,'palm_pen_mm':pen,'heel_pass':heel_ok,'centre_pass':centre_ok,'palm_pen_pass':pen<=3,'contact_pass':heel_ok and centre_ok and pen<=3}
def main():
 d=pathlib.Path(sys.argv[1]);r=Rig(d)
 assert hashlib.sha256((d/'rig-FPS_Gloves-vertex.f32').read_bytes()).hexdigest()==EXPECTED_GLOVE_VERTEX_SHA256,'fixed palm fixture requires the original glove vertex layout'
 dom=r.mesh['FPS_Gloves']['dominant'];pm=np.isin(dom,['wrist.L']+[f'metacarpal{k}.L' for k in range(1,5)]);report={'scope':'fixed heel/centre vertex patches vs WoodLowerHandguard; engineering screen not visual approval','fixture':{'heel_ids':HEEL,'centre_ids':CENTRE},'samples':[]}
 for s in r.H['samples']:
  if s['label']=='rest':continue
  P=np.fromfile(d/f"{s['label']}-FPS_Gloves.f32",np.float32).reshape(-1,3);wood=[m for m in tris(d,s) if m['path'].endswith('WoodLowerHandguard')]
  H,_=signed(P[HEEL],wood);C,_=signed(P[CENTRE],wood);A,_=signed(P[pm],wood);report['samples'].append({'label':s['label'],**evaluate(H,C,A)})
 pathlib.Path(sys.argv[2]).write_text(json.dumps(report,indent=2));print(json.dumps(report['samples']))
if __name__=='__main__':main()
