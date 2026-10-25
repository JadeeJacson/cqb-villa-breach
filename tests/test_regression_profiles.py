import importlib.util
from pathlib import Path
import unittest
spec=importlib.util.spec_from_file_location("regression",Path(__file__).with_name("run_regression.py"))
runner=importlib.util.module_from_spec(spec);spec.loader.exec_module(runner)
class Profiles(unittest.TestCase):
    def test_historical_geometry_fixtures(self):
        for name in ["verify","ops","buddy","intimidation"]:
            self.assertEqual(runner.villa_mode_for(name),"legacy")
    def test_runtime_keeps_shipped_map(self):
        for name in ["art_entry","level_definition","villa_art","nav_ready","compile","ui"]:
            self.assertEqual(runner.villa_mode_for(name),"runtime")
    def test_overrides_are_explicit(self):
        self.assertEqual(runner.villa_mode_for("verify","runtime"),"runtime")
        self.assertEqual(runner.villa_mode_for("art_entry","legacy"),"legacy")
    def test_tactical_replay_requires_full_new_coverage(self):
        self.assertTrue(runner.assess("tactical_replay",0,"[TACTICAL-REPLAY-DONE] checks=90 failures=0\n")["passed"])
        self.assertFalse(runner.assess("tactical_replay",0,"[TACTICAL-REPLAY-DONE] checks=83 failures=0\n")["passed"])
    def test_tactical_replay_rejects_engine_errors_despite_green_marker(self):
        text="[TACTICAL-REPLAY-DONE] checks=90 failures=0\nERROR: leaked render resources\n"
        self.assertFalse(runner.assess("tactical_replay",0,text)["passed"])
    def test_invalid_mode_rejected(self):
        with self.assertRaises(ValueError):runner.villa_mode_for("verify","typo")
    def test_mall_geometry_fixture_is_explicit(self):
        # 2026-10-25 三新图转正：verify 额外旁路北仓重定向（实跑老 depot_builder）；
        # ops 实跑老北仓守点局，同样要旁路。
        self.assertEqual(runner.compatibility_flags_for("verify"),["--legacy-villa","--legacy-mall","--legacy-depot"])
        self.assertEqual(runner.compatibility_flags_for("verify","runtime"),[])
        self.assertEqual(runner.compatibility_flags_for("ops"),["--legacy-villa","--legacy-depot"])
        self.assertEqual(runner.compatibility_flags_for("art_entry"),[])
    def test_incomplete_log_is_never_green(self):
        result=runner.assess("verify",0,"Godot Engine v4.7.2\n")
        self.assertFalse(result["passed"])
if __name__=="__main__":unittest.main()
