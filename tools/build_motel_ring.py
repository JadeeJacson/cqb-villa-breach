#!/usr/bin/env python3
"""Motel source -> existing procedural-city Site pipeline. No generator vendoring."""
import argparse, hashlib, importlib.util, json, pathlib, sys
ROOT=pathlib.Path(__file__).resolve().parents[1]
PINS={'sitegen.py':'526de84a88a22d18e10133a8ad3b4e5df0649169','sitecheck.py':'d707e6f80832c708c63d8ab92bbeb2c5c5743816','navgrid.py':'90d88805b1a2326d1e2efe7145ddae6ef63e6e25'}
def blob(p):
 b=p.read_bytes(); return hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
def upstream(city):
 folder=pathlib.Path(city)/'site'
 for name,sha in PINS.items():
  if blob(folder/name)!=sha: raise ValueError('unreviewed upstream version: '+name)
 sys.path.insert(0,str(folder))
 from sitegen import Site
 from sitecheck import check
 from navgrid import Grid
 return Site,check,Grid

def landing_endpoints(site):
 # Published upper endpoints belong on the existing landing slab, not within the
 # .375m inflated hole edge. Upstream .4m leaves only .025m raster margin.
 for p in site.portals:
  if p["kind"]!="stairs":continue
  st=next(x for x in site.stairs if x["id"]==p["id"])
  axis=0 if st["ascend"].endswith("x") else 2
  p["start"][axis]=round(p["start"][axis]+(.2 if st["ascend"].startswith("-") else -.2),4)
  p["end"][axis]=round(p["end"][axis]+(-.3 if st["ascend"].startswith("-") else .3),4)

def guardrails(s,g):
 rail=s['gallery_guardrails']; x0,x1,z0,z1=rail['rect']; t=rail['thickness']; y=next(f['elevation'] for f in s['floors'] if f['id']==rail['floor']); h=rail['height']
 for ident,mn,mx in [('n',[x0,y,z0-t/2],[x1,y+h,z0+t/2]),('s',[x0,y,z1-t/2],[x1,y+h,z1+t/2]),('w',[x0-t/2,y,z0],[x0+t/2,y+h,z1]),('e',[x1-t/2,y,z0],[x1+t/2,y+h,z1])]:
  g['walls'].append({'id':'gallery.rail.'+ident,'floor':rail['floor'],'part':'rail','exterior':True,'portal':None,'rooms':[],'min':mn,'max':mx})

def main():
 ap=argparse.ArgumentParser();ap.add_argument('--city-root',required=True);ap.add_argument('--out',type=pathlib.Path,default=ROOT/'data/levels/motel_ring');a=ap.parse_args()
 Site,check,_=upstream(a.city_root)
 source=ROOT/'data/levels/motel_ring/motel.site.json'; spec=json.loads(source.read_text(encoding="utf-8"));site=Site(spec).run();landing_endpoints(site);report=check(site)
 if report['errors']: raise SystemExit(json.dumps(report,ensure_ascii=False))
 geo=site.geometry();guardrails(spec,geo)
 a.out.mkdir(parents=True,exist_ok=True)
 for suffix,data in [('level',site.level_definition()),('geometry',geo),('structure-report',report)]:
  (a.out/f'motel.{suffix}.json').write_text(json.dumps(data,ensure_ascii=False,separators=(',',':'))+'\n')
 print(json.dumps(report['summary'],ensure_ascii=False))
if __name__=='__main__': main()
