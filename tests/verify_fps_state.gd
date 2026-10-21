extends Node
## 第一人称状态机（scripts/fps/core）headless 回归：打断矩阵、换弹事件/结算、冲刺/ADS 互锁、
## 开火节奏、种子随机、死亡清空、输入缓冲、落地/跳跃、检视、受击叠加、低帧率一致性、随机输入不变量。
const Machine := preload("res://scripts/fps/core/fps_state_machine.gd")
const Profile := preload("res://scripts/fps/core/fps_weapon_profile.gd")
const A := Machine.Action
const M := Machine.Move

var checks := 0
var failures: Array[String] = []


class FakeGun:
    var mag := 30
    var reserve := 90
    var cap := 30
    var shots := 0
    var commits := 0
    func hook(m) -> void:
        m.mag_query = func() -> int: return mag
        m.reserve_query = func() -> int: return reserve
        m.event_emitted.connect(_on)
    func _on(n: StringName, d: Dictionary) -> void:
        if n == &"shot":
            mag -= 1
            shots += 1
        elif n == &"reload_commit":
            commits += 1
            var take := mini(cap - mag, reserve)
            mag += take
            reserve -= take


func check(value: bool, text: String) -> void:
    checks += 1
    if not value:
        failures.append(text)


func _ready() -> void:
    run()


func mk(seed_value := 7, mag := 30, reserve := 90) -> Array:
    var m = Machine.new(Profile.ak(), seed_value)
    var g := FakeGun.new()
    g.mag = mag
    g.reserve = reserve
    g.hook(m)
    return [m, g]


## 以 dt 为步长推进 seconds 秒，返回全部事件
func run_for(m, seconds: float, dt: float, inp: Dictionary = {}) -> Array:
    var out: Array = []
    var n := int(round(seconds / dt))
    for i in n:
        out.append_array(m.step(dt, inp))
    return out


func names(evs: Array, filter: Array) -> Array:
    var r: Array = []
    for e in evs:
        if e["name"] in filter:
            r.append(String(e["name"]) + (":" + String(e["data"]["marker"]) if e["name"] == &"marker" else ""))
    return r


func count(evs: Array, n: StringName) -> int:
    var c := 0
    for e in evs:
        if e["name"] == n:
            c += 1
    return c


func run() -> void:
    t_matrix()
    t_reload_rates()
    t_reload_ammo()
    t_sprint_ads()
    t_fire()
    t_rng()
    t_death()
    t_buffer()
    t_switch()
    t_air()
    t_inspect()
    t_damage()
    t_reentrancy()
    t_fuzz()
    for f in failures:
        print("FAIL: ", f)
    print("[FPS-STATE] checks=%d failed=%d" % [checks, failures.size()])
    get_tree().quit(0 if failures.is_empty() else 1)


func t_matrix() -> void:
    # 期望表独立手写（不引用 Machine.INTERRUPTS）：每行 = 请求类别 -> 可被打断的当前动作
    var ok_over := {
        "reload": [A.FIRE, A.INSPECT],
        "melee": [A.FIRE, A.RELOAD_TAC, A.RELOAD_EMPTY, A.INSPECT, A.INTERACT],
        "throw": [A.FIRE, A.RELOAD_TAC, A.RELOAD_EMPTY, A.INSPECT, A.INTERACT],
        "interact": [A.INSPECT],
        "inspect": [],
        "switch": [A.DRAW, A.HOLSTER, A.FIRE, A.RELOAD_TAC, A.RELOAD_EMPTY, A.INSPECT, A.INTERACT],
    }
    for kind in ok_over:
        for a in [A.NONE, A.DRAW, A.HOLSTER, A.FIRE, A.RELOAD_TAC, A.RELOAD_EMPTY, A.MELEE, A.THROW, A.INTERACT, A.INSPECT]:
            var p := mk(1, 10, 60)
            var m = p[0]
            m.action = a
            var want: bool = a == A.NONE or a in ok_over[kind]
            var got: String = m.can_request(StringName(kind), 1)
            check((got == "") == want, "matrix %s during %d got '%s'" % [kind, a, got])
            if not want:
                check(got == "busy", "matrix busy reason %s/%d" % [kind, a])
    var p2 := mk(1, 30, 60)
    check(p2[0].can_request(&"reload") == "full", "reload full mag denied")
    var p3 := mk(1, 5, 0)
    check(p3[0].can_request(&"reload") == "no_reserve", "reload no reserve denied")
    check(p3[0].can_request(&"switch", 0) == "same", "switch same slot denied")


func t_reload_rates() -> void:
    var ref_names: Array = []
    var ref_ticks: Array = []
    var first := true
    for dt in [1.0 / 240.0, 1.0 / 120.0, 1.0 / 60.0, 1.0 / 30.0, 1.0 / 20.0, 0.1, 0.25, 1.0]:
        var p := mk(3, 10, 60)
        var m = p[0]
        check(m.request(&"reload"), "reload accepted dt=%f" % dt)
        var evs := run_for(m, 4.0, dt)
        var filt := [&"action_started", &"marker", &"reload_commit", &"action_finished", &"action_cancelled"]
        var ns := names(evs, filt)
        var ts: Array = []
        for e in evs:
            if e["name"] in filt:
                ts.append(e["data"]["tick"])
        if first:
            ref_names = ns
            ref_ticks = ts
            first = false
            check(ns == ["marker:mag_release", "marker:mag_stow", "marker:mag_draw", "marker:mag_hook", "reload_commit", "marker:mag_seat", "action_finished"], "reload event order %s" % str(ns))
            check(ts == [28, 108, 121, 175, 175, 200, 232], "reload ticks %s" % str(ts))
        else:
            check(ns == ref_names, "reload events same at dt=%f" % dt)
            check(ts == ref_ticks, "reload ticks same at dt=%f" % dt)
        check(p[1].commits == 1 and p[1].mag == 30 and p[1].reserve == 40, "reload settled once dt=%f" % dt)
        check(m.action == A.NONE, "reload ended dt=%f" % dt)
    var e := mk(3, 0, 60)
    e[0].request(&"reload")
    var ee := run_for(e[0], 4.0, 1.0 / 60.0)
    check(count(ee, &"reload_commit") == 1 and e[1].mag == 30, "empty reload commits once")


func t_reload_ammo() -> void:
    var a := mk(3, 10, 60)
    a[0].request(&"reload")
    run_for(a[0], 1.0, 1.0 / 60.0)
    check(a[0].request(&"switch", 1), "switch cancels reload")
    var ev := run_for(a[0], 3.0, 1.0 / 60.0)
    check(a[1].mag == 10 and a[1].commits == 0, "cancel before commit does not settle")
    var c := ev.filter(func(x): return x["name"] == &"action_cancelled")
    check(c.size() == 0, "cancel event emitted in the request call, not later")
    var b := mk(3, 10, 60)
    b[0].request(&"reload")
    run_for(b[0], 1.6, 1.0 / 60.0)
    check(b[1].commits == 1 and b[1].mag == 30, "commit reached before cancel")
    check(b[0].action == A.RELOAD_TAC, "reload still playing after commit")
    run_for(b[0], 0.0, 1.0 / 60.0)
    check(b[0].request(&"melee"), "melee cancels committed reload")
    check(b[0].action == A.MELEE and b[1].mag == 30 and b[1].reserve == 40, "committed ammo kept after cancel")
    check(b[0].last_deny == "", "no deny on accepted melee")
    # 取消的 reload 不再出标记
    var after := run_for(b[0], 1.0, 1.0 / 60.0)
    check(count(after, &"reload_commit") == 0 and "marker:hit" in names(after, [&"marker"]), "melee marker after cancel only")


func t_sprint_ads() -> void:
    var p := mk(2)
    var m = p[0]
    var inp := {"ads": true, "speed": 0.0}
    run_for(m, 0.5, 1.0 / 60.0, inp)
    check(m.ads > 0.99, "ads rises")
    inp = {"ads": true, "sprint": true, "speed": 5.0, "fire": true}
    var ev := run_for(m, 0.5, 1.0 / 60.0, inp)
    check(m.sprinting and m.move == M.SPRINT, "sprint state")
    check(m.ads < 0.01, "sprint drops ads")
    check(count(ev, &"shot") == 0, "no shots while sprinting")
    # 松开冲刺：锁射击 0.15s
    inp = {"ads": false, "sprint": false, "speed": 5.0, "fire": true}
    var ev2 := run_for(m, 0.1, 1.0 / 120.0, inp)
    check(count(ev2, &"shot") == 0, "fire locked just after sprint")
    var ev3 := run_for(m, 0.2, 1.0 / 120.0, inp)
    check(count(ev3, &"shot") >= 1, "fire after lock")
    var s := mk(2)
    s[0].step(0.1, {"sprint": true, "speed": 0.0})
    check(not s[0].sprinting, "no sprint without speed")
    var c := mk(2)
    run_for(c[0], 0.1, 0.01, {"sprint": true, "crouch": true, "speed": 5.0})
    check(not c[0].sprinting and c[0].move == M.CROUCH, "crouch blocks sprint")
    var r := mk(2, 10, 60)
    r[0].request(&"reload")
    run_for(r[0], 0.2, 0.01, {"ads": true})
    check(r[0].ads < 0.01, "no ads during reload")
    run_for(r[0], 0.3, 0.01, {"sprint": true, "speed": 5.0})
    check(r[0].action == A.RELOAD_TAC and r[0].sprinting, "sprint does not cancel reload")


func t_fire() -> void:
    for dt in [1.0 / 240.0, 1.0 / 60.0, 1.0 / 30.0, 0.1, 0.5]:
        var p := mk(5)
        var ev := run_for(p[0], 2.0, dt, {"fire": true})
        check(absi(count(ev, &"shot") - 20) <= 1, "auto cadence ~20 shots dt=%f got %d" % [dt, count(ev, &"shot")])
        check(p[1].mag == 30 - p[1].shots, "shots consume authority ammo")
    var d := mk(5, 3, 90)
    var ev2 := run_for(d[0], 4.0, 1.0 / 60.0, {"fire": true})
    check(count(ev2, &"shot") >= 3, "fires remaining")
    check(count(ev2, &"dry_fire") == 1, "dry fire once while held")
    check(d[1].commits == 1, "auto reload after dry")
    var e := mk(5, 0, 0)
    var ev3 := run_for(e[0], 1.0, 1.0 / 60.0, {"fire": true})
    check(count(ev3, &"dry_fire") == 1 and e[0].action == A.NONE and e[0].last_deny == "no_reserve", "dry no reserve")
    # 半自动
    var prof := Profile.ak()
    prof["auto"] = false
    var s = Machine.new(prof, 1)
    var g := FakeGun.new()
    g.hook(s)
    var ev4 := run_for(s, 1.0, 1.0 / 60.0, {"fire": true})
    check(count(ev4, &"shot") == 1, "semi single shot per press")
    run_for(s, 0.3, 1.0 / 60.0, {})
    var tot := 0
    for i in 2:
        tot += count(run_for(s, 0.02, 1.0 / 60.0, {"fire": true}), &"shot")
        run_for(s, 0.02, 1.0 / 60.0, {})
    check(tot >= 1, "semi press buffered during cooldown")
    # 连发序号
    var b := mk(5)
    var ev5 := run_for(b[0], 0.35, 1.0 / 60.0, {"fire": true})
    run_for(b[0], 1.0, 1.0 / 60.0, {})
    var ev6 := run_for(b[0], 0.15, 1.0 / 60.0, {"fire": true})
    var idx1: Array = ev5.filter(func(x): return x["name"] == &"shot").map(func(x): return x["data"]["index"])
    var idx2: Array = ev6.filter(func(x): return x["name"] == &"shot").map(func(x): return x["data"]["index"])
    check(idx1.size() > 2 and idx1[0] == 0 and idx1[1] == 1 and idx1[2] == 2, "burst index counts up")
    check(idx2.size() > 0 and idx2[0] == 0, "burst index resets after pause")


func t_rng() -> void:
    var jit := func(seed_value: int) -> Array:
        var p := mk(seed_value)
        var ev := run_for(p[0], 1.0, 1.0 / 60.0, {"fire": true})
        return ev.filter(func(x): return x["name"] == &"shot").map(func(x): return x["data"]["jitter"])
    var a: Array = jit.call(11)
    var b: Array = jit.call(11)
    var c: Array = jit.call(12)
    check(a.size() >= 9 and a == b, "same seed same jitter")
    check(a != c, "different seed different jitter")
    seed(123)
    var g1 := randf()
    seed(123)
    jit.call(11)
    check(randf() == g1, "global random untouched")


func t_death() -> void:
    var p := mk(1, 10, 60)
    var m = p[0]
    m.request(&"reload")
    run_for(m, 0.5, 1.0 / 60.0, {"ads": true})
    var got := []
    m.event_emitted.connect(func(n, d): got.append([n, d]))
    m.die()
    check(m.action == A.NONE and m.dead, "death clears action")
    var cancelled: Array = got.filter(func(x): return x[0] == &"action_cancelled")
    check(cancelled.size() == 1 and cancelled[0][1]["reason"] == &"death", "death cancel event")
    check(not m.request(&"melee") and m.last_deny == "dead", "dead denies requests")
    var ev := run_for(m, 1.0, 1.0 / 60.0, {"fire": true, "ads": true})
    check(count(ev, &"shot") == 0 and count(ev, &"reload_commit") == 0 and m.ads < 0.01, "dead machine silent")
    m.on_damaged(30.0)
    check(m.hit == 0.0, "no damage layer after death")
    m.revive()
    check(m.request(&"melee"), "revive allows actions")
    m.die()
    m.die()
    check(m.dead, "double die safe")


func t_buffer() -> void:
    var p := mk(1, 10, 60)
    var m = p[0]
    m.start_draw()
    run_for(m, 0.3, 1.0 / 60.0)
    check(not m.request(&"reload") and m.last_deny == "busy", "reload busy during draw")
    run_for(m, 0.3, 1.0 / 60.0)
    check(m.action == A.RELOAD_TAC, "buffered reload starts after draw")
    var q := mk(1, 10, 60)
    q[0].start_draw()
    run_for(q[0], 0.1, 1.0 / 60.0)
    q[0].request(&"reload")
    run_for(q[0], 0.6, 1.0 / 60.0)
    check(q[0].action == A.NONE, "stale buffer expires")
    var r := mk(1, 10, 60)
    r[0].start_draw()
    run_for(r[0], 0.3, 0.01)
    r[0].request(&"melee")
    run_for(r[0], 0.2, 0.01)
    check(r[0].action == A.MELEE, "buffered melee starts after draw")


func t_switch() -> void:
    var p := mk(1)
    var m = p[0]
    check(m.request(&"switch", 2), "switch accepted")
    var ev := run_for(m, 1.0, 1.0 / 60.0)
    check(names(ev, [&"action_started", &"swap", &"action_finished"]) == ["action_finished", "swap", "action_started", "action_finished"], "holster-swap-draw order %s" % str(names(ev, [&"action_started", &"swap", &"action_finished"])))
    check(m.slot == 2 and m.action == A.NONE, "slot updated")
    var q := mk(1)
    q[0].request(&"switch", 1)
    run_for(q[0], 0.1, 1.0 / 60.0)
    check(q[0].request(&"switch", 2), "switch during holster retargets")
    var ev2 := run_for(q[0], 1.0, 1.0 / 60.0)
    check(q[0].slot == 2 and count(ev2, &"swap") == 1, "latest slot wins, single swap")
    var d := mk(1)
    d[0].request(&"switch", 1)
    run_for(d[0], 0.1, 1.0 / 60.0)
    d[0].die()
    run_for(d[0], 1.0, 1.0 / 60.0)
    check(d[0].slot == 0 and d[0].action == A.NONE, "death during holster never swaps")


func t_air() -> void:
    var p := mk(1)
    var m = p[0]
    var ev: Array = m.step(1.0 / 60.0, {"on_floor": false, "vy": 5.0})
    check(count(ev, &"jump") == 1 and m.move == M.AIR, "jump event + air")
    run_for(m, 0.3, 1.0 / 60.0, {"on_floor": false, "vy": -10.0})
    var ev2: Array = m.step(1.0 / 60.0, {"on_floor": true, "vy": 0.0, "speed": 0.0})
    var land: Array = ev2.filter(func(x): return x["name"] == &"land")
    check(land.size() == 1 and absf(land[0]["data"]["strength"] - 0.6) < 0.001, "land strength 0.6")
    check(m.move == M.LAND and m.land_w > 0.9, "land state")
    run_for(m, 0.4, 1.0 / 60.0, {"speed": 0.0})
    check(m.move == M.IDLE and m.land_w == 0.0, "land recovers to idle")
    var q := mk(1)
    q[0].step(1.0 / 60.0, {"on_floor": false, "vy": -1.0})
    var ev3 := run_for(q[0], 0.1, 1.0 / 60.0, {"on_floor": true})
    check(count(ev3, &"land") == 0, "small drop no land")
    var w := mk(1)
    run_for(w[0], 0.1, 1.0 / 60.0, {"speed": 3.0})
    check(w[0].move == M.WALK, "walk state")


func t_inspect() -> void:
    var p := mk(1)
    var m = p[0]
    check(m.request(&"inspect"), "inspect from idle")
    check(m.action == A.INSPECT, "inspect action")
    run_for(m, 0.2, 1.0 / 60.0, {"fire": true})
    check(m.action == A.FIRE and p[1].shots >= 1, "fire cancels inspect")
    var q := mk(1)
    q[0].request(&"inspect")
    run_for(q[0], 0.2, 1.0 / 60.0, {"sprint": true, "speed": 5.0})
    check(q[0].action == A.NONE, "sprint cancels inspect")
    var r := mk(1)
    run_for(r[0], 0.4, 1.0 / 60.0, {"ads": true})
    check(not r[0].request(&"inspect") and r[0].last_deny == "not_idle", "no inspect while ads")
    var s := mk(1)
    s[0].request(&"inspect")
    run_for(s[0], 0.1, 1.0 / 60.0, {"ads": true})
    check(s[0].action == A.NONE, "ads cancels inspect")
    var t := mk(1)
    t[0].request(&"inspect")
    run_for(t[0], 3.5, 1.0 / 60.0)
    check(t[0].action == A.NONE and count(t[0].events, &"action_cancelled") == 0, "inspect finishes")


func t_damage() -> void:
    var p := mk(1, 10, 60)
    var m = p[0]
    m.request(&"reload")
    run_for(m, 0.5, 1.0 / 60.0)
    m.on_damaged(25.0, Vector2(1, 0))
    check(m.hit == 0.5 and m.action == A.RELOAD_TAC, "damage layer does not cancel reload")
    m.on_damaged(100.0)
    check(m.hit == 1.0, "damage layer clamps")
    run_for(m, 0.5, 1.0 / 60.0)
    check(m.hit < 0.5, "hit decays")
    run_for(m, 1.0, 1.0 / 60.0)
    check(m.hit == 0.0, "hit decays to zero")
    check(m.snapshot().has("hit") and m.snapshot().has("ads") and m.snapshot().has("sprint"), "snapshot keys")


func t_reentrancy() -> void:
    var p := mk(1, 10, 60)
    var m = p[0]
    var fired := [false]
    var cb := func(n, d):
        if n == &"marker" and d["marker"] == &"mag_release" and not fired[0]:
            fired[0] = true
            m.request(&"melee")
    m.event_emitted.connect(cb)
    m.request(&"reload")
    var ev := run_for(m, 3.0, 1.0 / 60.0)
    check(fired[0] and count(ev, &"reload_commit") == 0 and p[1].mag == 10, "marker handler may cancel reload")
    check(count(ev, &"action_cancelled") == 1 and m.action == A.NONE, "single cancel, ends clean")
    m.event_emitted.disconnect(cb)


func t_fuzz() -> void:
    var logs: Array = []
    for run_i in 2:
        var r := RandomNumberGenerator.new()
        r.seed = 99
        var p := mk(5, 30, 120)
        var m = p[0]
        var log: Array = []
        var flags := {"ok": true}
        var inp := {}
        var cb := func(n, _d):
            if n == &"shot" and (m.sprinting or m.action != A.FIRE or m._fire_lock > 0 or m.dead):
                flags["ok"] = false
        m.event_emitted.connect(cb)
        for i in 20000:
            if i % 7 == 0:
                inp = {"fire": r.randf() < 0.5, "ads": r.randf() < 0.4, "sprint": r.randf() < 0.3, "crouch": r.randf() < 0.15,
                    "speed": r.randf() * 6.0, "on_floor": r.randf() < 0.9, "vy": r.randf_range(-12.0, 5.0)}
            if r.randf() < 0.02:
                var k: StringName = [&"reload", &"melee", &"throw", &"interact", &"inspect", &"switch"][r.randi() % 6]
                m.request(k, r.randi() % 3)
            if r.randf() < 0.003:
                m.on_damaged(r.randf() * 40.0, Vector2(r.randf(), r.randf()))
            var dt: float = [1.0 / 144.0, 1.0 / 60.0, 1.0 / 30.0, 0.1][r.randi() % 4]
            var evs: Array = m.step(dt, inp)
            for e in evs:
                log.append("%s@%d" % [e["name"], e["data"]["tick"]])
            if m.ads < 0.0 or m.ads > 1.0 or p[1].mag < 0 or p[1].mag > 30 or p[1].reserve < 0:
                flags["ok"] = false
            if m.action == A.NONE and m._act_dur != 0:
                flags["ok"] = false
        m.event_emitted.disconnect(cb)
        check(flags["ok"], "fuzz invariants run %d" % run_i)
        logs.append(log)
    check(logs[0].size() > 500 and logs[0] == logs[1], "fuzz replay identical (%d events)" % logs[0].size())
