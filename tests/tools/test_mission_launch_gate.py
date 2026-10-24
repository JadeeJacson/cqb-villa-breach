"""Negative evidence for the launch suite and isolated source-method fixture."""
import importlib.util
from pathlib import Path
import unittest
ROOT = Path(__file__).resolve().parents[2]
def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec);spec.loader.exec_module(mod);return mod
RUNNER = load('launch_regression', ROOT/'tests/run_regression.py')
ISOLATED = load('launch_isolated', ROOT/'tests/mission_launch/run_isolated.py')
class LaunchGateTests(unittest.TestCase):
    GOOD = '[MISSION-LAUNCH] checks=57 failed=0\n'
    def test_suite_registered(self):
        self.assertEqual(RUNNER.SPECS['mission_launch'][0], 'verify_mission_launch.gd')
    def test_valid_suite(self):
        self.assertTrue(RUNNER.assess('mission_launch', 0, self.GOOD)['passed'])
    def test_reject_partial_duplicate_error_nonzero_timeout(self):
        for code,text,timeout in [(0,'',False),(0,self.GOOD*2,False),(1,self.GOOD,False),
                (0,self.GOOD,True),(0,'SCRIPT ERROR: broken\n'+self.GOOD,False),
                (0,'[MISSION-LAUNCH] checks=56 failed=0',False),
                (0,'[MISSION-LAUNCH] checks=57 failed=1',False)]:
            with self.subTest(code=code,text=text,timeout=timeout):
                self.assertFalse(RUNNER.assess('mission_launch',code,text,timeout)['passed'])
    def test_fixture_uses_actual_method_body(self):
        source=(ROOT/'scripts/main.gd').read_text(encoding="utf-8")
        fixture=ISOLATED.fixture(source)
        for name in ('_on_menu_start','_mission_config','_reload_for_launch'):
            self.assertIn(ISOLATED.method(source,name).strip(), fixture)
    def test_partial_fixture_never_green(self):
        for code,text in [(0,''),(0,self.GOOD*2),(1,self.GOOD),(0,'ERROR: broken\n'+self.GOOD)]:
            self.assertFalse(ISOLATED.assess(code,text,'MISSION-LAUNCH',57)['passed'])
    def test_ready_snapshot_precedes_world_build(self):
        source=(ROOT/'scripts/main.gd').read_text(encoding="utf-8")
        ready=ISOLATED.method(source,'_ready')
        self.assertLess(ready.index('_prepared_config = _mission_config()'),ready.index('Missions.runtime_builder'))
        self.assertNotIn('pending_seed =',ISOLATED.method(source,'_enter_menu'))
if __name__=='__main__':unittest.main()