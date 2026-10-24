"""Packaging mechanics only. Synthetic PE headers are NOT engine acceptance."""
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile
import package_mission as package

class PackageTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.source = self.root / 'source'
        self.source.mkdir()
        self.output = self.root / 'candidate'
        self.engine = self.root / 'engine.zip'
        self.license = self.root / 'LICENSE.txt'
        self.license.write_text('synthetic unit-test notice')
        with zipfile.ZipFile(self.engine,'w') as z:
            for name in ['Godot_v4.7.2-stable_win64.exe','Godot_v4.7.2-stable_win64_console.exe']:
                z.writestr(name,b'MZ-SYNTHETIC-NOT-AN-ENGINE')
        self.digest = package.sha(self.engine)
    def fixture(self, source, target):
        target.mkdir()
        (target/'project.godot').write_text('run/main_scene="'+package.SCENE+'"\nrenderer/rendering_method="forward_plus"\n')
        (target/'old-start.bat').write_text('unused old entry')
        return target
    def build(self):
        with patch.object(package,'ENGINE_SHA256',self.digest), patch.object(package,'make_fixture',side_effect=self.fixture):
            return package.build(self.source,self.output,self.engine,self.license,self.license)
    def test_overlap_rejected_before_mutation(self):
        self.output = self.source/'candidate'
        with self.assertRaisesRegex(ValueError,'overlap'):self.build()
        self.assertFalse(self.output.exists())
    def test_existing_zip_never_overwritten(self):
        self.output.with_suffix('.zip').write_bytes(b'keep')
        with self.assertRaisesRegex(ValueError,'new'):self.build()
        self.assertEqual(self.output.with_suffix('.zip').read_bytes(),b'keep')
    def test_wrong_engine_hash_rejected(self):
        with patch.object(package,'ENGINE_SHA256','not-the-file'):
            with self.assertRaisesRegex(ValueError,'pinned'):
                package.build(self.source,self.output,self.engine,self.license,self.license)
        self.assertFalse(self.output.exists())
    def test_unexpected_archive_path_rejected(self):
        with zipfile.ZipFile(self.engine,'a') as z:z.writestr('../escape.exe',b'MZ')
        self.digest=package.sha(self.engine)
        with self.assertRaisesRegex(ValueError,'entries'):self.build()
        self.assertFalse((self.root/'escape.exe').exists())
    def test_manifest_and_launch_configuration(self):
        archive = self.build()
        manifest=json.loads((self.output/'BUILD-MANIFEST.json').read_text(encoding="utf-8"))
        for rel,digest in manifest['files'].items():
            self.assertEqual(package.sha(self.output/rel),digest)
        self.assertIn(package.MISSION,(self.output/'game/project.godot').read_text(encoding="utf-8"))
        self.assertFalse((self.output/'game/old-start.bat').exists())
        with zipfile.ZipFile(archive) as z:
            self.assertIsNone(z.testzip())
            self.assertTrue(all(name.startswith('candidate/') for name in z.namelist()))

if __name__=='__main__':unittest.main()
