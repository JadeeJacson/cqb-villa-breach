extends SceneTree
## Asset-independent contract test; run with --script in the normal project.
const Machine = preload("res://scripts/fps/shotgun/m870_action_machine.gd")
var checks := 0
var failed := 0
var ammo := 3
var reserve := 3
var ready := true
var events: Array[String] = []
var machines: Array = []

func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("[FAIL] ", label)

func machine():
    var m = Machine.new()
    machines.append(m)
    m.ammo_query = func(): return ammo
    m.reserve_query = func(): return reserve
    m.ready_query = func(): return ready
    m.event_emitted.connect(func(kind: String, _payload: Dictionary):
        events.append(kind)
        if kind == "shot": ammo -= 1; ready = false
        elif kind == "shell_insert" and reserve > 0 and ammo < 6:
            ammo += 1; reserve -= 1
        elif kind == "lock": ready = true)
    return m

func _initialize() -> void:
    for fps in [30, 60, 120, 144]:
        ammo = 3; reserve = 3; ready = true; events.clear()
        var m = machine()
        check(m.request("fire"), "fire accepted %dHz" % fps)
        check(ammo == 2 and not ready, "one immediate authoritative shot")
        check(not m.request("fire"), "busy fire refused")
        for i in fps * 2: m.step(1.0 / fps, {})
        check(m.phase == "idle" and ready, "cycle completes %dHz" % fps)
        check(events.count("shot") == 1 and events.count("eject") == 1 and events.count("lock") == 1, "single shot/eject/lock")
        check(m.request("reload"), "reload accepted")
        for i in fps * 4: m.step(1.0 / fps, {})
        check(ammo == 5 and reserve == 0 and m.phase == "idle", "reload conserves loose rounds")
        check(events.count("shell_insert") == 3, "three inserts, no duplicate marker")
    for label in ["eject", "lock", "shell_insert", "hit", "release", "use"]:
        ammo = 3; reserve = 3; ready = true; events.clear()
        var m = machine()
        var action := str({"eject":"fire", "lock":"fire", "shell_insert":"reload", "hit":"melee", "release":"throw", "use":"interact"}[label])
        m.event_emitted.connect(func(kind: String, _payload: Dictionary):
            if kind == label: m.cancel(true))
        check(m.request(action), "callback-cancel action accepted " + label)
        m.step(2.0, {})
        check(m.dead and m.phase == "idle" and m.ticks == 0, "marker cancellation is terminal " + label)
        check(events.count(label) == 1 and events.count("cancel") == 1, "one marker and cancellation " + label)
        var saved := events.size()
        m.step(1.0, {"fire":true})
        check(events.size() == saved and not m.request("fire"), "dead cannot produce later events")
    # A marker may switch phase without killing the player. The old action must not
    # tick/finish the replacement, or evaluate its duration with the old clock.
    ammo = 3; reserve = 3; ready = true; events.clear()
    var reentrant = machine()
    reentrant.event_emitted.connect(func(kind: String, _payload: Dictionary):
        if kind == "hit": reentrant._begin("draw"))
    reentrant.request("melee")
    reentrant.step(0.30, {})
    check(reentrant.phase == "draw" and reentrant.ticks == 0, "replacement action starts at tick zero")
    ammo = 1; reserve = 3; ready = true; events.clear()
    var interrupted = machine()
    interrupted.request("reload"); interrupted.step(0.50, {})
    interrupted.cancel()
    check(ammo == 1 and reserve == 3 and events.count("shell_insert") == 0, "pre-insert cancellation has no inventory effect")
    interrupted.step(1.0, {})
    check(ammo == 1 and reserve == 3, "cancelled load never commits later")
    var before := interrupted.snapshot()
    for dt in [-1.0, NAN, INF]: interrupted.step(dt, {"fire":true})
    check(interrupted.snapshot() == before, "invalid delta does not mutate state")
    for m in machines:
        for c in m.event_emitted.get_connections():
            m.event_emitted.disconnect(c.callable)
    machines.clear()
    print("M870_ACTION_DONE checks=%d failed=%d" % [checks, failed])
    quit(1 if failed else 0)
