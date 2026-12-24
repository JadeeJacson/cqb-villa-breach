"""Run the real graphics panel's overwrite guard with disposable settings only."""
from pathlib import Path
import os
import shutil
import subprocess
import sys
import tempfile

BACKEND = '''extends RefCounted
const DISPOSABLE_CUSTOM_GUARD_QA = true
const PRESETS = [{"id":"high","name":"高"},{"id":"low","name":"低"}]
const GROUPS = [{"id":"display","name":"显示"}]
static var preset_id := "high"
static var values := {}
static func group_entries(_group:String)->Array: return []
static func preset_name(id:String)->String: return id
static func value_of(k:String,d:Variant)->Variant: return values.get(k,d)
static func set_value(k:String,v:Variant): values[k]=v; preset_id="custom"
static func reset_to_defaults(): values.clear(); preset_id="high"
static func apply_preset(id:String): values.clear(); preset_id=id
'''
PREFERENCES = '''extends Node
signal ui_motion_changed(reduced:bool)
signal steady_fixture_lights_changed(enabled:bool)
const WALK_BOB_NAMES = ["标准","低","无"]
var walk_camera_bob := 0
var ui_reduced_motion := false
var steady_fixture_lights := false
func cycle_walk_camera_bob(): walk_camera_bob=(walk_camera_bob+1)%3
func menu_motion_enabled()->bool: return false
func toggle_menu_background_motion(): pass
func toggle_ui_motion(): ui_reduced_motion=not ui_reduced_motion; ui_motion_changed.emit(ui_reduced_motion)
func toggle_steady_fixture_lights(): steady_fixture_lights=not steady_fixture_lights; steady_fixture_lights_changed.emit(steady_fixture_lights)
'''
PROJECT = '''config_version=5
[application]
config/name="Custom graphics guard QA"
[autoload]
GameState="*res://mock_preferences.gd"
[display]
window/size/viewport_width=1280
window/size/viewport_height=720
[rendering]
renderer/rendering_method="gl_compatibility"
'''

def main():
    root = Path(__file__).resolve().parents[2]
    engine = sys.argv[1] if len(sys.argv)>1 else "godot"
    with tempfile.TemporaryDirectory() as temp:
        dst = Path(temp)
        sources = ["scripts/ui/"+n+".gd" for n in ("graphics_panel","graphics_focus","ui_kit","ui_motion","ui_deco")]
        sources += ["fonts/"+n+".ttf" for n in ("NotoSansSC-Regular","NotoSansSC-Bold","BarlowCondensed-SemiBold")]
        sources += ["tests/ui/test_graphics_custom_guard."+ext for ext in ("gd","tscn")]
        for path in sources:
            (dst/path).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(root/path, dst/path)
        (dst/"scripts/core").mkdir()
        (dst/"scripts/core/graphics_settings.gd").write_text(BACKEND, encoding="utf-8")
        (dst/"mock_preferences.gd").write_text(PREFERENCES, encoding="utf-8")
        (dst/"project.godot").write_text(PROJECT, encoding="utf-8")
        env = dict(os.environ, XDG_DATA_HOME=str(dst/"userdata"), XDG_CONFIG_HOME=str(dst/"config"))
        command = [engine, "--headless", "--path", str(dst)]
        for args in (["--editor","--import"],["--quit-after","500","res://tests/ui/test_graphics_custom_guard.tscn","--","--isolated-settings-qa"]):
            result = subprocess.run(command+args, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=120)
            print(result.stdout)
            if result.returncode or "ERROR:" in result.stdout or ("--quit-after" in args and "Custom guard: 30 passed, 0 failed" not in result.stdout):
                return 1
    return 0

if __name__ == "__main__":
    sys.exit(main())
