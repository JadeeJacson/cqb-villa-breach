extends Node
## 第一人称导演：把状态机（动作的唯一时间源）、枪身姿态管线、V4 手臂视图和旧的 Weapon（弹道/弹药/音效）接成一条线。
##
## 谁管什么（单一来源）：
##   状态机 FpsStateMachine —— 现在在做什么、做到哪、哪一刻开枪/换弹提交/近战命中/投掷出手/切枪生效。
##   Weapon                 —— 弹药、弹匣、弹道、命中、枪声（沿用，一个字不改）。导演只在状态机说“开火”时调 try_fire。
##   姿态管线               —— 枪身整体偏移（后坐/冲刺/拔收枪/近战/落地…），刚体偏移乘在视图上，手臂跟着枪走。
##   V4 视图                —— 手臂/手套/双袖/换弹的手与弹匣（时间轴在视图里，导演只设 rate 与读 reload_t）。
## 只在当前武器是“步枪”槽时接管（默认 AR 槽）；其它槽仍走旧路径，直到 P5 让手枪/霰弹复用这条管线。
## 回退：WeaponManager.USE_FPS_PIPELINE = false 即整条管线不挂，行为与改动前一致。
##
## 不写 class_name：WeaponManager 里用 preload 引用，避免 headless 全局类表没更新时解析失败；
## 对 WeaponManager/Player/视图一律鸭子类型调用，测试里用假对象即可。

const Machine := preload("res://scripts/fps/core/fps_state_machine.gd")
const Profiles := preload("res://scripts/fps/core/fps_weapon_profile.gd")
const Pipe := preload("res://scripts/fps/core/fps_pose_pipeline.gd")
const HandAction := preload("res://scripts/fps/ak/fps_hand_action.gd")

const VIEW_PATH := "res://scripts/fps/ak/fps_ak_v4_view.gd"
const VIEW_FOV := 75.0               # V4 手臂是按 75° 标定的；旧视图相机固定 50°
const LEGACY_FOV := 50.0
const SEED := 20261021
const MOTION_STRENGTH := 0.7         # 视图自带的待机/换弹手部微动强度（COD 基调：收敛一点）
const RELOAD_REWIND := 2.2           # 提交前取消换弹：视图倒放速度 = 换弹倍速 × 2.2
const PORT_POS := Vector3(0.03, 0.05, -0.09)   # 抛壳口在视图枪上的位置（估值，实机校准）
const BASE_RELOAD_TIME := 2.15       # AR 的 data.reload_time 基准；抑制器等惩罚按比例拉长动画

var wm                # WeaponManager（或测试假对象）
var player
var rig
var view              # fps_ak_v4_view 实例
var weapon            # 被接管的 Weapon
var slot := -1
var sm                # FpsStateMachine
var pipe := Pipe.new()
## 音效出口：Callable(key: String, db: float, pitch: float)；WeaponManager 提供
var sfx := Callable()
## 输入出口：Callable(action: String) -> bool；测试里替换
var input_source := Callable()

var _managed := false
var _dead := false
var _profile: Dictionary = {}
var _reload_speed := Profiles.AK_RELOAD_SPEED
var _serial := 0
var _throw_kind := "flash"
var _fire_latch := false
var _last_hp := 0.0
var _hud: Node = null
var _hud_t := 0.0
var _bus_connected := false
var _view_end_pending := false     # 状态机已结束换弹，等视图把最后一帧（reload_end）播完


func _init() -> void:
    process_priority = 300


## 找步枪槽并装配视图。失败（没有步枪槽/视图资源加载失败）返回 false，调用方应丢弃导演并保持旧路径。
func setup(p_wm, p_player, p_rig, view_factory: Callable = Callable()) -> bool:
    wm = p_wm
    player = p_player
    rig = p_rig
    slot = -1
    for i in wm.weapons.size():
        var d = wm.weapons[i].data
        if String(d.model_kind) == "rifle":
            slot = i
            break
    if slot < 0:
        return false
    weapon = wm.weapons[slot]
    var v
    if view_factory.is_valid():
        v = view_factory.call()
    else:
        var script = load(VIEW_PATH)
        if script == null:
            return false
        v = script.new()
    if v == null:
        return false
    v.automatic = false              # 视图自己的“按键换弹/ADS”演示输入关掉，全部由导演驱动
    v.camera = rig.vm_cam
    if "motion_strength" in v:
        v.motion_strength = MOTION_STRENGTH
    rig.holder.add_child(v)
    if String(v.failure) != "":
        push_warning("FpsDirector: 视图装配失败，回退旧路径：%s" % String(v.failure))
        rig.holder.remove_child(v)
        v.queue_free()
        return false
    v.visible = false
    view = v
    _rebase_weapon_anchors()
    _build_profile()
    if player != null and "hp" in player:
        _last_hp = float(player.hp)
    _connect_bus()
    return true


## 枪口火光/曳光起点挂到视图枪的枪口锚点上，抛壳口放到机匣右侧 —— 特效从看得见的那把枪上出来
func _rebase_weapon_anchors() -> void:
    var gun: Node3D = view.weapon
    var muzzle := gun.find_child("WPN_Muzzle", true, false) as Node3D
    if muzzle != null and weapon._muzzle != null:
        weapon._muzzle.reparent(muzzle, false)
        weapon._muzzle.transform = Transform3D.IDENTITY
    var port := Node3D.new()
    port.name = "FpsEjectPort"
    gun.add_child(port)
    port.position = PORT_POS
    weapon._port = port


func _build_profile() -> void:
    var d = weapon.data
    _profile = Profiles.ak()
    _profile["capacity"] = int(d.mag_size)
    _profile["fire_interval"] = 60.0 / maxf(float(d.rpm), 1.0)
    _profile["auto"] = bool(d.auto_fire)
    _reload_speed = Profiles.AK_RELOAD_SPEED * BASE_RELOAD_TIME / maxf(float(d.reload_time), 0.3)
    var rd := Profiles.reload_def(_reload_speed)
    _profile["reload_tac"] = rd
    _profile["reload_empty"] = rd


func _connect_bus() -> void:
    if _bus_connected:
        return
    var tree := get_tree() if is_inside_tree() else null
    var bus: Node = tree.root.get_node_or_null("EventBus") if tree != null else null
    if bus != null and bus.has_signal("player_damaged"):
        bus.connect("player_damaged", _on_player_damaged)
        _bus_connected = true


# ============================================================
#  对 WeaponManager 的入口
# ============================================================

func is_managed() -> bool:
    return _managed and not _dead


## 当前武器变化后由 WeaponManager 调用：步枪槽 → 接管；其它 → 释放
func on_weapon_changed() -> void:
    if wm.current_index == slot and not _dead:
        _enter()
    else:
        _leave()


func set_dead(v: bool) -> void:
    if v == _dead:
        return
    _dead = v
    if v:
        if sm != null and not sm.dead:
            sm.die()
    else:
        on_weapon_changed()


## 输入：接管期间消费 开火/换弹/投掷；切枪与近战不在这里（见 try_switch / on_melee）。返回 true = 已消费
func handle_input(event: InputEvent) -> bool:
    if not is_managed():
        return false
    if event.is_action_pressed("fire"):
        _fire_latch = true
        return true
    if event.is_action_pressed("reload"):
        sm.request(&"reload")
        return true
    if event.is_action_pressed("throw_flash"):
        _request_throw("flash")
        return true
    if event.is_action_pressed("throw_frag"):
        _request_throw("frag")
        return true
    return false


## 切枪请求交给状态机（收枪 → swap → 拔枪）。接管期间总是消费。
func try_switch(index: int) -> bool:
    if not is_managed():
        return false
    if index < 0 or index >= wm.weapons.size() or index == wm.current_index:
        return true
    sm.request(&"switch", index)
    return true


func on_melee() -> bool:
    if not is_managed():
        return false
    sm.request(&"melee")
    return true


func _request_throw(kind: String) -> void:
    var left: int = int(wm.flash_count) if kind == "flash" else int(wm.frag_count)
    if left <= 0:
        return
    _throw_kind = kind
    sm.request(&"throw")


# ============================================================
#  接管 / 释放
# ============================================================

func _enter() -> void:
    _managed = true
    weapon.visible = false
    view.visible = true
    if float(view.rate) != 0.0 or bool(view.pending_begin):
        view.reset_demo()
    rig.vm_cam.fov = VIEW_FOV
    pipe.reset(true)
    _serial += 1
    _new_machine()
    sm.slot = slot
    sm.start_draw()
    view.transform = pipe.xf
    view.sample(0.0)


func _leave() -> void:
    if not _managed:
        return
    _managed = false
    if view != null:
        view.visible = false
    if rig != null and rig.vm_cam != null:
        rig.vm_cam.fov = LEGACY_FOV


func _new_machine() -> void:
    if sm != null and sm.event_emitted.is_connected(_on_event):
        sm.event_emitted.disconnect(_on_event)
    sm = Machine.new(_profile, SEED + _serial)
    sm.mag_query = func() -> int: return int(weapon.ammo_in_mag)
    sm.reserve_query = func() -> int: return int(weapon.reserve_rounds())
    sm.event_emitted.connect(_on_event)


# ============================================================
#  每帧
# ============================================================

func tick(delta: float) -> void:
    if not is_managed():
        return
    var vel: Vector3 = player.velocity
    var inp := {
        "on_floor": player.is_on_floor(),
        "speed": Vector2(vel.x, vel.z).length(),
        "vy": vel.y,
        "sprint": bool(player.get("_sprinting")),
        "crouch": player.is_crouched() if player.has_method("is_crouched") else false,
        "ads": _pressed("aim"),
        "fire": _pressed("fire") or _fire_latch,
    }
    _fire_latch = false
    var evs: Array = sm.step(delta, inp)
    if not _managed:
        return                       # 本帧状态机切枪生效，已释放
    var snap: Dictionary = sm.snapshot()
    _drive_hand_action(snap)
    view.transform = pipe.step(delta, snap, {"speed": float(inp["speed"])}, evs)
    var ads := float(sm.ads)
    if float(view.rate) != 0.0:
        view.advance(delta)
        if _view_end_pending:
            _view_end_pending = false
            if float(view.rate) != 0.0:
                _view_reload_stop()     # 兜底：状态机已收尾而视图没走完，别让它悬着
        if ads > 0.001:
            # 视图换弹时间轴内部按腰射摆姿态；状态机的 ADS 还没放完的那几帧在这里补回去，避免瞄具突然弹开
            view._pose(ads, float(view.reload_t) if float(view.rate) != 0.0 else 0.0)
    else:
        view.motion_clock = float(view.motion_clock) + delta
        view.sample(ads)
    wm.ads_amount = ads
    if wm.vm != null:
        wm.vm.ads_t = ads


## 手部动作叠加（P2.5 W4）：投掷/互动/检视时把动作与进度交给视图，由视图的 fps_hand_action.gd 改手的 IK 目标；
## 其它状态（含换弹）写空字典 = 不介入
func _drive_hand_action(snap: Dictionary) -> void:
    var a := int(snap.get("action", 0))
    if a == HandAction.A_THROW or a == HandAction.A_INTERACT or a == HandAction.A_INSPECT:
        view.hand_action = {"a": a, "p": float(snap.get("action_p", 0.0))}
        if a == HandAction.A_THROW:
            view.prop_kind = _throw_kind
    elif not view.hand_action.is_empty():
        view.hand_action = {}


func _pressed(action: String) -> bool:
    if input_source.is_valid():
        return bool(input_source.call(action))
    return Input.is_action_pressed(action)


## 准星红点：视图自带真实红点瞄具，HUD 那颗 2D 点在接管期间隐藏（临时手段，P6 重写 HUD 时换成正式接口）
func _process(delta: float) -> void:
    if not is_managed() or not is_inside_tree():
        return
    _hud_t -= delta
    if (_hud == null or not is_instance_valid(_hud)) and _hud_t <= 0.0:
        _hud_t = 1.0
        _hud = _find_hud()
    if _hud != null and is_instance_valid(_hud):
        for key in ["_ch_dot", "_ch_glow"]:
            var n = _hud.get(key)
            if n != null:
                n.visible = false


func _find_hud() -> Node:
    for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
        if "_ch_dot" in n:
            return n
    return null


# ============================================================
#  状态机事件 → 旧系统
# ============================================================

func _is_reload(a: int) -> bool:
    return a == Machine.Action.RELOAD_TAC or a == Machine.Action.RELOAD_EMPTY


func _on_event(event_name: StringName, data: Dictionary) -> void:
    match event_name:
        &"shot":
            weapon._fire_cd = 0.0
            wm._try_shoot()
        &"dry_fire":
            _sfx("dry_fire", -10.0, 1.0)
        &"action_started":
            var a := int(data.get("action", 0))
            if _is_reload(a):
                _begin_view_reload()
            elif a == Machine.Action.HOLSTER:
                _sfx("reload_click", -18.0, 1.0)
        &"reload_commit":
            weapon._finish_reload()
        &"action_cancelled":
            if _is_reload(int(data.get("action", 0))):
                _cancel_view_reload(bool(data.get("committed", false)))
        &"action_finished":
            if _is_reload(int(data.get("action", 0))):
                _end_view_reload()
        &"marker":
            _on_marker(int(data.get("action", 0)), String(data.get("marker", "")))
        &"swap":
            wm._commit_switch(int(data.get("slot", slot)))


func _on_marker(a: int, marker: String) -> void:
    if _is_reload(a):
        if marker == "mag_release":
            _sfx("reload_click", -14.0, 1.0)
        elif marker == "mag_seat":
            _sfx("reload_slide", -12.0, 1.0)
    elif a == Machine.Action.THROW and marker == "release":
        wm._throw(_throw_kind)


func _sfx(key: String, db: float, pitch: float) -> void:
    if sfx.is_valid():
        sfx.call(key, db, pitch)


# ---- 换弹：状态机管时间与结算，视图管手与弹匣 ----

func _begin_view_reload() -> void:
    # Weapon 的内置换弹计时器让位给状态机：保持“换弹中”状态，由 reload_commit 事件调 _finish_reload
    weapon.is_reloading = true
    weapon._reload_timer = 1.0e6
    weapon._slide_sound_done = true
    _view_reload_stop()
    var rules = view.rules
    rules.reset()                    # 视图的演示库存每次回到固定初始布局（弹匣外观一致），真实弹药只看 Weapon
    var b: Dictionary = rules.begin()
    if bool(b.get("ok", false)):
        view.attempt = b
        view.pending_begin = false
        view.reload_t = 0.0
        view.rate = _reload_speed
    else:
        push_warning("FpsDirector: 视图换弹未能开始：%s（弹药结算不受影响）" % str(b))


func _cancel_view_reload(committed: bool) -> void:
    if committed:
        _view_reload_stop()          # 已提交：弹匣已经换好，视图直接收尾
        return
    weapon.is_reloading = false      # 未提交：回到换弹前的状态，弹匣原样
    if float(view.rate) > 0.0:
        var r: Dictionary = view.cancel_reload()
        if bool(r.get("ok", false)):
            view.rate = -_reload_speed * RELOAD_REWIND
        else:
            _view_reload_stop()
    else:
        _view_reload_stop()


func _end_view_reload() -> void:
    # 状态机按 120Hz 量化，可能比视图早结束不到一帧：不当场掐断，让视图在本帧 advance 里走完 reload_end
    if float(view.rate) != 0.0:
        _view_end_pending = true


func _view_reload_stop() -> void:
    _view_end_pending = false
    view.rate = 0.0
    view.reload_t = 0.0
    view.pending_begin = false
    view.attempt = {}
    view.settle.clear()
    view.rules.reset()


# ---- 受击 ----

func _on_player_damaged(hp: float, from_pos: Vector3) -> void:
    var amount := maxf(_last_hp - hp, 5.0)
    _last_hp = hp
    if not is_managed():
        return
    var dir := Vector2.ZERO
    if from_pos != Vector3.ZERO and player != null and player is Node3D:
        var rel: Vector3 = (player as Node3D).global_transform.affine_inverse() * from_pos
        dir = Vector2(rel.x, -rel.z).normalized()
    sm.on_damaged(amount, dir)
