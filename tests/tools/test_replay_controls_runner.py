import importlib.util
from pathlib import Path
import unittest
P=Path(__file__).resolve().parents[1]/'replay_live/run_controls_isolated.py'
spec=importlib.util.spec_from_file_location('controls_runner',P);mod=importlib.util.module_from_spec(spec);spec.loader.exec_module(mod)
class ControlsGate(unittest.TestCase):
    good='REPLAY-CONTROLS checks=87 failed=0\n'
    def gate(self,text=None,code=0):return mod.assess(code,self.good if text is None else text,'REPLAY-CONTROLS',87)
    def test_valid(self):self.assertTrue(self.gate()['passed'])
    def test_missing(self):self.assertFalse(self.gate('')['passed'])
    def test_duplicate(self):self.assertFalse(self.gate(self.good*2)['passed'])
    def test_too_few(self):self.assertFalse(self.gate(self.good.replace('87','86'))['passed'])
    def test_unexpected_coverage(self):self.assertFalse(self.gate(self.good.replace('87','88'))['passed'])
    def test_failed(self):self.assertFalse(self.gate(self.good.replace('failed=0','failed=1'))['passed'])
    def test_nonzero(self):self.assertFalse(self.gate(code=1)['passed'])
    def test_timeout(self):self.assertFalse(self.gate(code=124)['passed'])
    def test_late_engine_error(self):self.assertFalse(self.gate(self.good+'ERROR: late\n')['passed'])
    def test_compile_error(self):self.assertFalse(self.gate(self.good+'Compile Error: bad\n')['passed'])
    def test_unicode_error(self):self.assertFalse(self.gate(self.good+'Unicode parsing error\n')['passed'])
    def test_fail_text(self):self.assertFalse(self.gate(self.good+'[FAIL] incomplete\n')['passed'])
    def test_warning_recorded(self):self.assertEqual(self.gate(self.good+'WARNING: test\n')['warnings'],1)
if __name__=='__main__':unittest.main()
