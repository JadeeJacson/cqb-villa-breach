#!/usr/bin/env python3
"""Whole-map initial furnishing, pinned procedural-city layout + asset-library catalog.
Requires the two source checkouts; no random whole-map retries. Does not change the game entry.
"""
import argparse,collections,hashlib,json,pathlib,sys
ROOT=pathlib.Path(__file__).resolve().parents[1]
from build_motel_ring import upstream,landing_endpoints,blob
PINS={'layout.py':'9c8228e030d55d8302ce4d7e5964644ce8b09df3','navcheck.py':'c5751c35905e20d3418a0603d99b6fb0c7e170b4'}
def build(city,catalog):
 Site,_,_=upstream(city)
 for name,sha in PINS.items():
  if blob(pathlib.Path(city)/'site'/name)!=sha:raise ValueError('unreviewed '+name)
 from layout import Catalog,Layout
 from navcheck import check_nav
 folder=ROOT/'data/levels/motel_ring';site=Site(json.loads((folder/'motel.site.json').read_text())).run();landing_endpoints(site)
 rules=json.loads((folder/'motel.layout-rules.json').read_text())
 for rid,layout in rules['room_overrides'].items():site.rooms[rid]['layout']=layout
 cat=Catalog(str(catalog))
 authored=json.loads((folder/'motel.authored-props.json').read_text())
 cat.kinds.update(authored['kinds'])
 lay=Layout(site,cat,rules,0).run()
 from layout import rect_of
 for record in authored['props']:
  item=record.copy();item['tier']=cat.tier(item['kind'])
  w,h,d=cat.size(item['kind']);item['body']=rect_of(item['position'][0],item['position'][2],w,d,item['yaw_deg']);item['clear']=[]
  lay.props.append(item)
 nav=check_nav(site,lay.props,cat,rules['defaults']);nav={k:v for k,v in nav.items() if not k.startswith('_')}
 props=lay.export();counts=collections.Counter(p['kind'] for p in props['props'])
 required={'beds':sum(counts[k] for k in ['bed_frame_oak_real','bed_single']),'toilets':counts['toilet'],'washbasins':counts['washbasin'],'showers':counts['motel_shower']}
 errors=lay.errors+nav['errors']
 for k,v in required.items():
  if v!=16:errors.append('required facility count '+k+': '+str(v))
 report={'stage':'furnished-preview-WIP','attempt':0,'scope':'Python layout and 2D clearance; not native Player/AI/combat acceptance','props':len(props['props']),'kinds':dict(counts),'required_facilities':required,'errors':errors,'warnings':lay.warnings+nav['warnings'],'navigation':nav}
 (ROOT/'docs/qa/motel-ring/furniture-checks.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
 if errors:raise SystemExit(json.dumps(report,ensure_ascii=False))
 (folder/'motel.props.json').write_text(json.dumps(props,ensure_ascii=False,indent=2)+'\n')
 allcat=json.loads(pathlib.Path(catalog).read_text());subset={'version':1,'kinds':{k:cat.spec(k) for k in sorted(counts)},'material_defs':allcat.get('material_defs',{})}
 for sp in subset['kinds'].values():
  for part in sp.get('parts',[]):
   if 'model' in part:
    part['model']='res://assets/motel_ring/'+part['model'].split('/')[-1];part.pop('lods',None)
 (ROOT/'assets/motel_ring/catalog.json').write_text(json.dumps(subset,ensure_ascii=False,indent=2)+'\n')
 print(json.dumps(report,ensure_ascii=False))
if __name__=='__main__':
 ap=argparse.ArgumentParser();ap.add_argument('--city-root',required=True);ap.add_argument('--catalog',required=True,help='merged base + residential + realism + realism_living catalogs');a=ap.parse_args();build(a.city_root,a.catalog)
