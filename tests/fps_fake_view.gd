extends Node3D
## 测试用假视图：没有骨骼/IK，但换弹相关的公开语义与真实的 fps_ak_reload_view.gd 一致
## （rate / reload_t / pending_begin / attempt / advance / cancel_reload / reset_demo / sample / _pose，
## 并且用的是真实的 fps_reload_rules.gd 与 fps_reload_timeline.gd），用来验证导演对视图的驱动方式。
const Rules := preload("res://scripts/fps/ak/fps_reload_rules.gd")
const Timeline := preload("res://scripts/fps/ak/fps_reload_timeline.gd")

var automatic := true
var camera: Camera3D
var failure := ""
var motion_strength := 1.0
var motion_clock := 0.0
var rules := Rules.new()
var weapon: Node3D
var amount := 0.0
var reload_t := 0.0
var rate := 0.0
var pending_begin := false
var attempt := {}
var settle := {}
var wants_ads := false
var hand_action := {}           # 导演每帧写入的手部动作 {a, p}（与真实视图同名）
var prop_kind := ""
var event_log: Array = []
var request_failures: Array = []
var pose_log: Array = []        # 每次 _pose 的 [ads, t]
var sample_log: Array = []      # 每次 sample 的 ads
var reset_count := 0


func _init() -> void:
    weapon = Node3D.new()
    weapon.name = "Weapon"
    add_child(weapon)
    var m := Node3D.new()
    m.name = "WPN_Muzzle"
    weapon.add_child(m)
    var port := Node3D.new()
    port.name = "WPN_EjectionPort"
    port.position = Vector3(0.029, 0.078, -0.045)
    weapon.add_child(port)


func request_reload() -> Dictionary:
    if rate != 0.0 or pending_begin:
        return {"ok": false, "reason": "busy"}
    pending_begin = true
    return {"ok": true, "pending": amount > 0.0}


func cancel_reload() -> Dictionary:
    if pending_begin and rate == 0.0:
        pending_begin = false
        return {"ok": true, "reason": "pending_dropped"}
    if rate <= 0.0:
        return {"ok": false, "reason": "not_reloading"}
    var r := rules.cancel(attempt.get("token", -1), reload_t >= Timeline.T_HOOK)
    if r.ok:
        rate = -Timeline.CANCEL_RATE
    return r


func reset_demo() -> void:
    reset_count += 1
    motion_clock = 0.0
    rate = 0.0
    reload_t = 0.0
    pending_begin = false
    attempt = {}
    settle.clear()
    rules.reset()
    sample(amount)


func reloading() -> bool:
    return rate != 0.0


func advance(delta: float) -> void:
    if delta < 0:
        return
    if pending_begin and rate == 0.0:
        if amount > 0.0:
            motion_clock += delta
            sample(move_toward(amount, 0.0, delta / 0.4))
            return
        var b := rules.begin()
        pending_begin = false
        if b.ok:
            attempt = b
            rate = 1.0
            reload_t = 0.0
    if rate == 0.0:
        motion_clock += delta
        sample(move_toward(amount, 1.0 if wants_ads else 0.0, delta / 0.4))
        return
    _step_timeline(delta)


func _step_timeline(delta: float) -> void:
    var clock_start := motion_clock
    var time_start := reload_t
    var target := reload_t + delta * rate
    if rate > 0:
        target = minf(target, Timeline.T_END)
    else:
        target = maxf(target, 0.0)
    for m in Timeline.crossed(reload_t, target):
        motion_clock = clock_start + absf(float(m[1]) - time_start) / maxf(absf(rate), 0.0001)
        reload_t = m[1]
        _pose(0.0, reload_t)
        var event: String = m[0] if rate > 0 else Rules.INVERSE.get(m[0], "")
        if event != "":
            _request(event)
    reload_t = target
    motion_clock = clock_start + delta
    if rate < 0 and reload_t <= 0.0:
        _request("reload_abort")
        rate = 0.0
        reload_t = 0.0
    elif rate > 0 and reload_t >= Timeline.T_END:
        rate = 0.0
        reload_t = 0.0
    _pose(0.0, reload_t if rate != 0.0 else 0.0)


func _request(event: String) -> void:
    var r := rules.request(attempt.get("token", -1), event)
    event_log.append({"event": event, "t": reload_t, "ok": r.ok})
    if not r.ok:
        request_failures.append("%s@%.3f:%s" % [event, reload_t, r.reason])


func sample(value: float) -> void:
    amount = clampf(value, 0, 1)
    sample_log.append(amount)
    _pose(amount, reload_t if rate != 0.0 else 0.0)


func _pose(ads: float, t: float) -> void:
    amount = ads
    pose_log.append([ads, t])
