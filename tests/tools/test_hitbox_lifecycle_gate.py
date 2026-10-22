"""Fail-closed evidence parser tests, not game acceptance."""
import importlib.util,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
spec=importlib.util.spec_from_file_location('hitbox_isolated',ROOT/'tests/hitbox_lifecycle/run_isolated.py')
R=importlib.util.module_from_spec(spec);spec.loader.exec_module(R)
class HitboxGateTests(unittest.TestCase):
    marker='HITBOX-LIFECYCLE checks=75 failed=0\n'
    def test_real_success_format(self):self.assertTrue(R.assess(0,self.marker)['passed'])
    def test_exit_nonzero_even_with_success_marker(self):self.assertFalse(R.assess(1,self.marker)['passed'])
    def test_engine_error_even_with_success_marker(self):
        for error in ['SCRIPT ERROR: bad','Parse Error: bad','Compile Error: bad','ERROR: bad']:
            with self.subTest(error=error):self.assertFalse(R.assess(0,error+'\n'+self.marker)['passed'])
    def test_missing_marker(self):self.assertFalse(R.assess(0,'normal engine exit')['passed'])
    def test_failed_check(self):self.assertFalse(R.assess(0,self.marker.replace('failed=0','failed=1'))['passed'])
    def test_duplicate_marker(self):self.assertFalse(R.assess(0,self.marker*2)['passed'])
    def test_partial_completion(self):self.assertFalse(R.assess(0,self.marker.replace('75','74'))['passed'])
    def test_unexpected_coverage(self):self.assertFalse(R.assess(0,self.marker.replace('75','76'))['passed'])
if __name__=='__main__':unittest.main()
