import importlib.util,json,unittest,hashlib
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
mod=importlib.util.spec_from_file_location('west',ROOT/'tools/villa_m1/build_west_furniture.py');west=importlib.util.module_from_spec(mod);mod.loader.exec_module(west)
class WestSpecTests(unittest.TestCase):
 def setUp(self):self.spec=west.build()
 def test_generated_spec_is_exact(self):self.assertEqual(self.spec,json.loads((ROOT/'data/levels/villa_west_furniture_m1.json').read_text(encoding="utf-8")))
 def test_dependencies_are_exact(self):
  for path,sha in self.spec['base_sha256'].items():self.assertEqual(sha,hashlib.sha256((ROOT/path).read_bytes()).hexdigest())
 def test_real_room_footprints(self):
  rooms={r['id']:r['bounds'] for r in json.loads((ROOT/'data/levels/villa_full_m1.json').read_text(encoding="utf-8"))['rooms']}
  for p in self.spec['props']:
   x,y,z=p['center'];w,h,d=p['size'];a,b,c,e=rooms[p['room']]
   self.assertGreaterEqual(x-w/2,a+.1);self.assertLessEqual(x+w/2,b-.1);self.assertGreaterEqual(z-d/2,c+.1);self.assertLessEqual(z+d/2,e-.1);self.assertAlmostEqual(y-h/2,0)
 def test_unique_solid_envelopes(self):self.assertEqual(len({p['id'] for p in self.spec['props']}),9)
 def test_stair_void_not_furnished(self):
  for p in self.spec['props']:
   if p['room']=='west.study':self.assertLess(p['center'][2]+p['size'][2]/2,-7.9)
 def test_all_six_entry_connections_kept(self):self.assertEqual(len(set(self.spec['door_portals'])),6)
if __name__=='__main__':unittest.main()
