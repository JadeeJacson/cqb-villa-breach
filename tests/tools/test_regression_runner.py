"""No Godot required: prove that the external test gate fails closed."""
import importlib.util
from pathlib import Path
import unittest

SPEC = importlib.util.spec_from_file_location("runner", Path(__file__).resolve().parents[1] / "run_regression.py")
RUNNER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(RUNNER)


class GateTests(unittest.TestCase):
    GOOD = "[FOUNDATION] checks=108 failed=0\n"

    def test_complete_success(self):
        self.assertTrue(RUNNER.assess("foundation", 0, self.GOOD)["passed"])

    def test_zero_exit_script_error_is_failure(self):
        self.assertFalse(RUNNER.assess("foundation", 0, "SCRIPT ERROR: boom\n" + self.GOOD)["passed"])

    def test_zero_exit_parse_error_is_failure(self):
        self.assertFalse(RUNNER.assess("foundation", 0, "Parse Error: boom\n" + self.GOOD)["passed"])

    def test_missing_completion_is_failure(self):
        self.assertFalse(RUNNER.assess("foundation", 0, "OK first sample\n")["passed"])

    def test_duplicate_completion_is_failure(self):
        self.assertFalse(RUNNER.assess("foundation", 0, self.GOOD * 2)["passed"])

    def test_lost_coverage_is_failure(self):
        self.assertFalse(RUNNER.assess("foundation", 0, "[FOUNDATION] checks=1 failed=0")["passed"])

    def test_nonzero_exit_even_with_green_summary(self):
        self.assertFalse(RUNNER.assess("foundation", 2, self.GOOD)["passed"])

    def test_timeout_even_with_green_summary(self):
        self.assertFalse(RUNNER.assess("foundation", 0, self.GOOD, timed_out=True)["passed"])

    def test_failure_line_cannot_be_erased_by_summary(self):
        self.assertFalse(RUNNER.assess("foundation", 0, "[FAIL] first attempt\n" + self.GOOD)["passed"])

    def test_warnings_are_reported_separately(self):
        result = RUNNER.assess("foundation", 0, self.GOOD + "WARNING: fixture cleanup\n")
        self.assertTrue(result["passed"])
        self.assertEqual(result["warnings"], 1)
        self.assertEqual(result["engine_errors"], 0)

    def test_old_verify_coverage_is_not_current_coverage(self):
        self.assertFalse(RUNNER.assess("verify", 0, "[TEST] 断言 783 项，失败 0 项")["passed"])

    def test_failed_assertion(self):
        self.assertFalse(RUNNER.assess("foundation", 0, "[FOUNDATION] checks=108 failed=1")["passed"])

    def test_navigation_readiness_complete_protocol(self):
        self.assertTrue(RUNNER.assess("nav_ready", 0, "[NAV-READY] checks=29 failed=0")["passed"])

    def test_navigation_readiness_missing_coverage(self):
        self.assertFalse(RUNNER.assess("nav_ready", 0, "[NAV-READY] checks=28 failed=0")["passed"])

    def test_navigation_readiness_error_not_hidden_by_green_marker(self):
        self.assertFalse(RUNNER.assess("nav_ready", 0, "ERROR: real engine failure\n[NAV-READY] checks=29 failed=0")["passed"])

    def test_navigation_readiness_missing_completion(self):
        self.assertFalse(RUNNER.assess("nav_ready", 0, "")["passed"])


if __name__ == "__main__":
    unittest.main()
