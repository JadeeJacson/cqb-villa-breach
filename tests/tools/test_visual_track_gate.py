"""Evidence parser tests only, not game acceptance."""
import importlib.util
import unittest
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("visual_gate", ROOT / "tests/replay_live/run_visual_isolated.py")
R = importlib.util.module_from_spec(spec)
spec.loader.exec_module(R)

class VisualGateTests(unittest.TestCase):
    marker = f"VISUAL-TRACK checks={R.EXPECTED_CHECKS} failed=0\n"
    def test_success(self): self.assertTrue(R.assess(0, self.marker)["passed"])
    def test_exit(self): self.assertFalse(R.assess(1, self.marker)["passed"])
    def test_missing(self): self.assertFalse(R.assess(0, "normal exit")["passed"])
    def test_duplicate(self): self.assertFalse(R.assess(0, self.marker * 2)["passed"])
    def test_partial(self): self.assertFalse(R.assess(0, self.marker.replace("4350", "4349"))["passed"])
    def test_failed(self): self.assertFalse(R.assess(0, self.marker.replace("failed=0", "failed=1"))["passed"])
    def test_hidden_failure(self): self.assertFalse(R.assess(0, "[VISUAL-FAIL] bad\n" + self.marker)["passed"])
    def test_engine_errors(self):
        for error in ["SCRIPT ERROR: x", "Parse Error: x", "Compile Error: x", "ERROR: x"]:
            with self.subTest(error=error): self.assertFalse(R.assess(0, error + "\n" + self.marker)["passed"])
    def test_timeout(self): self.assertFalse(R.assess(124, self.marker + "TIMEOUT")["passed"])
    def test_warnings_retained(self): self.assertEqual(R.assess(0, "WARNING: x\n" + self.marker)["warnings"], 1)
    def test_prefix_cannot_forge_completion(self): self.assertFalse(R.assess(0, "prefix " + self.marker)["passed"])

if __name__ == "__main__": unittest.main()
