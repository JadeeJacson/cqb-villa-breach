import hashlib, importlib.util, json, math, unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
SPEC=ROOT/'data/levels/villa_upper_furniture_m1.json'
spec=importlib.util.spec_from_file_location('uppergen',ROOT/'tools/villa_m1/build_upper_furniture.py')
mod=importlib.util.module_from_spec(spec);spec.loader.exec_module(mod)
class UpperSpec(unittest.TestCase):
 def setUp(self):self.s=json.loads(SPEC.read_text(encoding="utf-8"));self.base=json.loads((ROOT/'data/levels/villa_full_m1.json').read_text(encoding="utf-8"))
 def test_reproducible(self):self.assertEqual(self.s,mod.build())
 def test_dependencies(self):
  self.assertEqual(len(self.s['base_sha256']),3)
  for p,h in self.s['base_sha256'].items():self.assertEqual(hashlib.sha256((ROOT/p).read_bytes()).hexdigest(),h,p)
 def test_twenty_unique(self):self.assertEqual(len(self.s['props']),20);self.assertEqual(len({r['id'] for r in self.s['props']}),20)
 def test_measured_original_rooms(self):
  rooms={r['id']:r for r in self.base['rooms']}
  for r in self.s['props']:
   self.assertEqual(r['position'][1],3.4)
   self.assertTrue(all(v>0 for v in r['size']))
   a=math.radians(r['yaw']);c,s=math.cos(a),math.sin(a);x0,x1,z0,z1=rooms[r['room']]['bounds']
   for x in [-r['size'][0]/2,r['size'][0]/2]:
    for z in [-r['size'][2]/2,r['size'][2]/2]:
     px=r['position'][0]+c*x+s*z;pz=r['position'][2]-s*x+c*z
     self.assertGreater(px,x0+.11);self.assertLess(px,x1-.11);self.assertGreater(pz,z0+.11);self.assertLess(pz,z1-.11)
 def test_imported_north_not_duplicated(self):self.assertFalse(any(r['room']=='upper.north_bedroom' for r in self.s['props']))
 def test_seven_rooms(self):self.assertEqual(len({r['room'] for r in self.s['props']}),7)
if __name__=='__main__':unittest.main()
