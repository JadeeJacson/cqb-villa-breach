"""Unit tests with synthetic headers/mocked export; never Windows acceptance."""
import importlib.util,json,struct,subprocess,tempfile,unittest
from pathlib import Path
from unittest.mock import patch
ROOT=Path(__file__).resolve().parents[2]
spec=importlib.util.spec_from_file_location('windows_build',ROOT/'tools/release/build_windows.py')
B=importlib.util.module_from_spec(spec);spec.loader.exec_module(B)

class WindowsBuildTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.root=Path(self.tmp.name)
    def tearDown(self):self.tmp.cleanup()
    def pe(self):
        b=bytearray(2048);b[:2]=b'MZ';struct.pack_into('<I',b,0x3c,128);b[128:132]=b'PE\0\0';struct.pack_into('<H',b,132,0x8664);struct.pack_into('<H',b,152,0x20b)
        b[-76:-72]=b'GDPC';struct.pack_into('<Q',b,len(b)-12,64);b[-4:]=b'GDPC';return b
    def test_valid_synthetic_header(self):
        p=self.root/'test.exe';p.write_bytes(self.pe());r=B.check_executable(p)
        self.assertEqual(r['bytes'],2048);self.assertEqual(len(r['sha256']),64)
    def test_reject_missing_truncated_and_symlink(self):
        p=self.root/'bad.exe'
        for data in (None,b'',b'MZ'):
            if data is not None:p.write_bytes(data)
            with self.assertRaises(B.BuildError):B.check_executable(p)
        p.write_bytes(self.pe());link=self.root/'link.exe'
        try:link.symlink_to(p)
        except OSError as ex:self.skipTest("symlink creation unavailable: "+str(ex))
        with self.assertRaises(B.BuildError):B.check_executable(link)
    def test_reject_corrupt_headers_and_missing_pack(self):
        for index,replacement in [(0,b'ZZ'),(0x3c,b'\xff'*4),(128,b'NOPE'),(132,b'\x4c\x01'),(152,b'\x0b\x01'),(1972,b'FAIL'),(2044,b'FAIL')]:
            b=self.pe();b[index:index+len(replacement)]=replacement;p=self.root/'bad.exe';p.write_bytes(b)
            with self.subTest(index=index),self.assertRaises(B.BuildError):B.check_executable(p)
    def test_presets_keep_web_and_add_windows(self):
        p=ROOT/'export_presets.cfg';B.check_preset(p)
        self.assertIn('name="Web"',p.read_text(encoding="utf-8"))
    def test_accepts_main_and_historical_names_without_dropping_platforms(self):
        src=(ROOT/'export_presets.cfg').read_text(encoding="utf-8")
        self.assertIn('name="Linux"',src)
        self.assertEqual(B.check_preset(ROOT/'export_presets.cfg'),'Windows')
        p=self.root/'historical.cfg';p.write_text(src.replace('name="Windows"','name="Windows Desktop"'))
        self.assertEqual(B.check_preset(p),'Windows Desktop')
    def test_rejects_duplicate_windows_candidates(self):
        src=(ROOT/'export_presets.cfg').read_text(encoding="utf-8")
        p=self.root/'duplicate.cfg';p.write_text(src+'\n[preset.9]\nname="Windows Desktop"\nplatform="Windows Desktop"\n')
        with self.assertRaises(B.BuildError):B.check_preset(p)
    def test_reject_invalid_preset(self):
        src=(ROOT/'export_presets.cfg').read_text(encoding="utf-8")
        for value in [src.replace('name="Windows"','name="Other"').replace('name="Windows Desktop"','name="Other"'),src.replace('binary_format/embed_pck=true','binary_format/embed_pck=false'),src.replace('architecture="x86_64"','architecture="x86_32"')]:
            p=self.root/'bad.cfg';p.write_text(value)
            with self.assertRaises(B.BuildError):B.check_preset(p)
    def test_template_isolation_copies_both_and_hashes(self):
        templates=self.root/'templates';templates.mkdir()
        for name in ['windows_release_x86_64.exe','windows_debug_x86_64.exe']:(templates/name).write_bytes(b'synthetic template')
        out=self.root/'out';r=B.stage_templates(out,templates)
        self.assertEqual(len(r),2)
        for item in r:
            self.assertEqual(len(item['sha256']),64)
            self.assertEqual((out/'user/godot/export_templates/4.7.2.stable'/item['file']).read_bytes(),b'synthetic template')
    def test_missing_templates_fail_before_staging(self):
        with self.assertRaises(B.BuildError):B.stage_templates(self.root/'out',self.root/'absent')
        self.assertFalse((self.root/'out').exists())
    def test_symlink_template_rejected(self):
        templates=self.root/'templates';templates.mkdir();real=self.root/'real';real.write_bytes(b'template')
        try:(templates/'windows_release_x86_64.exe').symlink_to(real)
        except OSError as ex:self.skipTest("symlink creation unavailable: "+str(ex))
        (templates/'windows_debug_x86_64.exe').write_bytes(b'template')
        with self.assertRaises(B.BuildError):B.stage_templates(self.root/'out',templates)
    def test_output_inside_project_rejected(self):
        with self.assertRaises(B.BuildError):B.build(self.root,self.root/'out','missing')
        self.assertFalse((self.root/'out').exists())
    def test_stale_output_rejected(self):
        out=self.root/'out';out.mkdir();(out/'old.exe').write_bytes(b'old')
        with self.assertRaises(B.BuildError):B.build(self.root/'project',out,'missing')
    def test_missing_project_records_failure_not_success(self):
        r=B.build(self.root/'project',self.root/'out','missing')
        self.assertEqual(r['status'],'failed');self.assertEqual(r['hardware_acceptance'],'not_assessed')
        self.assertEqual(json.loads((self.root/'out/build-manifest.json').read_text(encoding="utf-8"))['status'],'failed')
    def test_reconstructed_directory_not_release_source(self):
        p=self.root/'project';p.mkdir()
        with self.assertRaises(B.BuildError):B.revision(p)
    def test_dirty_source_rejected(self):
        with patch.object(B.subprocess,'check_output',side_effect=['a'*40,' M source.gd']):
            with self.assertRaises(B.BuildError):B.revision(self.root)
    def test_engine_errors_override_exit_zero(self):
        def process(command,**kwargs):
            kwargs['stdout'].write(b'ERROR: export failed\n');return subprocess.CompletedProcess(command,0)
        with patch.object(B.subprocess,'run',side_effect=process),self.assertRaises(B.BuildError):
            B.run_step('export',['fake'],self.root,10,{})
        self.assertEqual(json.loads((self.root/'export.json').read_text(encoding="utf-8"))['engine_errors'],1)
    def test_timeout_is_failure(self):
        with patch.object(B.subprocess,'run',side_effect=subprocess.TimeoutExpired(['fake'],1)),self.assertRaises(B.BuildError):
            B.run_step('export',['fake'],self.root,1,{})
        self.assertTrue(json.loads((self.root/'export.json').read_text(encoding="utf-8"))['timeout'])
    def test_warnings_retained(self):
        def process(command,**kwargs):
            kwargs['stdout'].write(b'WARNING: retained\n');return subprocess.CompletedProcess(command,0)
        with patch.object(B.subprocess,'run',side_effect=process):
            self.assertEqual(B.run_step('export',['fake'],self.root,10,{})['warnings'],1)
if __name__=='__main__':unittest.main()