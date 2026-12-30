"""Runner-level tests; no actual scene or GPU required."""
from pathlib import Path
import io
import os
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from unittest.mock import patch

from tools import run_visual_contracts as runner


class VisualContractRunnerTests(unittest.TestCase):
    case = runner.CASES[0]
    ok = {"exit_code": 0, "process_error": None}

    def verify(self, text, process=None):
        return runner.verify_marker(self.case, text, self.ok if process is None else process)

    def test_valid_marker_and_extra_stats(self):
        result = self.verify("Godot\nMALL_PBR_CONTRACT checks=79 failures=0 textures=24\n")
        self.assertEqual(result["status"], "passed")
        self.assertEqual(result["checks"], 79)

    def test_zero_checks(self):
        self.assertEqual(self.verify("MALL_PBR_CONTRACT checks=0 failures=0")["status"], "failed")

    def test_assertion_failures(self):
        self.assertEqual(self.verify("MALL_PBR_CONTRACT checks=79 failures=1")["status"], "failed")

    def test_wrong_or_missing_marker(self):
        self.assertEqual(self.verify("OTHER checks=100 failures=0")["status"], "failed")

    def test_duplicate_marker_is_not_success(self):
        self.assertEqual(self.verify("MALL_PBR_CONTRACT checks=79 failures=0\n"*2)["status"], "failed")

    def test_nonzero_process_exit_with_marker(self):
        self.assertEqual(self.verify("MALL_PBR_CONTRACT checks=79 failures=0", {"exit_code": 1})["status"], "failed")

    def test_timeout_with_marker_is_not_success(self):
        self.assertEqual(self.verify("MALL_PBR_CONTRACT checks=79 failures=0", {"exit_code": None, "process_error": "timeout"})["status"], "failed")

    def test_engine_error_with_success_marker(self):
        self.assertEqual(self.verify("SCRIPT ERROR: parser failure\nMALL_PBR_CONTRACT checks=79 failures=0")["status"], "failed")

    def test_ansi_and_warning(self):
        self.assertEqual(self.verify("\x1b[32mMALL_PBR_CONTRACT checks=79 failures=0\x1b[0m\nWARNING: example")["status"], "passed")

    def test_flags_and_profiles_isolated(self):
        with tempfile.TemporaryDirectory() as folder, patch.dict(os.environ, {"CQB_MALL_LEGACY_LOOK": "1", "CQB_MOTEL_SCAN_FINISH": "0"}):
            env = runner.child_env(Path(folder))
            self.assertNotIn("CQB_MALL_LEGACY_LOOK", env)
            self.assertNotIn("CQB_MOTEL_SCAN_FINISH", env)
            self.assertEqual(os.environ["CQB_MOTEL_SCAN_FINISH"], "0")
            self.assertTrue(Path(env["APPDATA"]).is_dir())
            self.assertTrue(Path(env["XDG_DATA_HOME"]).is_dir())

    def test_logged_timeout_preserves_output(self):
        with tempfile.TemporaryDirectory() as folder:
            log = Path(folder) / "timeout.log"
            outcome = runner.run_logged([sys.executable, "-u", "-c", "import time; print('started'); time.sleep(3)"], os.environ.copy(), log, 1)
            self.assertIn("timeout", outcome["process_error"])
            self.assertIn("started", log.read_text(encoding="utf-8"))
            self.assertIsNone(outcome["exit_code"])

    def test_missing_executable_is_logged(self):
        with tempfile.TemporaryDirectory() as folder:
            log = Path(folder) / "missing.log"
            outcome = runner.run_logged([str(Path(folder) / "missing-executable")], os.environ.copy(), log, 1)
            self.assertTrue(outcome["process_error"])
            self.assertIn("RUNNER", log.read_text(encoding="utf-8"))

    def test_list_only_day_no_godot(self):
        sink = io.StringIO()
        with redirect_stdout(sink), patch.object(runner, "locate_godot", side_effect=AssertionError("list must not start Godot")):
            self.assertEqual(runner.main(["--list", "--suite", "day"]), 0)
        self.assertEqual(len(sink.getvalue().splitlines()), 7)

    def test_script_and_scene_commands(self):
        with tempfile.TemporaryDirectory() as folder:
            base = Path(folder)
            commands = []
            def fake(command, env, log, timeout):
                commands.append(command)
                marker = runner.CASES[0].marker if "--script" in command else runner.CASES[-1].marker
                log.write_text(marker + " checks=1 failures=0\n", encoding="utf-8")
                return {"exit_code": 0, "process_error": None}
            with patch.object(runner, "run_logged", side_effect=fake):
                a = runner.run_case(runner.CASES[0], "godot", base, base, 1)
                b = runner.run_case(runner.CASES[-1], "godot", base, base, 1)
            self.assertEqual(a["status"], b["status"])
            self.assertEqual(a["status"], "passed")
            self.assertIn("--script", commands[0])
            self.assertNotIn("--script", commands[1])
            self.assertIn("--headless", commands[0])
            self.assertIn("--headless", commands[1])


if __name__ == "__main__":
    unittest.main()
