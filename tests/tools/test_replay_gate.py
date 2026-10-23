"""Replay evidence parser tests, NOT game acceptance."""
import importlib.util,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
spec=importlib.util.spec_from_file_location('replay_gate',ROOT/'tests/replay/run_isolated.py');R=importlib.util.module_from_spec(spec);spec.loader.exec_module(R)
class ReplayGateTests(unittest.TestCase):
    marker=f'REPLAY-CORE checks={R.EXPECTED_CHECKS} failed=0\n'
    def test_success(self):self.assertTrue(R.assess(0,self.marker)['passed'])
    def test_wrong_exit(self):self.assertFalse(R.assess(1,self.marker)['passed'])
    def test_missing_marker(self):self.assertFalse(R.assess(0,'normal exit')['passed'])
    def test_duplicate_marker(self):self.assertFalse(R.assess(0,self.marker*2)['passed'])
    def test_incomplete_coverage(self):self.assertFalse(R.assess(0,self.marker.replace(str(R.EXPECTED_CHECKS),str(R.EXPECTED_CHECKS-1)))['passed'])
    def test_failed_check(self):self.assertFalse(R.assess(0,self.marker.replace('failed=0','failed=1'))['passed'])
    def test_engine_errors(self):
        for error in ['SCRIPT ERROR: bad','Parse Error: bad','Compile Error: bad','Unicode parsing error: bad','ERROR: bad']:
            with self.subTest(error=error):self.assertFalse(R.assess(0,error+'\n'+self.marker)['passed'])
    def test_failure_line_not_hidden_by_marker(self):self.assertFalse(R.assess(0,'[FAIL] broken\n'+self.marker)['passed'])
    def test_lab_completion_separate_from_core(self):
        self.assertTrue(R.assess(0,'REPLAY-LAB checks=39 failed=0','REPLAY-LAB',39)['passed'])
        self.assertFalse(R.assess(0,'REPLAY-LAB checks=39 failed=0')['passed'])
    def test_render_requires_additional_checks(self):
        self.assertFalse(R.assess(0,'REPLAY-LAB checks=39 failed=0','REPLAY-LAB',41)['passed'])
        self.assertTrue(R.assess(0,'REPLAY-LAB checks=41 failed=0','REPLAY-LAB',41)['passed'])
    def test_warning_retained_not_claimed_error(self):
        r=R.assess(0,'WARNING: V-Sync unsupported\n'+self.marker)
        self.assertTrue(r['passed']);self.assertEqual(r['warnings'],1)
    def test_precision_marker_cannot_certify_core(self):
        self.assertTrue(R.assess(0,'REPLAY-PRECISION checks=39 failed=0','REPLAY-PRECISION',39)['passed'])
        self.assertFalse(R.assess(0,'REPLAY-PRECISION checks=39 failed=0')['passed'])
    def test_timeout(self):self.assertFalse(R.assess(124,'TIMEOUT\n')['passed'])
if __name__=='__main__':unittest.main()
