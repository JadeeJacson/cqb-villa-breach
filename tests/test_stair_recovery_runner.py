"""Pure verdict tests: a partial/dirty green engine log cannot pass."""
from pathlib import Path
import importlib.util
import unittest

spec = importlib.util.spec_from_file_location('stair_runner', Path(__file__).with_name('run_stair_stall_hop.py'))
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)

class VerdictTests(unittest.TestCase):
    line = '[STAIR-STALL-HOP] checks=31 failed=0\n'
    def verdict(self, text=None, code=0):
        return runner.assess(code, self.line if text is None else text, 'STAIR-STALL-HOP', 31)['passed']
    def test_complete(self): self.assertTrue(self.verdict())
    def test_failed_exit(self): self.assertFalse(self.verdict(code=1))
    def test_timeout(self): self.assertFalse(self.verdict(code=124))
    def test_missing_marker(self): self.assertFalse(self.verdict(''))
    def test_duplicate_marker(self): self.assertFalse(self.verdict(self.line*2))
    def test_short_count(self): self.assertFalse(self.verdict(self.line.replace('31','30')))
    def test_failed_assertion(self): self.assertFalse(self.verdict(self.line.replace('failed=0','failed=1')))
    def test_warning(self): self.assertFalse(self.verdict(self.line+'WARNING: leaked playback\n'))
    def test_script_error(self): self.assertFalse(self.verdict(self.line+'SCRIPT ERROR: Invalid call\n'))
    def test_existing_operator_marker(self):
        self.assertTrue(runner.assess(0,'OPERATOR_DOOR_DONE checks=9 failures=0\n','OPERATOR_DOOR_DONE',9)['passed'])

if __name__ == '__main__': unittest.main()
