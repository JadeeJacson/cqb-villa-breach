"""Independent conservative 2-D spatial checks, NOT an engine nav/visual certificate.
Inspired by procedural-city's inflated-obstacle BFS, with negative controls.
"""
import json,math,sys,copy,unittest
from collections import deque
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
D=json.loads((ROOT/'data/levels/depot_reset.json').read_text(encoding="utf-8"));K=json.loads((ROOT/'data/art/depot_reset_recipes.json').read_text(encoding="utf-8"))['kinds']

def obstacles(d):
 out=[]
 def add(sz,p,yaw=0):
  if p[1]+sz[1]/2<.15 or p[1]-sz[1]/2>1.7:return
  c,s=abs(math.cos(yaw)),abs(math.sin(yaw));hx=(c*sz[0]+s*sz[2])/2;hz=(s*sz[0]+c*sz[2])/2
  out.append((p[0]-hx,p[0]+hx,p[2]-hz,p[2]+hz))
 for w in d['wall_boxes']:add(w['size'],w['position'])
 for p in d['props']:
  r=K[p['kind']];theta=p['yaw'];c,s=math.cos(theta),math.sin(theta)
  for part in r['parts']:
   if 'box' in part:sz=part['box']
   elif 'cyl' in part:sz=[part['cyl'][0]*2,part['cyl'][1],part['cyl'][0]*2]
   else:continue
   if sz[1]<=.03 or p['kind']=='monitor':continue
   q=part['pos'];pos=[p['position'][0]+c*q[0]+s*q[2],p['position'][1]+q[1],p['position'][2]-s*q[0]+c*q[2]];add(sz,pos,theta)
 for a in d['anchors']:
  if a['id'].startswith('evidence_'):
   pos=a.get('stand_position',[a['position'][0],0,a['position'][2]-1.05])
   add([.8,.9,.65],[pos[0],.45,pos[2]])
 return out

def blocked(pt,obs,r=.375):
 x,z=pt
 return any(a-r<x<b+r and c-r<z<e+r for a,b,c,e in obs)
def grid(d):
 obs=obstacles(d);step=.25;nx=192;nz=176
 free={(i,j) for i in range(2,nx-2) for j in range(2,nz-2) if not blocked((-24+(i+.5)*step,-20+(j+.5)*step),obs)}
 def cell(p):return (int((p[0]+24)/step),int((p[2]+20)/step))
 start=cell(next(a['position'] for a in d['anchors'] if a['id']=='player'));seen={start} if start in free else set();q=deque(seen)
 while q:
  i,j=q.popleft()
  for n in [(i+1,j),(i-1,j),(i,j+1),(i,j-1)]:
   if n in free and n not in seen:seen.add(n);q.append(n)
 bad=[a['id'] for a in d['anchors'] if cell(a['position']) not in seen]
 return dict(free=len(free),reachable=len(seen),unreachable=bad)
class Tests(unittest.TestCase):
 def test_no_overlap_rooms(self):
  rooms=D['rooms']
  for i,a in enumerate(rooms):
   for b in rooms[i+1:]:
    x=min(a['bounds'][1],b['bounds'][1])-max(a['bounds'][0],b['bounds'][0]);z=min(a['bounds'][3],b['bounds'][3])-max(a['bounds'][2],b['bounds'][2]);self.assertFalse(x>1e-5 and z>1e-5,(a['id'],b['id']))
 def test_anchors_clear(self):
  obs=obstacles(D)
  for a in D['anchors']:self.assertFalse(blocked((a['position'][0],a['position'][2]),obs),a['id'])
 def test_all_anchor_reach(self):self.assertEqual(grid(D)['unreachable'],[])
 def test_negative_blocked_start(self):
  d=copy.deepcopy(D);d['wall_boxes'].append(dict(size=[3,3,3],position=[-13,1.5,21]));self.assertIn('player',grid(d)['unreachable'])
 def test_negative_sealed_office(self):
  d=copy.deepcopy(D);d['wall_boxes'].append(dict(size=[.5,3,6],position=[13.2,1.5,-11]));self.assertIn('enemy_o',grid(d)['unreachable'])
 def test_stable_ids(self):
  for key in ['rooms','portals','anchors','props']:self.assertEqual(len(D[key]),len({x['id'] for x in D[key]}))
 def test_independent_rng(self):
  from generate import stream
  before=stream(4,'enemies').sample(range(100),10);stream(4,'clutter').random();self.assertEqual(before,stream(4,'enemies').sample(range(100),10))
 def test_entries(self):self.assertEqual(len([x for x in D['anchors'] if x['role']=='entry']),3)
 def test_safe_enemy_candidates(self):
  starts=[x['position'] for x in D['anchors'] if x['role'] in ['player_start','buddy_start']]
  for a in D['anchors']:
   if a['id'].startswith('enemy_'):
    for p in starts:self.assertGreater(math.dist(a['position'],p),9)
 def test_no_unknown_props(self):
  for p in D['props']:self.assertIn(p['kind'],K)
if __name__=='__main__':
 if '--report' in sys.argv:print(json.dumps(grid(D),ensure_ascii=False));sys.argv.remove('--report')
 unittest.main()
