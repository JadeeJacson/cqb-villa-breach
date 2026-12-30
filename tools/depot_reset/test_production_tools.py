"""Unit tests for the harness, not fake acceptance of production actors."""
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
from production_fixture import configure, preflight, make_fixture, REQUIRED
from run_production_check import evaluate, START, END

PROJECT = '[application]\nconfig/name="original"\nrun/main_scene="original.tscn"\n\n[autoload]\nGameState="*res://original.gd"\n'

class ToolsTests(unittest.TestCase):
    def test_correct_godot_setting(self):
        out = configure(PROJECT)
        self.assertIn('config/custom_user_dir_name="VillaBreachDepotResetLab"', out)
        self.assertNotIn('config/custom_user_dir=', out)
        self.assertEqual(out.split('[autoload]')[1], PROJECT.split('[autoload]')[1])

    def test_idempotent_and_replaces_old_settings(self):
        text = PROJECT.replace('[application]', '[application]\nconfig/use_custom_user_dir=false\nconfig/custom_user_dir_name="old"\nconfig/custom_user_dir="wrong"')
        out = configure(text)
        self.assertEqual(configure(out), out)
        self.assertEqual(out.count('config/use_custom_user_dir='), 1)
        self.assertNotIn('"old"', out)

    def test_requires_application_section(self):
        with self.assertRaises(ValueError): configure('[autoload]\n')

    def test_partial_repository_rejected_without_copy(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)/'source'; root.mkdir()
            out = Path(tmp)/'copy'
            (root/'project.godot').write_text(PROJECT)
            with self.assertRaisesRegex(ValueError, 'preflight failed'): make_fixture(root,out)
            self.assertFalse(out.exists())
            self.assertEqual((root/'project.godot').read_text(encoding="utf-8"), PROJECT)

    def test_overlap_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for out in (root, root/'child', root.parent):
                with self.assertRaisesRegex(ValueError, 'overlap'): make_fixture(root,out)

    def populate(self,root):
        for rel in REQUIRED:
            path=root/rel;path.parent.mkdir(parents=True,exist_ok=True);path.write_text('fixture')
        (root/'project.godot').write_text(PROJECT)
        for name,key in [('manifest.json','modules'),('animations.json','clips')]:
            path=root/'assets/characters/hold'/name;path.parent.mkdir(parents=True,exist_ok=True)
            resource=path.parent/'authored.fixture';resource.write_bytes(b'unit-test-only')
            entry={'path':resource.name,'sha256':hashlib.sha256(resource.read_bytes()).hexdigest()}
            path.write_text(json.dumps({key:[entry] if key=='modules' else {'ready_idle':entry}}))

    def test_copy_preserves_source_and_excludes_caches(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)/'source';root.mkdir();self.populate(root)
            cache=root/'.godot';cache.mkdir();(cache/'fake').write_text('cache')
            out=Path(tmp)/'copy';make_fixture(root,out)
            self.assertEqual((root/'project.godot').read_text(encoding="utf-8"),PROJECT)
            self.assertEqual((out/'project.godot').read_text(encoding="utf-8"),configure(PROJECT))
            self.assertFalse((out/'.godot').exists())

    def test_manifest_hash_mismatch_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);self.populate(root)
            (root/'assets/characters/hold/authored.fixture').write_bytes(b'changed')
            self.assertTrue(any('changed authored resource' in s for s in preflight(root)))

    def test_manifest_escape_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);self.populate(root)
            (root/'assets/characters/hold/manifest.json').write_text(json.dumps({'modules':[{'path':'../../../../outside'}]}))
            self.assertTrue(any('outside source tree' in s for s in preflight(root)))

    def test_exit_zero_does_not_hide_errors(self):
        for line in ['SCRIPT ERROR: failed','ERROR: bone -1','USER ERROR: failed','SHADER ERROR: failed']:
            self.assertIn('engine_error_in_log',evaluate(0,START+'\n'+line+'\n'+END,True))

    def test_smoke_requires_end_and_start(self):
        self.assertIn('missing_smoke_markers',evaluate(0,START,True))
        self.assertIn('missing_smoke_markers',evaluate(0,END,True))
        self.assertEqual(evaluate(0,START+'\n'+END,True),[])

    def test_timeout_and_nonzero_fail(self):
        for code in [124,2,-9]: self.assertTrue(evaluate(code,START+'\n'+END,True))

if __name__=='__main__': unittest.main()
