extends Node
## Real engine contracts for the comprehensive harness: no fake weapon/view/animation.
var checks := 0
var failed := 0
class Probe:
    extends "res://tests/verify.gd"
    var completes := 0
    func _ready() -> void:
        set_process(false)
        set_physics_process(false)
    func _ok(cond: bool, label: String) -> void:
        if label == "expected synthetic timeout":
            _checks += 1
            _errors += 1
            print("[EXPECTED-REJECTION] ", label)
        else:
            super._ok(cond, label)
    func _complete() -> void:
        _finished = true
        completes += 1
class MainFixture:
    extends Node3D
    var mode := 1
    var level_ready := true
class ManagerFixture:
    extends Node
    var enemy_total := 12
    var is_running := true
class PlayerFixture:
    extends Node3D
    var hp := 100.0
func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("[FAIL] ", label)
    else:
        print("  OK   ", label)
func _ready() -> void:
    run.call_deferred()
func run() -> void:
    var original_scene := get_tree().current_scene
    var h := Probe.new()
    add_child(h)
    var m := MainFixture.new()
    get_tree().root.add_child(m)
    var gm := ManagerFixture.new()
    m.add_child(gm)
    var p := PlayerFixture.new()
    m.add_child(p)
    p.add_to_group("player")
    get_tree().current_scene = m
    h._restart_instance = m.get_instance_id()
    check(not h._restart_ready(), "same scene cannot satisfy restart readiness")
    h._restart_instance = 0
    check(h._restart_ready(), "fresh running scene, manager and player satisfy readiness")
    m.level_ready = false
    check(not h._restart_ready(), "unfinished level cannot satisfy readiness")
    m.level_ready = true
    m.mode = 0
    check(not h._restart_ready(), "menu is not a restarted running mission")
    m.mode = 1
    gm.is_running = false
    check(not h._restart_ready(), "inactive manager cannot satisfy readiness")
    gm.is_running = true
    p.hp = 0.0
    check(not h._restart_ready(), "dead player cannot satisfy readiness")
    p.hp = 100.0
    p.reparent(get_tree().root)
    check(not h._restart_ready(), "player from another scene cannot satisfy readiness")
    p.reparent(m)
    check(h._restart_ready(), "all readiness conditions recover without blind frame delay")
    var stale := MainFixture.new()
    h._main = stale
    stale.free()
    h._gm = null
    check(h._game_manager() == gm, "freed cached main is replaced before manager lookup")
    get_tree().current_scene = original_scene
    m.free()
    h._gm = null
    h._main = null
    check(h._game_manager() == null, "no active main returns null without stale-instance error")
    h._abort("expected synthetic timeout")
    check(h._errors == 1 and h.completes == 1 and h._finished and h._live_done,
        "abort fails closed and completes without live/map checks")
    h._abort("duplicate timeout")
    h._process(1.0)
    h._physics_process(1.0)
    check(h._errors == 1 and h.completes == 1, "abort and processing after termination are idempotent")
    # The timeout failure above is an intentionally rejected counterexample, not an accepted gameplay check.
    h._errors = 0
    h._checks = 0
    h._finished = false
    var actual := Player.new()
    add_child(actual)
    actual.process_mode = Node.PROCESS_MODE_DISABLED
    var wm := actual.weapon_mgr
    var d = wm.director
    check(d != null and d.is_managed() and str(d.view.failure).is_empty(),
        "actual Player→WeaponManager→Director→V4 view assembles")
    if d != null and d.is_managed():
        d.input_source = func(action: String) -> bool: return action == "aim"
        for i in 150:
            d.tick(1.0 / 60.0)
        wm.vm._process(1.0 / 60.0)
        h._check_viewmodel(actual, wm)
        h._check_native_optic(d, wm)
        h._check_native_reload(d, wm)
        checks += h._checks
        failed += h._errors
    actual.free()
    h.free()
    print("[HARNESS-CONTRACT] checks=%d failed=%d" % [checks, failed])
    AudioManager.request_quit(failed)
