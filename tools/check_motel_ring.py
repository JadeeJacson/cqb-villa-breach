#!/usr/bin/env python3
"""Independent structural checks. NOT Godot nav, Player or combat acceptance."""
import argparse, collections, copy, json, pathlib, sys
ROOT=pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'tools'))
from build_motel_ring import upstream, guardrails, landing_endpoints

def reachable(level,start,blocked=()):
 adj=collections.defaultdict(set)
 for p in level['portals']:
  if p['id'] in blocked: continue
  adj[p['from']].add(p['to'])
  if p['bidirectional']: adj[p['to']].add(p['from'])
 seen={start};q=collections.deque([start])
 while q:
  for n in adj[q.popleft()]-seen: seen.add(n);q.append(n)
 return seen

def inspect(level,geometry,Grid):
 import numpy as np
 out={}; components={}; nodes={}; errors=[]
 for f in level['floors']:
  fid=f['id']; y=f['elevation']; g=Grid(-19,19,-16,22,res=.1)
  for slab in geometry['slabs']:
   if slab['floor']==fid and not slab.get('roof'):
    g.add_inside([slab['min'][0],slab['max'][0],slab['min'][2],slab['max'][2]],margin=.0)
  # Shrink free slab edges by radius: explicit outer safety strips and stair holes.
  for w in geometry['walls']+geometry['windows']:
   if w['floor']==fid and w['max'][1]>y+.25 and w['min'][1]<y+1.875:
    g.block([w['min'][0],w['max'][0],w['min'][2],w['max'][2]],.375)
  for stair in geometry['stairs']:
   if stair['upper_floor']==fid:g.block(stair['run'],.375)
  free=g.free(); labels,sizes=Grid.components(free)
  def node(x,z):
   j,i=g.cell(x,z)
   return int(labels[j,i]) if 0<=j<labels.shape[0] and 0<=i<labels.shape[1] else 0
  for anchor in level['anchors']:
   r=next(r for r in level['rooms'] if r['id']==anchor['room'])
   if r['floor']==fid:
    n=node(anchor['position'][0],anchor['position'][2]);nodes[anchor['id']]=(fid,n)
    if not n:errors.append('blocked exact anchor '+anchor['id'])
  # Each room has some structural standing area, not just a graph edge.
  for r in level['rooms']:
   if r['floor']!=fid:continue
   x0,x1,z0,z1=r['bounds']; mask=(g.X[None,:]>x0+.375)&(g.X[None,:]<x1-.375)&(g.Z[:,None]>z0+.375)&(g.Z[:,None]<z1-.375)
   if not (free&mask).any():errors.append('no standing cells '+r['id'])
  # Endpoints checked at the published feet coordinates, no nearest-cell snapping.
  for p in level['portals']:
   for end,room in [('start','from'),('end','to')]:
    r=next(r for r in level['rooms'] if r['id']==p[room])
    if r['floor']==fid and not node(p[end][0],p[end][2]):errors.append('blocked exact portal endpoint '+p['id']+' '+end)
  out[fid]={'resolution_m':.1,'components':len(sizes),'walkable_cells':int(free.sum())}
 return {'errors':errors,'floors':out,'scope':'unfurnished 2D structural grid, doors open; not 3D navigation, stairs traversal or combat'}

def main():
 ap=argparse.ArgumentParser();ap.add_argument('--city-root',required=True);a=ap.parse_args();Site,check,Grid=upstream(a.city_root)
 spec=json.loads((ROOT/'data/levels/motel_ring/motel.site.json').read_text(encoding="utf-8"));site=Site(spec).run();landing_endpoints(site);level=site.level_definition();geometry=site.geometry();guardrails(spec,geometry);report=check(site)
 checks=[]
 def test(name,value):checks.append({'name':name,'ok':bool(value)})
 test('upstream_structure_no_errors',not report['errors']);test('upstream_structure_no_warnings',not report['warnings'])
 test('16_guest_keys',sum(r['purpose']=='guest_room' for r in level['rooms'])==16)
 test('every_room_reachable_in_graph',len(reachable(level,'f1.apron'))==len(level['rooms']))
 for blocked in ['p.stairs.w','p.stairs.ne']:test('graph_works_without_'+blocked,len(reachable(level,'f1.apron',[blocked]))==len(level['rooms']))
 test('both_stairs_removed_disconnect_upper_negative_control','f2.e2' not in reachable(level,'f1.apron',['p.stairs.w','p.stairs.ne']))
 overlap=copy.deepcopy(spec);overlap['rooms'][1]['bounds']=overlap['rooms'][0]['bounds'];test('overlapping_rooms_rejected_negative_control',bool(check(Site(overlap).run())['errors']))
 small=copy.deepcopy(spec);small['portals'][0]['width']=.5;test('undersized_door_rejected_negative_control',bool(check(Site(small).run())['errors']))
 grid=inspect(level,geometry,Grid);test('unfurnished_exact_endpoints_and_standing_grid',not grid['errors'])
 # Rebuilding must reproduce checked-in data byte-for-byte in semantic JSON.
 test('source_matches_published_level',level==json.loads((ROOT/'data/levels/motel_ring/motel.level.json').read_text(encoding="utf-8")))
 test('source_matches_published_geometry',geometry==json.loads((ROOT/'data/levels/motel_ring/motel.geometry.json').read_text(encoding="utf-8")))
 result={'checks':checks,'check_count':len(checks),'failures':sum(not c['ok'] for c in checks),'grid':grid,'not_run_by_this_structural_suite':['Godot 4.7.2 compile/import','native LevelDefinition parser','3D navigation','real Player/Buddy','door open/closed/sweep physics','furnished clearance','sightline exposure analysis','rendering','Windows/RTX4060','complete task extraction']}
 path=ROOT/'docs/qa/motel-ring/python-checks.json';path.write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n');print(json.dumps(result,ensure_ascii=False));return result['failures']>0
if __name__=='__main__':raise SystemExit(main())
