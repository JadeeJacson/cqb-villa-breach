import hashlib,importlib.util,json,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
s=importlib.util.spec_from_file_location('exteriorgen',ROOT/'tools/villa_m1/build_exterior_furniture.py');gen=importlib.util.module_from_spec(s);s.loader.exec_module(gen)
class ExteriorSpec(unittest.TestCase):
 def setUp(self):self.s=json.loads((ROOT/'data/levels/villa_exterior_furniture_m1.json').read_text(encoding="utf-8"))
 def test_reproducible(self):self.assertEqual(gen.build(),self.s)
 def test_dependencies(self):
  self.assertEqual(len(self.s['base_sha256']),4)
  for p,h in self.s['base_sha256'].items():self.assertEqual(hashlib.sha256((ROOT/p).read_bytes()).hexdigest(),h,p)
 def test_ten_unique(self):self.assertEqual(len(self.s['props']),10);self.assertEqual(len({r['id'] for r in self.s['props']}),10)
 def test_original_supported_platforms(self):
  rooms={r['id']:r for f in ['villa_full_m1.json','villa_service_runtime.json'] for r in json.loads((ROOT/'data/levels'/f).read_text(encoding="utf-8"))['rooms']}
  for r in self.s['props']:
   x0,x1,z0,z1=rooms[r['room']]['bounds'];x,y,z=r['position'];w,h,d=r['size']
   self.assertGreater(x-w/2,x0+.11);self.assertLess(x+w/2,x1-.11);self.assertGreater(z-d/2,z0+.11);self.assertLess(z+d/2,z1-.11)
   self.assertEqual(y,3.4 if r['room']=='upper.terrace' else 0)
 def test_actual_B1_stair_void_untouched(self):
  for r in self.s['props']:
   if r['room']!='exterior.west':continue
   x,y,z=r['position'];w,h,d=r['size']
   self.assertTrue(x+w/2<=-10.85 or x-w/2>=-9.05 or z+d/2<=-14 or z-d/2>=-6.7)
 def test_no_blueprint_extension(self):self.assertTrue(all(r['kind'] in ['table','bench','planter'] for r in self.s['props']))
if __name__=='__main__':unittest.main()
