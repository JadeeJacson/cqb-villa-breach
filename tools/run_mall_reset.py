#!/usr/bin/env python3
"""Godot 4.7.2 launcher / wall-clock-bounded production-project regression runner."""
from __future__ import annotations
import argparse, hashlib, json, os, pathlib, re, shutil, subprocess, sys
ROOT = pathlib.Path(__file__).resolve().parents[1]
SUITES = {
    'runtime_integration': 'MALL_INTEGRATION',
    'actors_integration': 'MALL_ACTORS',
    'player_stairs': 'MALL_PLAYER_STAIRS',
    'buddy_stairs': 'MALL_BUDDY_STAIRS',
    'combat_integration': 'MALL_COMBAT',
    'menu_entry': 'MALL_MENU_ENTRY',
    'release_flow': 'MALL_RELEASE_FLOW',
    'production_entry': 'MALL_PRODUCTION_ENTRY',
    'walkthrough': 'MALL_WALKTHROUGH',
    'start_input': 'MALL_START_INPUT',
    'casing_contacts': 'MALL_CASING_CONTACTS',
    'scene_transition': 'MALL_SCENE_TRANSITION',
}
def run(command, log, timeout=180, env=None):
    try:
        result = subprocess.run(command,cwd=ROOT,env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=timeout)
        output = result.stdout.decode('utf-8',errors='replace')
        log.write_text(output,encoding='utf-8')
        return result.returncode, output
    except subprocess.TimeoutExpired as exc:
        log.write_bytes((exc.stdout or b'')+b'\nWALL_CLOCK_TIMEOUT\n')
        return 124, 'WALL_CLOCK_TIMEOUT'
def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot',default=os.environ.get('GODOT_BIN') or shutil.which('godot') or shutil.which('godot4'))
    parser.add_argument('--validate',action='store_true')
    parser.add_argument('--logs',type=pathlib.Path,default=ROOT/'artifacts'/'mall-reset-qa')
    parser.add_argument('--capture',type=pathlib.Path,help='Render QA images with a real display; headless dummy rendering is not supported.')
    args = parser.parse_args()
    if not args.godot: parser.error('Provide --godot /path/to/Godot4.7.2 or set GODOT_BIN.')
    engine = str(pathlib.Path(args.godot).resolve())
    version = subprocess.check_output([engine,'--version'],text=True, encoding="utf-8").strip()
    if not version.startswith('4.7.2.stable.official.'):
        parser.error('This project requires official Godot 4.7.2; found '+version)
    args.logs.mkdir(parents=True,exist_ok=True)
    if args.validate or args.capture:
        code, output = run([engine,'--headless','--editor','--path',str(ROOT),'--quit'],args.logs/'import.log',180)
        if code or re.search(r'(^|\n)(SCRIPT ERROR:|ERROR:)',output):
            print('Import failed; see',args.logs/'import.log');return 1
    if args.capture:
        env = dict(os.environ,MALL_CAPTURE_DIR=str(args.capture.resolve()))
        code, output = run([engine,'--path',str(ROOT),'--rendering-method','gl_compatibility','--audio-driver','Dummy','--scene','res://tests/mall_reset/capture.tscn'],args.logs/'capture.log',180,env)
        return 0 if code==0 and output.count('CAPTURED ')==6 and not re.search(r'(^|\n)(SCRIPT ERROR:|ERROR:)',output) else 1
    if not args.validate:
        return subprocess.call([engine,'--path',str(ROOT),'--scene','res://scenes/dev/mall_reset.tscn'],cwd=ROOT)
    manifest = {'engine':version,'renderer':'headless dummy; NOT a GPU benchmark','suites':[],
                'sources':{p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in [
                    'scripts/world/mall_reset/mall_reset_runtime.gd','scripts/world/mall_reset/mall_reset_dressing.gd',
                    'scripts/world/mall_reset/mall_reset_interface.gd','scripts/world/mall_reset/mall_reset_records.gd',
                    'scripts/world/mall_reset/mall_reset_floorplan.gd','scripts/world/mall_reset/terrazzo.gdshader','scripts/world/mall_reset/wall_finish.gdshader',
                    'tests/mall_reset/walkthrough.gd','tests/mall_reset/start_input.gd','tests/mall_reset/casing_contacts.gd','tests/mall_reset/scene_transition.gd','scripts/world/effects.gd','scripts/world/casing_body.gd',
                    'scripts/main.gd','scripts/ui/main_menu.gd',
                    'data/levels/mall_reset/mall_reset.level.json','data/levels/mall_reset/mall_reset.geometry.json']}}
    env = dict(os.environ)
    for key in ('XDG_DATA_HOME','APPDATA','LOCALAPPDATA'):
        env[key] = str((args.logs/'isolated-user-data').resolve())
    all_ok = True
    for name,label in SUITES.items():
        command = [engine,'--headless','--fixed-fps','60','--path',str(ROOT),'--scene',f'res://tests/mall_reset/{name}.tscn']
        if name=='production_entry':command += ['--','--mall']
        code, output = run(command,args.logs/(name+'.log'),env=env)
        match = re.search(re.escape(label)+r' passed=(\d+) failed=(\d+)',output)
        errors = re.findall(r'(^|\n)(SCRIPT ERROR:|ERROR:)',output)
        warnings = re.findall(r'(^|\n)WARNING:',output)
        ok = code==0 and match is not None and match[2]=='0' and not errors and not warnings
        manifest['suites'].append({'suite':name,'ok':ok,'returncode':code,'passed':int(match[1]) if match else None,'failed':int(match[2]) if match else None,'engine_errors':len(errors),'warnings':len(warnings)})
        print(('PASS ' if ok else 'FAIL ')+name,flush=True)
        all_ok &= ok
    manifest['ok'] = all_ok
    (args.logs/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    return 0 if all_ok else 1
if __name__=='__main__':sys.exit(main())
