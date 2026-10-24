"""Fail-closed reporting for the optional native lifecycle suite."""
import importlib.util
import unittest
from pathlib import Path

PATH = Path(__file__).resolve().parents[1] / "replay_live/run_visual_isolated.py"
SPEC = importlib.util.spec_from_file_location("visual_lifecycle_runner", PATH)
RUNNER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(RUNNER)


class LifecycleGate(unittest.TestCase):
    GOOD = "VISUAL-TRACK checks=23 failed=0\n"

    def test_good_lifecycle(self):
        self.assertTrue(RUNNER.assess(0, self.GOOD, 23)["passed"])

    def test_default_retains_full_compatibility_count(self):
        self.assertFalse(RUNNER.assess(0, self.GOOD)["passed"])
        self.assertTrue(RUNNER.assess(0, "VISUAL-TRACK checks=4350 failed=0\n")["passed"])

    def test_partial(self):
        self.assertFalse(RUNNER.assess(0, "VISUAL-TRACK checks=22 failed=0\n", 23)["passed"])

    def test_unexpected_count(self):
        self.assertFalse(RUNNER.assess(0, "VISUAL-TRACK checks=24 failed=0\n", 23)["passed"])

    def test_nonzero(self):
        self.assertFalse(RUNNER.assess(1, self.GOOD, 23)["passed"])

    def test_timeout(self):
        self.assertFalse(RUNNER.assess(124, self.GOOD, 23)["passed"])

    def test_duplicate_marker(self):
        self.assertFalse(RUNNER.assess(0, self.GOOD * 2, 23)["passed"])

    def test_missing_marker(self):
        self.assertFalse(RUNNER.assess(0, "", 23)["passed"])

    def test_failure(self):
        self.assertFalse(RUNNER.assess(0, "VISUAL-TRACK checks=23 failed=1\n", 23)["passed"])

    def test_engine_errors(self):
        for error in ("SCRIPT ERROR: invalid instance", "Parse Error: bad syntax", "Compile Error: nope", "ERROR: invalid payload"):
            with self.subTest(error=error):
                self.assertFalse(RUNNER.assess(0, self.GOOD + error + "\n", 23)["passed"])

    def test_failure_without_nonzero_marker(self):
        self.assertFalse(RUNNER.assess(0, self.GOOD + "[VISUAL-FAIL] late failure\n", 23)["passed"])


if __name__ == "__main__":
    unittest.main()
