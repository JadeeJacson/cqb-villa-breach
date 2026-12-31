class_name FpsStateMachine
extends RefCounted
## 第一人称状态机（纯逻辑，不依赖任何节点/场景，可在 headless 下逐帧推演）。
##
## 分层：移动层 Move、动作层 Action、瞄准层 ads(0..1 连续)、受击层 hit(叠加，不打断动作)。
## 时间：内部固定 120Hz 墙钟 tick，动作相位按锁存速率推进；4Hz~240Hz 的外部帧率得到同一串事件。
## 弹药：唯一权威在 Weapon。本机只通过 mag_query/reserve_query 读取，
##       开火发 "shot"、换弹在提交标记（如 mag_seat）发 "reload_commit"，由 Weapon 在事件里结算。
##       未到提交标记就被取消的换弹不会结算。
## 随机：表现用抖动来自显式种子的 RandomNumberGenerator 实例，不碰全局 randf。
## 事件：signal event_emitted 同步发出（Weapon 可当场扣弹，下一 tick 即可见），同时记入 events。

signal event_emitted(event_name: StringName, data: Dictionary)

const TPS := 120
const TICK := 1.0 / 120.0
const MAX_CATCHUP := 2.0

enum Move { IDLE, WALK, SPRINT, CROUCH, AIR, LAND }
enum Action { NONE, DRAW, HOLSTER, FIRE, RELOAD_TAC, RELOAD_EMPTY, MELEE, THROW, INTERACT, INSPECT }

const SPRINT_SPEED_MIN := 0.5
const SPRINT_EXIT_FIRE_LOCK := 0.15
const BUFFER_SECONDS := 0.2
const SEMI_PRESS_BUFFER := 0.12
const LAND_SECONDS := 0.25
const LAND_MIN_SPEED := 4.0
const LAND_FULL_SPEED := 14.0
const BURST_RESET := 0.35
const INSPECT_ADS_MAX := 0.05

## 打断矩阵：请求类别 -> 可被它打断的当前动作。NONE 永远可开始；不在表内的当前动作 = "busy"。
const INTERRUPTS := {
    &"reload": [Action.FIRE, Action.INSPECT],
    &"melee": [Action.FIRE, Action.RELOAD_TAC, Action.RELOAD_EMPTY, Action.INSPECT, Action.INTERACT],
    &"throw": [Action.FIRE, Action.RELOAD_TAC, Action.RELOAD_EMPTY, Action.INSPECT, Action.INTERACT],
    &"interact": [Action.INSPECT],
    &"inspect": [],
    &"switch": [Action.DRAW, Action.HOLSTER, Action.FIRE, Action.RELOAD_TAC, Action.RELOAD_EMPTY, Action.INSPECT, Action.INTERACT],
}
## 这些动作进行中不能抬 ADS
const ADS_BLOCKED := [Action.DRAW, Action.HOLSTER, Action.RELOAD_TAC, Action.RELOAD_EMPTY, Action.MELEE, Action.THROW, Action.INTERACT, Action.INSPECT]
## 这些动作进行中不能"开始"冲刺（已在冲刺则保持）
const SPRINT_ENTRY_BLOCKED := [Action.MELEE, Action.THROW, Action.INTERACT]

var profile: Dictionary = {}
var mag_query: Callable = Callable()
var reserve_query: Callable = Callable()
## Optional per-weapon chamber latch (absent = original behavior).
var charge_query: Callable = Callable()
## Only the action clock is retimed; fire cadence, movement and input buffers use wall ticks.
## Latch at begin so a perk change cannot move an in-flight commit relative to its pose.
var action_speed_query: Callable = Callable()
var action_rate := 1.0
var _charge_only := false
var rng := RandomNumberGenerator.new()

var move: int = Move.IDLE
var action: int = Action.NONE
var slot: int = 0
var ads: float = 0.0
var sprinting := false
var dead := false
var hit: float = 0.0
var hit_dir := Vector2.ZERO
var sprint_w: float = 0.0
var crouch_w: float = 0.0
var air_w: float = 0.0
var land_w: float = 0.0
var last_deny := ""
var events: Array = []

var _inp: Dictionary = {}
var _acc := 0.0
var _tick_n := 0
var _act_id := 0
var _act_tick := 0.0
var _act_dur := 0
var _markers: Array = []
var _marker_i := 0
var _committed := false
var _commit_name := ""
var _pending_slot := 0
var _was_floor := true
var _peak_fall := 0.0
var _land_t := 0
var _fire_lock := 0
var _next_fire_tick := 0
var _last_shot_tick := -100000
var _burst_index := 0
var _prev_fire := false
var _semi_until := -1
var _dry_latched := false
var _buffer: Dictionary = {}
# Opt-in knife combo; guns retain their original fire/reload/melee path.
var _combo_stage := 0
var _combo_queued := false

func _knife() -> bool:
    return bool(profile.get("melee_weapon", false))

func _knife_attack() -> bool:
    if dead or sprinting or _fire_lock > 0:
        return false
    if action == Action.MELEE:
        var definition: Dictionary = profile.combo[_combo_stage - 1]
        if _combo_stage < 3 and action_time() >= float(definition.queue_open):
            _combo_queued = true # One buffered next stage; never queue multiple swings.
            return true
        return false
    if action not in [Action.NONE, Action.INSPECT]:
        return false
    _begin_combo(1)
    return true

func _begin_combo(stage: int) -> void:
    if action != Action.NONE:
        _cancel(&"knife_attack")
    _combo_stage = stage
    _combo_queued = false
    _begin(Action.MELEE, &"melee", "knife_attack")



func _init(p_profile: Dictionary = {}, seed_value: int = 1) -> void:
    profile = p_profile
    rng.seed = seed_value


## ---- 外部入口 ----

func step(dt: float, inputs: Dictionary) -> Array:
    events.clear()
    _inp = inputs
    _acc = minf(_acc + maxf(dt, 0.0), MAX_CATCHUP)
    while _acc >= TICK - 1e-7:
        _acc -= TICK
        _tick()
    return events


func start_draw() -> bool:
    if dead:
        return false
    _begin(Action.DRAW, &"draw", "start")
    return true


func request(kind: StringName, arg: Variant = null) -> bool:
    if _knife() and kind == &"melee":
        var accepted := _knife_attack()
        last_deny = "" if accepted else ("dead" if dead else "busy")
        return accepted
    var reason := can_request(kind, arg)
    if reason == "":
        _execute(kind, arg)
        last_deny = ""
        return true
    last_deny = reason
    if reason == "busy" and kind != &"inspect" and not (kind == &"reload" and _is_reload(action)):
        _buffer = {"kind": kind, "arg": arg, "until": _tick_n + _ticks(BUFFER_SECONDS)}
    return false


## 返回 "" 表示现在可以开始；否则是拒绝原因：dead / busy / full / no_reserve / not_idle / same
func can_request(kind: StringName, arg: Variant = null) -> String:
    if dead:
        return "dead"
    match kind:
        &"reload":
            if _knife():
                return "no_reload"
            if _mag() >= int(profile.get("capacity", 30)) and not _needs_charge():
                return "full"
            if _reserve() <= 0 and not (_needs_charge() and _mag() > 0):
                return "no_reserve"
        &"inspect":
            if move == Move.AIR or move == Move.SPRINT or move == Move.LAND or ads > INSPECT_ADS_MAX or sprint_w > 0.05:
                return "not_idle"
        &"switch":
            if int(arg) == slot and action != Action.HOLSTER:
                return "same"
    if _knife() and kind == &"switch" and action == Action.MELEE:
        return ""
    if action == Action.NONE:
        return ""
    if action in INTERRUPTS.get(kind, []):
        return ""
    return "busy"


func die() -> void:
    if dead:
        return
    _buffer = {}
    _cancel(&"death")
    dead = true
    _emit(&"died", {})


func revive() -> void:
    dead = false
    ads = 0.0
    hit = 0.0
    sprinting = false
    sprint_w = 0.0
    _buffer = {}
    _cancel(&"revive")


func on_damaged(amount: float, dir: Vector2 = Vector2.ZERO) -> void:
    if dead:
        return
    hit = minf(1.0, hit + amount / 50.0)
    hit_dir = dir
    _emit(&"damaged", {"amount": amount, "dir": dir, "hit": hit})


func action_time() -> float:
    return float(_act_tick) * TICK


func action_progress() -> float:
    if action == Action.NONE or _act_dur <= 0:
        return 0.0
    return clampf(float(_act_tick) / float(_act_dur), 0.0, 1.0)


func snapshot() -> Dictionary:
    return {
        "move": move, "action": action, "action_t": action_time(), "action_p": action_progress(),
        "ads": ads, "sprint": sprint_w, "crouch": crouch_w, "air": air_w, "land": land_w,
        "hit": hit, "hit_dir": hit_dir, "dead": dead, "slot": slot, "charge_only": _charge_only,
        "combo_stage": _combo_stage, "attack_id": _act_id,
    }


## ---- 内部 ----

static func _ticks(seconds: float) -> int:
    return maxi(1, roundi(seconds * TPS))


func _is_reload(a: int) -> bool:
    return a == Action.RELOAD_TAC or a == Action.RELOAD_EMPTY


func _mag() -> int:
    return int(mag_query.call()) if mag_query.is_valid() else 0


func _needs_charge() -> bool:
    return charge_query.is_valid() and bool(charge_query.call())


func _reserve() -> int:
    return int(reserve_query.call()) if reserve_query.is_valid() else 0


func _emit(event_name: StringName, data: Dictionary) -> void:
    data["tick"] = _tick_n
    events.append({"name": event_name, "data": data})
    event_emitted.emit(event_name, data)


func _tick() -> void:
    _tick_n += 1
    if dead:
        ads = move_toward(ads, 0.0, TICK * maxf(float(_inp.get("ads_speed_scale", 1.0)), 0.01) / maxf(float(profile.get("ads_time", 0.16)), 0.01))
        sprint_w = move_toward(sprint_w, 0.0, TICK / 0.15)
        hit = move_toward(hit, 0.0, TICK * 3.0)
        return
    _update_move()
    _update_ads()
    _update_action()
    _update_buffer()
    _update_fire()
    hit = move_toward(hit, 0.0, TICK * 3.0)


func _update_move() -> void:
    var on_floor: bool = _inp.get("on_floor", true)
    var speed: float = _inp.get("speed", 0.0)
    var vy: float = _inp.get("vy", 0.0)
    var crouch_in: bool = _inp.get("crouch", false)
    var sprint_in: bool = _inp.get("sprint", false)
    var prev := move
    if not on_floor:
        if _was_floor:
            _peak_fall = 0.0
            if vy > 2.0:
                _emit(&"jump", {"vy": vy})
        _peak_fall = maxf(_peak_fall, -vy)
    elif not _was_floor:
        if _peak_fall >= LAND_MIN_SPEED:
            _land_t = _ticks(LAND_SECONDS)
            _emit(&"land", {"strength": clampf(inverse_lerp(LAND_MIN_SPEED, LAND_FULL_SPEED, _peak_fall), 0.0, 1.0)})
        _peak_fall = 0.0
    _was_floor = on_floor
    if _land_t > 0 and on_floor:
        _land_t -= 1
    # 冲刺：贴地、有速度、没蹲；起步不能在近战/投掷/互动期间，已在冲刺则保持
    var can_sprint: bool = sprint_in and on_floor and speed > SPRINT_SPEED_MIN and not crouch_in
    if can_sprint and not sprinting and action in SPRINT_ENTRY_BLOCKED:
        can_sprint = false
    if can_sprint and not sprinting:
        if action == Action.INSPECT:
            _cancel(&"sprint")
        sprinting = true
        _emit(&"sprint_start", {})
    elif not can_sprint and sprinting:
        sprinting = false
        _fire_lock = _ticks(SPRINT_EXIT_FIRE_LOCK)
        _emit(&"sprint_end", {})
    if _fire_lock > 0:
        _fire_lock -= 1
    if not on_floor:
        move = Move.AIR
    elif _land_t > 0:
        move = Move.LAND
    elif sprinting:
        move = Move.SPRINT
    elif crouch_in:
        move = Move.CROUCH
    elif speed > 0.1:
        move = Move.WALK
    else:
        move = Move.IDLE
    if move != prev:
        _emit(&"move_changed", {"from": prev, "to": move})
    if action == Action.INSPECT and (move == Move.AIR or move == Move.SPRINT):
        _cancel(&"move")
    sprint_w = move_toward(sprint_w, 1.0 if sprinting else 0.0, TICK / (0.2 if sprinting else 0.15))
    crouch_w = move_toward(crouch_w, 1.0 if (crouch_in and on_floor) else 0.0, TICK / 0.2)
    air_w = move_toward(air_w, 0.0 if on_floor else 1.0, TICK / 0.12)
    land_w = float(_land_t) / float(_ticks(LAND_SECONDS))


func _update_ads() -> void:
    var want: bool = _inp.get("ads", false) and not bool(profile.get("ads_disabled", false))
    if want and action == Action.INSPECT:
        _cancel(&"ads")
    var allowed := not bool(profile.get("ads_disabled", false)) and not sprinting and not (action in ADS_BLOCKED)
    if _is_reload(action) and profile.get("reload_ads", false) and not sprinting:
        allowed = not bool(profile.get("ads_disabled", false))
    ads = move_toward(ads, 1.0 if (want and allowed) else 0.0, TICK * maxf(float(_inp.get("ads_speed_scale", 1.0)), 0.01) / maxf(float(profile.get("ads_time", 0.16)), 0.01))


func _update_action() -> void:
    if action == Action.NONE:
        return
    _act_tick += action_rate
    var id := _act_id
    while _marker_i < _markers.size() and int(_markers[_marker_i][0]) <= _act_tick:
        var m: Array = _markers[_marker_i]
        _marker_i += 1
        _emit(&"marker", {"action": action, "marker": StringName(m[2]), "stage":_combo_stage, "attack_id":_act_id})
        if id != _act_id:
            return
        if not _committed and _commit_name != "" and String(m[2]) == _commit_name:
            _committed = true
            _emit(&"reload_commit", {"kind": action})
            if id != _act_id:
                return
    if _act_tick >= _act_dur:
        _finish()


func _finish() -> void:
    var done := action
    var id := _act_id
    _emit(&"action_finished", {"action": done, "committed": _committed})
    if id != _act_id:
        return
    action = Action.NONE
    _act_dur = 0
    _markers = []
    if _knife() and done == Action.MELEE:
        var next := _combo_stage + 1 if _combo_queued and _combo_stage < 3 else 0
        _combo_stage = 0
        _combo_queued = false
        if next > 0 and not dead:
            _begin_combo(next)
    if done == Action.HOLSTER:
        slot = _pending_slot
        _emit(&"swap", {"slot": slot})
        if action == Action.NONE and not dead:
            _begin(Action.DRAW, &"draw", "swap")


func _update_buffer() -> void:
    if _buffer.is_empty():
        return
    if _tick_n > int(_buffer["until"]):
        _buffer = {}
        return
    var reason := can_request(_buffer["kind"], _buffer["arg"])
    if reason == "":
        var b := _buffer
        _buffer = {}
        _execute(b["kind"], b["arg"])
    elif reason != "busy":
        _buffer = {}


func _update_fire() -> void:
    var fire_in: bool = _inp.get("fire", false)
    var pressed := fire_in and not _prev_fire
    _prev_fire = fire_in
    if _knife():
        if pressed:
            _knife_attack()
        return
    if not fire_in:
        _dry_latched = false
    if pressed:
        _semi_until = _tick_n + _ticks(SEMI_PRESS_BUFFER)
    var auto: bool = profile.get("auto", false)
    var want := (auto and fire_in) or _semi_until >= _tick_n
    if not want:
        return
    if sprinting or _fire_lock > 0:
        _semi_until = -1
        return
    if not (action == Action.NONE or action == Action.INSPECT):
        return
    if _tick_n < _next_fire_tick:
        return
    if _needs_charge() and _mag() > 0:
        request(&"reload")
        return
    if _mag() <= 0:
        if not _dry_latched:
            _dry_latched = true
            _emit(&"dry_fire", {})
            _semi_until = -1
            request(&"reload")
        return
    _semi_until = -1
    var interval := _ticks(float(profile.get("fire_interval", 0.1)))
    if _tick_n - _last_shot_tick > _ticks(BURST_RESET):
        _burst_index = 0
    _begin(Action.FIRE, &"fire", "fire")
    _act_dur = interval
    _next_fire_tick = _tick_n + interval
    _last_shot_tick = _tick_n
    var idx := _burst_index
    _burst_index += 1
    _emit(&"shot", {"index": idx, "jitter": Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))})


func _execute(kind: StringName, arg: Variant) -> void:
    match kind:
        &"reload":
            if _needs_charge() and _mag() > 0 and profile.has("reload_charge"):
                _begin(Action.RELOAD_EMPTY, &"reload_charge", "reload")
                return
            var empty := _mag() <= 0
            _begin(Action.RELOAD_EMPTY if empty else Action.RELOAD_TAC, &"reload_empty" if empty else &"reload_tac", "reload")
        &"melee":
            _begin(Action.MELEE, &"melee", "melee")
        &"throw":
            _begin(Action.THROW, &"throw", "throw")
        &"interact":
            _begin(Action.INTERACT, &"interact", "interact")
        &"inspect":
            var empty_check := profile.has("inspect_empty") and _mag() == 0
            _begin(Action.INSPECT, &"inspect_empty" if empty_check else &"inspect", "inspect")
        &"switch":
            _pending_slot = int(arg)
            if action != Action.HOLSTER:
                _begin(Action.HOLSTER, &"holster", "switch")


func _cancel(reason: StringName) -> void:
    _combo_stage = 0
    _combo_queued = false
    if action == Action.NONE:
        return
    var was := action
    _act_id += 1
    action = Action.NONE
    _act_dur = 0
    _markers = []
    _emit(&"action_cancelled", {"action": was, "reason": reason, "committed": _committed})


func _begin(a: int, def_key: StringName, reason: String) -> void:
    if action != Action.NONE:
        _cancel(StringName(reason))
    var def: Dictionary = profile.get(String(def_key), {}) if def_key != &"fire" else {}
    if _knife() and a == Action.MELEE:
        def = profile.combo[_combo_stage - 1]
    _act_id += 1
    action = a
    action_rate = float(action_speed_query.call(a)) if action_speed_query.is_valid() else 1.0
    if not is_finite(action_rate) or action_rate <= 0.0:
        action_rate = 1.0
    _act_tick = 0.0
    _act_dur = _ticks(float(def.get("dur", 0.1)))
    _committed = false
    _charge_only = def_key == &"reload_charge"
    _commit_name = String(def.get("commit", ""))
    _markers = []
    _marker_i = 0
    var i := 0
    for k in (def.get("markers", {}) as Dictionary):
        _markers.append([_ticks(float(def["markers"][k])), i, String(k)])
        i += 1
    _markers.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0] or (x[0] == y[0] and x[1] < y[1]))
    _emit(&"action_started", {"action": a})
