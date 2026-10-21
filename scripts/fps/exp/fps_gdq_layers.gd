class_name FpsGdqLayers
extends RefCounted
## 【实验】GDQuest「Godot 4 FPS Arms」参照层（只借手感结构与量级，不拷贝任何美术/动画资源）。
##
## 参照来源：https://github.com/gdquest-demos/godot-4-FPS-arms （代码 MIT；模型/贴图 CC-BY-NC-SA，所以只当参照）。
## 我们从它的 fps_arms.glb 逐帧采样出的量（手枪，夸张街机风格），以及 arms_view.gd 的结构，提炼出这几条：
##   1. 视角转动惯性：角速度 → 一阶滞后（衰减 10/s ≈ τ0.1s），稳态增益≈0.033°/(°/s)，夹 ±15°(偏航) / ±8°(俯仰)。
##      它的积分写成“每帧增量 × 20 × dt”，所以帧率不同稳态不同；这里改成按速率积分，帧率无关。
##   2. 垂直速度惯性：落地/起跳时手臂被速度“拉”一下（同样一阶滞后）。
##   3. 走路是叠加层（AddSteps），按“是否在走”淡入，枪动作播放时不被它打断。
##   4. 开火：起手约 0.04s，峰值约 0.07s，0.20s 内完全回正（回正快）。
##   5. 空枪/被拒绝（Shake）：0.53s 的阻尼扭腕，约 3Hz，约 1.5 个来回。
##   6. 落地冲击（GroundImpact）：0.14s 内快速下沉再回弹。
## 这些都是“叠加在 FpsPosePipeline 之上的刚体偏移”（pos 米 / rot 度，绕同一枢轴）。关掉（pipe.exp = null）就是原来的手感。
## 数值已按“步枪 + COD 基调”缩小，来源数值与缩放系数写在每个常量后面，方便你实机调。

const TICK := 1.0 / 120.0
const MAX_CATCHUP := 0.25

## ---- 1 视角惯性 ----
const SWAY_GAIN_YAW := 0.030          # °/(°/s)；GDQuest 60fps 下≈0.033
const SWAY_GAIN_PITCH := 0.022        # 俯仰小一点（它同样夹得更紧：8° vs 15°）
const SWAY_TAU := 0.085               # s（GDQuest 衰减 10/s → 0.1s；稍快一点保持“连贯”）
const SWAY_MAX_YAW := 7.0             # ° GDQuest 15°，缩到 ≈1/2，枪不会甩出视野
const SWAY_MAX_PITCH := 4.5           # ° GDQuest 8°
const SWAY_POS_X := 0.0012            # 米/°：转头时枪身跟着横向滞后一点点（7° ≈ 8mm）
const SWAY_ROLL := 0.35               # 偏航滞后量 → 滚转（转弯压枪的感觉）
const SWAY_ADS := 0.25                # 机瞄时惯性只留 25%，瞄具别晃出视野

## ---- 2 垂直速度惯性 ----
const VSWAY_POS := 0.0045             # 米/(m/s)
const VSWAY_PITCH := 0.45             # °/(m/s)
const VSWAY_MAX_POS := 0.020
const VSWAY_MAX_PITCH := 3.0

## ---- 3 走路叠加（GDQuest Walk：1s 周期，左右 3.7cm / 上下 1.1cm 的幅度，缩到约 1/4 ~ 1/3）----
const WALK_POS := Vector2(0.0085, 0.0040)   # 横向 / 竖向 米
const WALK_ROLL := 0.9                # °
const WALK_YAW := 0.7                 # °
const WALK_PHASE_PER_M := 1.9         # 与 FpsPosePipeline.STEP_PHASE_PER_M 同口径
const WALK_ON_SPEED := 0.6            # m/s 以上才开始淡入
const WALK_FULL_SPEED := 3.5          # m/s 淡入到满
const WALK_ADS := 0.18                # 机瞄走路只留一点点
const WALK_FADE_TAU := 0.10           # GDQuest 状态切换 xfade 0.1s

## ---- 4 开火追加（在原后坐弹簧之外再叠一份同形状的冲量；GDQuest 手枪 ≈5cm/15° 是夸张值，这里 ×1.9 总量）----
const KICK_EXTRA_BACK_V := 0.85       # 米/s（原 0.55）→ 120Hz 离散后单发峰值 原≈4.4mm，追加≈5.4mm，合计≈10mm（×2.2）
const KICK_EXTRA_PITCH_V := 100.0     # 度/s（原 70）→ 合计俯仰峰值约 ×2.4
const KICK_EXTRA_ROLL_V := 6.0
const KICK_OMEGA := 40.0              # 略快：峰值 ≈0.03s，0.17s 内回正（GDQuest 0.07s 峰值 / 0.20s 回正）
const KICK_ZETA := 0.72
const KICK_ADS := 0.55

## ---- 5 空枪拒绝抖动（GDQuest Shake：0.53s，≈3Hz，扭腕 ±25°；步枪只做枪身滚转 + 一点下沉）----
const SHAKE_DUR := 0.50
const SHAKE_HZ := 3.0
const SHAKE_ROLL := 3.2               # °
const SHAKE_YAW := 1.2                # °
const SHAKE_DIP := 0.004              # 米

## ---- 6 落地冲击追加（GDQuest GroundImpact：下沉 10cm 再 0.14s 回弹；这里把原落地弹簧的冲量再加 ×1.0）----
const LAND_EXTRA_DIP_V := 0.55        # 米/s（原 0.5~1.0）
const LAND_EXTRA_PITCH_V := 30.0
const LAND_OMEGA := 26.0
const LAND_ZETA := 0.45

## ---- 扳机手指：开火时食指扣一下（0..1，给视图的 trigger_pull）----
const TRIGGER_HOLD := 0.075           # s：扣下后保持多久再松（全自动时下一发会续上）
const TRIGGER_RISE := 0.025           # s
const TRIGGER_FALL := 0.060           # s

var enabled := true
var xf := Transform3D.IDENTITY
var trigger := 0.0                    # 给视图
## 调试/测试：各层最后一次的贡献
var parts := {}

var _acc := 0.0
# 惯性（一阶滞后）
var _sway_yaw := 0.0
var _sway_pitch := 0.0
var _vs := 0.0                         # 垂直速度滞后量（m/s 的低通）
# 走路
var _phase := 0.0
var _walk_w := 0.0
# 开火弹簧
var _kp := Vector3.ZERO
var _kpv := Vector3.ZERO
var _kr := Vector3.ZERO
var _krv := Vector3.ZERO
# 落地弹簧
var _lp := Vector3.ZERO
var _lpv := Vector3.ZERO
var _lr := Vector3.ZERO
var _lrv := Vector3.ZERO
# 抖动
var _shake_t := 1.0e9
var _trig_hold := 0.0
# 最近一次输入
var _yaw_rate := 0.0
var _pitch_rate := 0.0
var _vy := 0.0
var _speed := 0.0
var _ads := 0.0
var _sprint := 0.0
var _action := 0
var _pivot := Vector3(0.14, -0.28, -0.24)


func reset() -> void:
    _acc = 0.0
    _sway_yaw = 0.0
    _sway_pitch = 0.0
    _vs = 0.0
    _phase = 0.0
    _walk_w = 0.0
    _kp = Vector3.ZERO
    _kpv = Vector3.ZERO
    _kr = Vector3.ZERO
    _krv = Vector3.ZERO
    _lp = Vector3.ZERO
    _lpv = Vector3.ZERO
    _lr = Vector3.ZERO
    _lrv = Vector3.ZERO
    _shake_t = 1.0e9
    _trig_hold = 0.0
    trigger = 0.0
    xf = Transform3D.IDENTITY


func set_pivot(p: Vector3) -> void:
    _pivot = p


## 事件冲量（与 FpsPosePipeline.on_shot/on_land 同口径）
func on_shot(jitter: Vector2, ads: float) -> void:
    var s := lerpf(1.0, KICK_ADS, clampf(ads, 0.0, 1.0))
    _kpv.z += KICK_EXTRA_BACK_V * s
    _krv.x += KICK_EXTRA_PITCH_V * s
    _krv.y += jitter.x * 6.0 * s
    _krv.z += jitter.y * KICK_EXTRA_ROLL_V * s
    _trig_hold = TRIGGER_HOLD


func on_land(strength: float) -> void:
    var s := clampf(strength, 0.0, 1.0)
    _lpv.y -= LAND_EXTRA_DIP_V * (1.0 + s)
    _lrv.x -= LAND_EXTRA_PITCH_V * (0.4 + 0.6 * s)


func on_dry_fire() -> void:
    _shake_t = 0.0


## motion = {speed, vy, yaw_rate(°/s), pitch_rate(°/s)}；events = 本帧状态机事件
func step(dt: float, snap: Dictionary, motion: Dictionary, events: Array = []) -> Transform3D:
    if not enabled:
        xf = Transform3D.IDENTITY
        trigger = 0.0
        return xf
    for e in events:
        match e["name"]:
            &"shot":
                on_shot(e["data"].get("jitter", Vector2.ZERO), float(snap.get("ads", 0.0)))
            &"land":
                on_land(float(e["data"].get("strength", 0.5)))
            &"dry_fire":
                on_dry_fire()
    _yaw_rate = float(motion.get("yaw_rate", 0.0))
    _pitch_rate = float(motion.get("pitch_rate", 0.0))
    _vy = float(motion.get("vy", 0.0))
    _speed = float(motion.get("speed", 0.0))
    _ads = clampf(float(snap.get("ads", 0.0)), 0.0, 1.0)
    _sprint = clampf(float(snap.get("sprint", 0.0)), 0.0, 1.0)
    _action = int(snap.get("action", 0))
    _acc = minf(_acc + maxf(dt, 0.0), MAX_CATCHUP)
    while _acc >= TICK - 1e-7:
        _acc -= TICK
        _tick()
    _compose()
    return xf


func _tick() -> void:
    # 1/2 一阶滞后：x' = (target - x)/τ。target 由“速度 × 增益”给出，夹在上限内
    var a := TICK / SWAY_TAU
    var ty := clampf(-_yaw_rate * SWAY_GAIN_YAW, -SWAY_MAX_YAW, SWAY_MAX_YAW)
    var tp := clampf(-_pitch_rate * SWAY_GAIN_PITCH, -SWAY_MAX_PITCH, SWAY_MAX_PITCH)
    _sway_yaw += (ty - _sway_yaw) * minf(a, 1.0)
    _sway_pitch += (tp - _sway_pitch) * minf(a, 1.0)
    _vs += (_vy - _vs) * minf(TICK / SWAY_TAU, 1.0)
    # 走路淡入：在走、没冲刺、没有大动作时才满；换弹/投掷等动作期间让位（GDQuest：动作 OneShot 盖在走路之上）
    var want := smoothstep(WALK_ON_SPEED, WALK_FULL_SPEED, _speed) * (1.0 - _sprint)
    if _action != 0:
        want *= 0.35
    _walk_w = move_toward(_walk_w, want, TICK / WALK_FADE_TAU)
    _phase += _speed * TICK * WALK_PHASE_PER_M
    # 开火追加弹簧
    var kk := KICK_OMEGA * KICK_OMEGA
    var kc := 2.0 * KICK_ZETA * KICK_OMEGA
    _kpv += (-_kp * kk - _kpv * kc) * TICK
    _kp += _kpv * TICK
    _krv += (-_kr * kk - _krv * kc) * TICK
    _kr += _krv * TICK
    # 落地追加弹簧
    var lk := LAND_OMEGA * LAND_OMEGA
    var lc := 2.0 * LAND_ZETA * LAND_OMEGA
    _lpv += (-_lp * lk - _lpv * lc) * TICK
    _lp += _lpv * TICK
    _lrv += (-_lr * lk - _lrv * lc) * TICK
    _lr += _lrv * TICK
    if _shake_t < SHAKE_DUR + 1.0:
        _shake_t += TICK
    # 扳机：按住 → 快速扣下；超过保持时间 → 松开
    if _trig_hold > 0.0:
        _trig_hold -= TICK
        trigger = move_toward(trigger, 1.0, TICK / TRIGGER_RISE)
    else:
        trigger = move_toward(trigger, 0.0, TICK / TRIGGER_FALL)


func _compose() -> void:
    var calm := lerpf(1.0, SWAY_ADS, _ads)
    var pos := Vector3.ZERO
    var rot := Vector3.ZERO
    # 视角惯性
    rot.y += _sway_yaw * calm
    rot.x += _sway_pitch * calm
    rot.z += -_sway_yaw * SWAY_ROLL * calm
    pos.x += -_sway_yaw * SWAY_POS_X * calm
    # 垂直速度惯性：下落时枪相对视角上浮，起跳时下沉
    pos.y += clampf(-_vs * VSWAY_POS, -VSWAY_MAX_POS, VSWAY_MAX_POS) * calm
    rot.x += clampf(-_vs * VSWAY_PITCH, -VSWAY_MAX_PITCH, VSWAY_MAX_PITCH) * calm
    # 走路
    var wk := _walk_w * lerpf(1.0, WALK_ADS, _ads)
    pos.x += sin(_phase) * WALK_POS.x * wk
    pos.y += -absf(sin(_phase)) * WALK_POS.y * wk
    rot.z += sin(_phase) * WALK_ROLL * wk
    rot.y += sin(_phase) * WALK_YAW * wk
    # 开火 / 落地追加
    pos += _kp + _lp * lerpf(1.0, 0.5, _ads)
    rot += _kr + _lr * lerpf(1.0, 0.5, _ads)
    # 空枪抖动
    if _shake_t < SHAKE_DUR:
        var p := _shake_t / SHAKE_DUR
        var env := exp(-4.2 * p) * smoothstep(0.0, 0.06, p)
        var w := sin(TAU * SHAKE_HZ * _shake_t)
        rot.z += w * SHAKE_ROLL * env
        rot.y += cos(TAU * SHAKE_HZ * _shake_t) * SHAKE_YAW * env * 0.6
        pos.y += -absf(w) * SHAKE_DIP * env
    parts = {"pos": pos, "rot": rot, "walk_w": _walk_w, "sway_yaw": _sway_yaw, "sway_pitch": _sway_pitch, "trigger": trigger}
    xf = _pose_xf(pos, rot)


func _pose_xf(pos: Vector3, rot_deg: Vector3) -> Transform3D:
    var b := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
    return Transform3D(b, _pivot - b * _pivot + pos)
