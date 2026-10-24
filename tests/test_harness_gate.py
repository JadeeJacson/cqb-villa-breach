"""Completion gates reject a shortened or damaged comprehensive-harness run."""
import importlib.util
from pathlib import Path
import unittest
spec = importlib.util.spec_from_file_location('regression', Path(__file__).with_name('run_regression.py'))
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)
class HarnessGate(unittest.TestCase):
    def test_complete_contract(self):
        self.assertTrue(runner.assess('harness_contract', 0, '[HARNESS-CONTRACT] checks=31 failed=0')['passed'])
    def test_shortened_contract(self):
        self.assertFalse(runner.assess('harness_contract', 0, '[HARNESS-CONTRACT] checks=30 failed=0')['passed'])
    def test_missing_completion(self):
        self.assertFalse(runner.assess('harness_contract', 0, 'OK all checks so far')['passed'])
    def test_engine_error(self):
        self.assertFalse(runner.assess('harness_contract', 0, 'SCRIPT ERROR: sample\n[HARNESS-CONTRACT] checks=31 failed=0')['passed'])
    def test_nonzero_exit(self):
        self.assertFalse(runner.assess('harness_contract', 1, '[HARNESS-CONTRACT] checks=31 failed=0')['passed'])
    def test_failure_line(self):
        self.assertFalse(runner.assess('harness_contract', 0, '[FAIL] sample\n[HARNESS-CONTRACT] checks=31 failed=0')['passed'])
    def test_duplicate_completion(self):
        self.assertFalse(runner.assess('harness_contract', 0, '[HARNESS-CONTRACT] checks=31 failed=0\n[HARNESS-CONTRACT] checks=31 failed=0')['passed'])
    def test_original_comprehensive_minimum_unchanged(self):
        self.assertEqual(runner.SPECS['verify'][2], 802)
        self.assertFalse(runner.assess('verify', 0, '[TEST] 断言 801 项，失败 0 项')['passed'])
if __name__ == '__main__':
    unittest.main()
