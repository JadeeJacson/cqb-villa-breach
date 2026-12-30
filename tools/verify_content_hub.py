#!/usr/bin/env python3
"""Rebuild the explicitly SCOPED menu fixture from repository sources, then verify.
Not a full compile/ui/verify/ops/buddy gate. No gameplay shells enter production.
Writes only outside the repository. Godot must be official 4.7.2.
"""
import argparse, pathlib, shutil, subprocess, os, re, json

def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--godot', required=True)
    ap.add_argument('--output', required=True)
    ap.add_argument('--capture', action='store_true', help='Requires a display; use xvfb-run on Linux')
    a = ap.parse_args()
    repo = pathlib.Path(__file__).resolve().parents[1]
    out = pathlib.Path(a.output).resolve()
    if out == repo or repo in out.parents:
        ap.error('output must be outside repository')
    godot = str(pathlib.Path(a.godot).resolve())
    version = subprocess.check_output([godot, '--version'], text=True, encoding="utf-8").strip()
    if not version.startswith('4.7.2.stable.'):
        raise SystemExit('Requires Godot 4.7.2 stable, got ' + version)
    project = out / 'project'
    project.mkdir(parents=True, exist_ok=True)
    # Godot can parse font-preloading autoloads before first importing TTFs.
    # Cold-import the two real fonts in a font-only project, then reuse their metadata/cache.
    font_project = out / 'font-import'
    (font_project / 'fonts').mkdir(parents=True, exist_ok=True)
    for name in ['NotoSansSC-Regular.ttf','NotoSansSC-Bold.ttf']:
        shutil.copy2(repo / 'fonts' / name, font_project / 'fonts' / name)
    (font_project / 'project.godot').write_text('config_version=5\n[application]\nconfig/name="Font import only"\n')
    font_run = subprocess.run([godot,'--headless','--editor','--path',str(font_project),'--import'], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", timeout=90)
    (out / 'font-import.log').write_text(font_run.stdout)
    if font_run.returncode or re.search(r'(?m)^(SCRIPT ERROR:|ERROR:)',font_run.stdout):
        raise SystemExit('Font cold import failed; see font-import.log')
    shutil.copytree(font_project / 'fonts', project / 'fonts', dirs_exist_ok=True)
    shutil.copytree(font_project / '.godot/imported', project / '.godot/imported', dirs_exist_ok=True)
    def copy(path):
        target = project / path
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(repo / path, target)
        uid = pathlib.Path(str(repo / path) + ".uid")
        if path.endswith(".gd") and uid.exists():
            shutil.copy2(uid, pathlib.Path(str(target) + ".uid"))
    files = [f'scripts/core/{name}.gd' for name in ['event_bus','sound_bus','audio_manager','room_reverb','room_acoustics','game_state','game_manager','achievements']]
    files += [f'scripts/world/{name}.gd' for name in ['missions','scenarios','objectives','floors']]
    files += [f'scripts/ui/{name}.gd' for name in ['ui_kit','ui_deco','main_menu']]
    files += ['scripts/weapons/weapon_data.gd', 'fonts/NotoSansSC-Regular.ttf','fonts/NotoSansSC-Bold.ttf','scenes/labs/lab_hub.tscn']
    files += [str(p.relative_to(repo)) for folder in ['scripts/lab','tests/content_hub'] for p in (repo / folder).glob('*.gd') if p.name != 'verify_roster.gd']
    files += [str(p.relative_to(repo)) for p in (repo / 'tests/content_hub').glob('*.tscn') if p.name != 'verify_roster.tscn']
    # The UI fixture does not instantiate labs; absence/disabled text remains honest.
    for file in files:
        copy(file)
    fixture = project / 'fixture'
    fixture.mkdir(exist_ok=True)
    shells = {
        'player': 'class_name Player\nextends Node3D\nfunc eye_position() -> Vector3: return global_position\n',
        'buddy': 'class_name Buddy\nextends Node3D\nstatic var revives := 0\nstatic var down_events := 0\n',
        'enemy': 'class_name Enemy\nextends Node3D\nvar last_hit_head := false\nvar last_hit_surrendered := false\nvar last_hit_by_player := false\n',
        'effects': 'class_name Effects\nextends Node3D\nstatic func set_blood_level(_value: int) -> void: pass\n',
    }
    for name, code in shells.items():
        (fixture / (name + '.gd')).write_text(code)
    config = (repo / 'project.godot').read_text(encoding="utf-8").split('[editor_plugins]')[0]
    config = config.replace('run/main_scene="res://scenes/main.tscn"', 'run/main_scene="res://tests/content_hub/verify.tscn"')
    (project / 'project.godot').write_text(config)
    (out / 'scope.json').write_text(json.dumps({'version':version, 'real_sources':files, 'excluded_world_types':list(shells), 'scope':'menu-only; real autoloads; absent lab scenes deliberately disabled'},indent=2))
    env = dict(os.environ)
    env['XDG_DATA_HOME'] = str(out / 'user-data')
    env['XDG_CONFIG_HOME'] = str(out / 'user-config')
    env['XDG_CACHE_HOME'] = str(out / 'user-cache')
    def run(label, args, marker=None):
        p = subprocess.run([godot, '--path', str(project)] + args, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", timeout=90)
        (out / (label + '.log')).write_text(p.stdout)
        errors = re.findall(r'(?m)^(?:SCRIPT ERROR:|ERROR:).*', p.stdout)
        if p.returncode or errors or (marker and marker not in p.stdout):
            raise SystemExit(f'{label} FAILED exit={p.returncode} errors={len(errors)}; see log')
        print(label + ' passed')
    run('import', ['--headless','--editor','--import'])
    run('verify', ['--headless','--audio-driver','Dummy','--rendering-method','gl_compatibility','res://tests/content_hub/verify.tscn'], '[CONTENT-HUB]')
    if re.search(r'failed=[1-9]', (out / 'verify.log').read_text(encoding="utf-8")):
        raise SystemExit('Verification contains failures')
    # Different sentinels prove real GameState selected the depot profile before ready.
    default = out / 'user-data/godot/app_userdata/Villa Breach/settings.cfg'
    depot = out / 'user-data/VillaBreachDepotResetLab/settings.cfg'
    default.parent.mkdir(parents=True, exist_ok=True)
    depot.parent.mkdir(parents=True, exist_ok=True)
    default.write_text('[mission]\nid=3\nid_version=1\n')
    depot.write_text('[mission]\nid=1\nid_version=1\n')
    before = default.read_bytes()
    run('depot-profile', ['--headless','--script','res://tests/content_hub/depot_profile_probe.gd'], 'passed=true')
    if default.read_bytes() != before:
        raise SystemExit('Shared profile modified')
    if a.capture:
        run('capture', ['--audio-driver','Dummy','--rendering-method','gl_compatibility','--resolution','1280x720','res://tests/content_hub/capture.tscn','--','--out=' + str(out / 'captures')], '[CONTENT-CAPTURE] done')
    print('SCOPED CONTENT HUB COMPLETE (not full-game acceptance)')
if __name__ == '__main__':
    main()
