#!/usr/bin/env python3
"""Run production launch policy and main's actual routing methods in Godot 4.7.2.

The temporary fixture replaces world/scene-tree effects, not the routing methods.
This is NOT full main.gd compilation, map integration, UI or hardware acceptance.
Run with --main-source old/main.gd to retain the red-before counterexample.
"""
from __future__ import annotations
import argparse, hashlib, json, os, pathlib, re, shutil, subprocess, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[2]
ERROR = re.compile(r'SCRIPT ERROR|Parse Error|Compile Error|(?m:^ERROR:)')

def method(source: str, name: str) -> str:
    found = re.search(r'^func '+re.escape(name)+r'\([^\n]*', source, re.M)
    if found is None:
        return ''
    end = re.search(r'^func ', source[found.end():], re.M)
    return source[found.start():found.end()+end.start() if end else len(source)].rstrip()+'\n'

def fixture(source: str) -> str:
    start = method(source, '_start_run')
    start = start.split('    mode = Mode.RUNNING', 1)[0]
    start += '    mode = Mode.RUNNING\n    started += 1\n'
    return '''extends RefCounted
const MissionLaunch = preload("res://scripts/flow/mission_launch.gd")
enum Mode { MENU, RUNNING, PAUSED, OVER }
class State extends RefCounted:
    var mission := 0
    var op := 0
    var difficulty := 1
    var level_variant := 0
    var pending_seed := 20261023
    var daily_mode := false
    var daily_seed := 0
    var auto_start := false
    func selected_bot_profile() -> String:
        return ""
    func select_daily(enable: bool) -> void:
        daily_mode = enable
        daily_seed = int(Time.get_date_string_from_system().replace("-","")) if enable else 0
        if enable: pending_seed = daily_seed
class Audio extends RefCounted:
    var clicks := 0
    func play_2d(_key: String) -> void:
        clicks += 1
class SceneEffects extends RefCounted:
    var reloads := 0
    var result := OK
    func reload_current_scene() -> Error:
        reloads += 1
        return result
class Menu extends RefCounted:
    var visible := true
var GameState := State.new()
var AudioManager := Audio.new()
var tree := SceneEffects.new()
var menu := Menu.new()
var mode := Mode.MENU
var level_ready := true
var _menu_only := false
var _launch_pending := false
var _prepared_config: Dictionary = MissionLaunch.capture(0, 0, 1, 0, 20261023)
var started := 0
var failure := ""
func get_tree() -> SceneEffects:
    return tree
func _show_build_failure(reason: String) -> void:
    failure = reason
''' + '\n'.join(method(source,n) for n in ('_mission_config','_reload_for_launch','_on_menu_start'))+'\n'+start

TEST = '''extends SceneTree
const Fixture = preload("res://launch_fixture.gd")
var checks := 0
var failed := 0
func check(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("[FAIL] " + label)
func _initialize() -> void:
    var same = Fixture.new()
    same._on_menu_start(false)
    check(same.started == 1 and same.tree.reloads == 0, "unchanged fast path")
    same._on_menu_start(false)
    check(same.started == 1 and same.AudioManager.clicks == 1, "no duplicate run/click")
    for field in ["mission", "op", "difficulty", "level_variant", "pending_seed"]:
        var changed = Fixture.new()
        changed.GameState.set(field, changed.GameState.get(field) + 1)
        changed._on_menu_start(false)
        check(changed.tree.reloads == 1 and changed.started == 0, "real menu changed " + field)
        check(changed.GameState.auto_start and not changed.GameState.daily_mode, "reload carries normal intent " + field)
        changed._on_menu_start(false)
        check(changed.tree.reloads == 1, "double rebuild blocked " + field)
    var front = Fixture.new()
    front._menu_only = true
    front.level_ready = false
    front._prepared_config = {}
    front.GameState.mission = 1
    front._on_menu_start(false)
    check(front.tree.reloads == 1 and front.GameState.auto_start, "front menu starts a fresh deployment")
    check(front.started == 0, "menu scenery can never be a mission")
    var direct = Fixture.new()
    direct.GameState.mission = 3
    direct._start_run()
    check(direct.started == 0 and direct.tree.reloads == 1, "direct caller cannot use stale map")
    for ready in [false, true]:
        var blocked = Fixture.new()
        blocked.level_ready = ready
        blocked.mode = Fixture.Mode.PAUSED if ready else Fixture.Mode.MENU
        blocked._on_menu_start(true)
        check(blocked.tree.reloads == 0 and blocked.started == 0, "not ready/non-menu rejected")
        check(not blocked.GameState.daily_mode and blocked.AudioManager.clicks == 0, "reject no side effects")
    var daily = Fixture.new()
    daily._on_menu_start(true)
    check(daily.tree.reloads == 1 and daily.started == 0, "daily rebuild")
    check(daily.GameState.daily_mode and daily.GameState.auto_start, "daily intent")
    var today := int(Time.get_date_string_from_system().replace("-", ""))
    check(daily.GameState.daily_seed == today and daily.GameState.pending_seed == today, "actual calendar seed")
    var broken = Fixture.new()
    broken.GameState.op = 1
    broken.tree.result = ERR_CANT_OPEN
    broken._on_menu_start(false)
    check(not broken.GameState.auto_start and not broken._launch_pending, "failed reload clears pending")
    check(broken.started == 0 and broken.failure.begins_with("launch_reload:"), "failed reload reports, never starts")
    check(not broken.menu.visible, "failure recovery replaces menu")
    print("[MISSION-LAUNCH-INTEGRATION] checks=%d failed=%d" % [checks, failed])
    quit(1 if failed else 0)
'''

def assess(code: int, text: str, marker: str, minimum: int) -> dict:
    matches = re.findall(r'\['+marker+r'\] checks=(\d+) failed=(\d+)',text)
    checks,failed = map(int,matches[0]) if len(matches)==1 else (0,0)
    errors = len(ERROR.findall(text))
    return dict(passed=code==0 and len(matches)==1 and checks>=minimum and failed==0 and errors==0,
                exit_code=code, checks=checks, failed=failed, engine_errors=errors,
                completion_markers=len(matches), sha256=hashlib.sha256(text.encode()).hexdigest())

def main() -> int:
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--godot',required=True);p.add_argument('--output',type=pathlib.Path,required=True)
    p.add_argument('--main-source',type=pathlib.Path,default=ROOT/'scripts/main.gd')
    a=p.parse_args();out=a.output.resolve()
    if out.is_relative_to(ROOT):p.error('output must be outside project')
    out.mkdir(parents=True,exist_ok=True)
    version=subprocess.check_output([a.godot,'--version'],text=True, encoding="utf-8",timeout=15).strip()
    if not version.startswith('4.7.2.stable.'):p.error('Godot 4.7.2 required, got '+version)
    source=a.main_source.read_text(encoding='utf-8')
    report={'engine':version,'scope':'pure policy + exact main routing methods with mocked scene effects; not full game',
            'main_source_sha256':hashlib.sha256(source.encode()).hexdigest(),'suites':[]}
    with tempfile.TemporaryDirectory(prefix='cqb-launch-', dir=out) as directory:
        root=pathlib.Path(directory);(root/'scripts/flow').mkdir(parents=True);(root/'tests').mkdir()
        (root/'project.godot').write_text('config_version=5\n[application]\nconfig/name="CQB Launch Isolation"\n')
        shutil.copyfile(ROOT/'scripts/flow/mission_launch.gd',root/'scripts/flow/mission_launch.gd')
        shutil.copyfile(ROOT/'tests/verify_mission_launch.gd',root/'tests/verify_mission_launch.gd')
        (root/'launch_fixture.gd').write_text(fixture(source),encoding='utf-8')
        (root/'tests/integration.gd').write_text(TEST,encoding='utf-8')
        env=dict(os.environ,GODOT_SILENCE_ROOT_WARNING='1',XDG_DATA_HOME=str(out/'user'))
        for name,target,marker,minimum in [('policy','verify_mission_launch.gd','MISSION-LAUNCH',57),('routing','integration.gd','MISSION-LAUNCH-INTEGRATION',28)]:
            try:
                r=subprocess.run([a.godot,'--headless','--path',str(root),'--script','res://tests/'+target],
                                 capture_output=True,text=True, encoding="utf-8",timeout=30,env=env)
                text=r.stdout+r.stderr;code=r.returncode
            except subprocess.TimeoutExpired as ex:
                text='TIMEOUT\n'+str(ex.stdout or '')+str(ex.stderr or '');code=124
            (out/(name+'.log')).write_text(text,encoding='utf-8')
            result=dict(suite=name,**assess(code,text,marker,minimum));report['suites'].append(result)
            print(json.dumps(result),flush=True)
    (out/'summary.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
    return int(any(not r['passed'] for r in report['suites']))
if __name__=='__main__':raise SystemExit(main())