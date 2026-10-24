"""Fast deterministic authoring checks; never a substitute for engine movement."""
import importlib.util, json, math, unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
mod=importlib.util.spec_from_file_location('b1gen',ROOT/'tools/villa_m1/build_basement_spec.py')
g=importlib.util.module_from_spec(mod);mod.loader.exec_module(g)
class BasementSpecTests(unittest.TestCase):
    def setUp(self):
        self.raw=(ROOT/'data/levels/villa_full_m1.json').read_bytes()
        self.s=g.generate(self.raw)
    def test_reproducible_output(self):
        self.assertEqual(self.s,json.loads((ROOT/g.OUT).read_text(encoding="utf-8")))
    def test_two_stairs_meet_profile(self):
        self.assertEqual(len(self.s['stairs']),2)
        for r in self.s['stairs']:
            a,b=r['start'],r['end'];run=math.hypot(a[0]-b[0],a[2]-b[2])
            self.assertLess(math.degrees(math.atan2(a[1]-b[1],run)),40)
            self.assertGreaterEqual(r['width'],1.4)
            self.assertAlmostEqual((a[1]-b[1])/r['steps'],3.2/19)
    def test_no_room_overlap(self):
        rooms=self.s['rooms']
        for i,a in enumerate(rooms):
            for b in rooms[i+1:]:
                x=min(a['bounds'][1],b['bounds'][1])-max(a['bounds'][0],b['bounds'][0])
                z=min(a['bounds'][3],b['bounds'][3])-max(a['bounds'][2],b['bounds'][2])
                self.assertFalse(x>1e-6 and z>1e-6,(a['id'],b['id']))
    def test_floor_patch_area_conserved(self):
        for p in self.s['replacements']:
            original=p['expected']; area=original['size'][0]*original['size'][2]
            rows=sum(r['size'][0]*r['size'][2] for r in p['rows'])
            a,b,c,d=p['hole']; c0,sz=original['center'],original['size']
            a=max(a,c0[0]-sz[0]/2); b=min(b,c0[0]+sz[0]/2)
            c=max(c,c0[2]-sz[2]/2); d=min(d,c0[2]+sz[2]/2)
            self.assertAlmostEqual(area,rows+(b-a)*(d-c),places=5)
    def test_all_doors_have_a_leaf_and_sweep_into_destination(self):
        portals={r['id']:r for r in self.s['portals']};rooms={r['id']:r for r in self.s['rooms']}
        self.assertEqual({p['id'] for p in portals.values() if p['kind']=='door'},{d['portal'] for d in self.s['doors']})
        for d in self.s['doors']:
            p=portals[d['portal']];b=rooms[p['to']]['bounds'];theta=math.radians(d['yaw_degrees']+90*d['open_sign'])
            tip=[d['hinge'][0]+math.cos(theta)*d['width'],d['hinge'][2]-math.sin(theta)*d['width']]
            self.assertTrue(b[0]-.25<=tip[0]<=b[1]+.25 and b[2]-.25<=tip[1]<=b[3]+.25,d['portal'])
    def test_stable_unique_ids_and_positive_boxes(self):
        for key in ['geometry','rooms','portals','anchors','routes','stairs']:
            ids=[x['id'] for x in self.s[key]];self.assertEqual(len(ids),len(set(ids)),key)
        for r in self.s['geometry']:
            self.assertTrue(all(math.isfinite(x) and x>0 for x in r['size']))
    def test_task_room_is_terminal_and_both_entries_connected(self):
        graph={r['id']:set() for r in self.s['rooms']}
        graph.update({'west.study':set(),'exterior.west':set()})
        for p in self.s['portals']:
            graph[p['from']].add(p['to']);graph[p['to']].add(p['from'])
        self.assertEqual(len(graph['b1.target']),1)
        visited=set();todo=['west.study']
        while todo:
            r=todo.pop()
            if r not in visited:visited.add(r);todo.extend(graph[r]-visited)
        self.assertEqual(visited,set(graph))
    def test_interior_area_and_underground_entry_route(self):
        area=sum((r['bounds'][1]-r['bounds'][0])*(r['bounds'][3]-r['bounds'][2]) for r in self.s['rooms'] if r['id']!='b1.lightwell')
        self.assertAlmostEqual(area,108)
        route=next(r for r in self.s['routes'] if r['id'].endswith('entry_to_entry'))
        self.assertIn('b1.a.arrival',route['via'])
if __name__=='__main__':unittest.main()
