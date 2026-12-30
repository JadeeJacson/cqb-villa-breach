#!/usr/bin/env python3
"""Export and exercise the actual PCK from an empty project, never loose source.
Uses Godot 4.7.2 --export-pack; no Web template required. Not browser or GPU QA.
"""
from __future__ import annotations
import argparse, hashlib, json, os, pathlib, re, subprocess, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[1]
def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--godot', required=True)
    p.add_argument('--logs', type=pathlib.Path, required=True)
    a = p.parse_args()
    engine = str(pathlib.Path(a.godot).resolve())
    version = subprocess.check_output([engine, '--version'], text=True, encoding="utf-8").strip()
    if not version.startswith('4.7.2.stable.official.'):
        p.error('Expected official Godot 4.7.2: '+version)
    out = a.logs.resolve()
    out.mkdir(parents=True, exist_ok=True)
    pack = out/'mall.pck'
    report = {'engine': version, 'not_a_gpu_or_browser_test': True, 'stages': [],
              'sources': {s: hashlib.sha256((ROOT/s).read_bytes()).hexdigest() for s in [
                  'export_presets.cfg', 'addons/mall_release/source_export.gd',
                  'tools/check_mall_export.gd', 'tools/check_mall_pack_runtime.gd',
                  'tools/run_mall_pack_checks.py']}}
    with tempfile.TemporaryDirectory(prefix='mall-pack-empty-') as temp:
        empty = pathlib.Path(temp)/'empty'
        empty.mkdir()
        scene = pathlib.Path(temp)/'external-driver.tscn'
        scene.write_text('[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path='+
                         json.dumps(str(ROOT/'tools/check_mall_pack_runtime.gd'))+' id="1"]\n'+
                         '[node name="ExternalHarness" type="Node"]\n'+
                         '[node name="Driver" type="Node" parent="."]\nscript = ExtResource("1")\n')
        env = dict(os.environ)
        for key in ('XDG_DATA_HOME', 'APPDATA', 'LOCALAPPDATA'):
            env[key] = str(pathlib.Path(temp)/'user')
        commands = [
            ('import', [engine, '--headless', '--editor', '--path', str(ROOT), '--quit'], None),
            ('export', [engine, '--headless', '--path', str(ROOT), '--export-pack', 'Web', str(pack)], None),
            ('integrity', [engine, '--headless', '--path', str(empty), '--script', str(ROOT/'tools/check_mall_export.gd'), '--', str(pack)],
             r'MALL_PACK sources=9 data=3 hold=10 death_profile=true failed=0'),
            ('runtime', [engine, '--headless', '--fixed-fps', '60', '--path', str(empty), '--main-pack', str(pack), '--scene', str(scene)],
             r'MALL_PACK_RUNTIME passed=36 failed=0'),
        ]
        ok = True
        for name, command, marker in commands:
            try:
                result = subprocess.run(command, cwd=empty, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=180)
                text = result.stdout.decode('utf-8', errors='replace')
                code = result.returncode
            except subprocess.TimeoutExpired as e:
                text = (e.stdout or b'').decode('utf-8', errors='replace')+'\nWALL_CLOCK_TIMEOUT\n'
                code = 124
            (out/(name+'.log')).write_text(text)
            errors = len(re.findall(r'(?m)^(?:SCRIPT ERROR:|ERROR:|WARNING:)', text))
            passed = code==0 and errors==0 and (marker is None or re.search(marker, text) is not None)
            report['stages'].append({'stage': name, 'ok': passed, 'exit_code': code,
                                     'engine_errors_or_warnings': errors,
                                     'log_sha256': hashlib.sha256(text.encode()).hexdigest()})
            print(('PASS ' if passed else 'FAIL ')+name, flush=True)
            if not passed:
                ok = False
                break
    report['ok'] = ok
    if pack.exists():
        report['pack_sha256'] = hashlib.sha256(pack.read_bytes()).hexdigest()
        report['pack_bytes'] = pack.stat().st_size
    (out/'manifest.json').write_text(json.dumps(report, ensure_ascii=False, indent=2)+'\n')
    return 0 if ok else 1
if __name__=='__main__':
    raise SystemExit(main())
