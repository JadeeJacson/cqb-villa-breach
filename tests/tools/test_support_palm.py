import sys,pathlib,unittest,numpy as np
sys.path.insert(0,str(pathlib.Path(__file__).resolve().parents[2]/'tools/fps'))
from audit_support_palm import evaluate
class PalmContactTests(unittest.TestCase):
 def test_contact_both_patches(self):self.assertTrue(evaluate(np.array([.001,.003,.005]),np.ones(9)*.002,np.array([-.001,.001]))['contact_pass'])
 def test_nearest_point_cannot_hide_floating_heel(self):self.assertFalse(evaluate(np.array([.001,.022,.035]),np.ones(9)*.002,np.array([0.]))['contact_pass'])
 def test_centre_cannot_be_ignored(self):self.assertFalse(evaluate(np.ones(3)*.002,np.ones(9)*.018,np.array([0.]))['contact_pass'])
 def test_penetration_is_not_contact(self):self.assertFalse(evaluate(np.ones(3)*.002,np.ones(9)*.002,np.array([-.008]))['contact_pass'])
if __name__=='__main__':unittest.main()
