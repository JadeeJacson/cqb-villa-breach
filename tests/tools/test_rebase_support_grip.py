import sys,pathlib,unittest,numpy as np
sys.path.insert(0,str(pathlib.Path(__file__).resolve().parents[2]/'tools/fps'))
from rebase_support_grip import compose
from handlib import quat_to_m
class RebaseTests(unittest.TestCase):
 def test_clean_reference_recovers_target(self):
  r={'finger2-1.L':[.2,0,0,np.sqrt(.96)]};t={'finger2-1.L':[0,.3,0,np.sqrt(.91)]};q=compose(r,t)['finger2-1.L'];np.testing.assert_allclose(quat_to_m(r['finger2-1.L'])@quat_to_m(q),quat_to_m(t['finger2-1.L']),atol=1e-8)
 def test_forbids_right_or_wrist(self):
  for b in ['finger2-1.R','wrist.L']:
   with self.assertRaises(ValueError):compose({b:[0,0,0,1]},{b:[0,0,0,1]})
 def test_rejects_invalid_rotation(self):
  with self.assertRaises(ValueError):compose({'finger2-1.L':[0,0,0,1]},{'finger2-1.L':[0,0,0,0]})
