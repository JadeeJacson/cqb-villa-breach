"""The M870 suite must fail closed, including exit-0 engine errors."""
import unittest
from run_regression import assess, compatibility_flags_for, SPECS

class M870Gate(unittest.TestCase):
    green = 'M870_ACTION_DONE checks=60 failed=0\n'
    def verdict(self, text, code=0, **kwargs):
        return assess('m870_action_machine', code, text, **kwargs)['passed']
    def test_green(self): self.assertTrue(self.verdict(self.green))
    def test_exit_zero_script_error(self): self.assertFalse(self.verdict('SCRIPT ERROR: invalid dictionary access\n' + self.green))
    def test_missing_marker(self): self.assertFalse(self.verdict(''))
    def test_duplicate_marker(self): self.assertFalse(self.verdict(self.green * 2))
    def test_undercoverage(self): self.assertFalse(self.verdict(self.green.replace('60', '59')))
    def test_failed_assertion(self): self.assertFalse(self.verdict(self.green.replace('failed=0', 'failed=1')))
    def test_nonzero_exit(self): self.assertFalse(self.verdict(self.green, 1))
    def test_timeout(self): self.assertFalse(self.verdict(self.green, timed_out=True))
    def test_no_legacy_map_override(self): self.assertEqual(compatibility_flags_for('m870_action_machine'), [])
    def test_previous_suite_retained(self): self.assertIn('m870_fps_arms', SPECS)

if __name__ == '__main__': unittest.main()
