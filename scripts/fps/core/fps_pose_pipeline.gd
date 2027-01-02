class_name FpsPosePipeline
extends RefCounted
## 第一人称“枪身姿态”管线（纯逻辑，不依赖节点，可 headless 逐帧推演）。
##
## 输入：状态机快照 `snapshot()` + 运动量 + 本帧状态机事件；输出：一个视图空间的刚体偏移 `xf`，
## 由导演乘到 V4 视图节点上（枪与双臂一起动 —— 手臂是 IK 贴在枪上的，刚体偏移不会撕开手）。
##
## 层（从下到上叠加，没有任何一层直接改最终位置，所以不会“互相覆盖”）：
##   1. 冲刺姿态（压枪/斜枪）+ 冲刺步态        —— 权重来自状态机 sprint_w，被 ADS/动作姿态压低
##   2. 动作姿态：拔枪/收枪/近战/投掷/互动/检视 —— 关键帧是数据，进入/退出用“残差衰减”保证不跳变
##   3. 弹簧层：后坐、落地点头、起跳、空中、蹲、受击 —— 120Hz 固定步长欠阻尼弹簧
## 手感基调（COD）：前摇小、后摇短、回正快 —— 数值都集中在下面的常量里。
## 时间：内部固定 120Hz，step(dt) 只累加；帧率不同得到同一条曲线（逐帧采样点不同而已）。
## 随机：这里没有随机。后坐的左右/滚转抖动来自状态机 `shot` 事件里带的种子化 jitter。
## 换弹的手部动作不在这里 —— 它在视图的时间轴里（弹匣/手的接触关系只能在那里算）。

const TICK := 1.0 / 120.0
const MAX_CATCHUP := 0.25

## 与 FpsStateMachine.Action 同序（测试里逐项断言一致）
const A_NONE := 0
const A_DRAW := 1
const A_HOLSTER := 2
const A_FIRE := 3
const A_RELOAD_TAC := 4
const A_RELOAD_EMPTY := 5
const A_MELEE := 6
const A_THROW := 7
const A_INTERACT := 8
const A_INSPECT := 9

## 旋转枢轴（视图空间，≈握把附近）：绕相机原点转会把枪甩出半米，绕握把转才像“端着枪压低”
const PIVOT := Vector3(0.14, -0.28, -0.24)

## 姿态 = {pos: 米, rot: 度(俯仰 x / 偏航 y / 滚转 z；+x 枪口抬、+y 枪口向左)}
const SPRINT := {"pos": Vector3(0.090, -0.050, 0.050), "rot": Vector3(-12.0, 34.0, 8.0)}  # 枪口明显偏左(COD式低持)，枪身仍在视野内
const LOW := {"pos": Vector3(0.030, -0.190, 0.040), "rot": Vector3(-30.0, 6.0, 12.0)}
const MELEE_WIND := {"pos": Vector3(0.035, 0.012, 0.045), "rot": Vector3(-4.0, -7.0, 6.0)}
const MELEE_STRIKE := {"pos": Vector3(-0.050, 0.025, -0.170), "rot": Vector3(6.0, 14.0, -8.0)}
const THROW_DIP := {"pos": Vector3(0.060, -0.120, 0.060), "rot": Vector3(-18.0, 10.0, 18.0)}
const INTERACT_REACH := {"pos": Vector3(0.020, -0.030, 0.020), "rot": Vector3(-3.0, 4.0, 3.0)}
const INSPECT_TURN := {"pos": Vector3(-0.040, 0.020, 0.020), "rot": Vector3(-8.0, 35.0, -15.0)}

## 弹簧：ω 越大回得越快；ζ<1 留一点点回弹，≥0.7 基本不拖尾
const RECOIL_OMEGA := 36.0
const RECOIL_ZETA := 0.70
const RECOIL_PITCH_V := 70.0        # 度/秒 的速度冲量 → 单发峰值约 1°
const RECOIL_BACK_V := 0.55         # 米/秒 → 单发峰值约 7mm
const RECOIL_YAW_V := 14.0
const RECOIL_ROLL_V := 10.0
const RECOIL_ADS_SCALE := 0.6       # 机瞄时后坐小一点，瞄具别晃出视野
const RECOIL_MAX_BACK := 0.040
const RECOIL_MAX_PITCH := 5.0
const LAND_OMEGA := 24.0
const LAND_ZETA := 0.50
const LAND_DIP_V := 0.5             # 米/秒（强度 0 ~ 1 → ×1.0 ~ ×2.0）
const LAND_PITCH_V := 35.0
const JUMP_LIFT_V := 0.25
const JUMP_PITCH_V := 20.0
const HIT_KICK_POS := Vector3(0.018, 0.020, 0.030)   # 受击：横向(随来袭方向) / 下沉 / 后撤（米，hit=1）
const HIT_KICK_ROT := Vector3(4.5, 0.0, 4.5)          # 受击：枪口下点 / 滚转（度，hit=1）
const AIR := {"pos": Vector3(0.0, 0.010, 0.015), "rot": Vector3(2.0, 0.0, -1.5)}
const CROUCH := {"pos": Vector3(0.0, 0.006, 0.012), "rot": Vector3(1.0, 0.0, 0.0)}
const STEP_PHASE_PER_M := 1.9       # 与 ViewModelRig 同口径：每米走多少弧度
const SPRINT_BOB_POS := Vector2(0.010, 0.007)
const SPRINT_BOB_ROLL := 1.8
const SPRINT_BOB_YAW := 1.2
const RESIDUAL_TAU := 0.06          # 动作切换时的残差衰减时间常数
const ENV_RATE := 1.0 / 0.08

## Optional weapon presentation data. Empty preserves the trusted rifle output.
## This pipeline remains the sole outer rigid-transform writer.
var presentation_poses: Dictionary = {}
var xf := Transform3D.IDENTITY
## 【实验】GDQuest 参照层（scripts/fps/exp/fps_gdq_layers.gd）；null = 关闭，输出与原来逐位一致
var gdq = null
var gdq_gain := 1.0          # 手感增强层强度 0..1（设置项“减弱”= 0.5）：位移线性缩放、旋转对单位四元数插值
## 调试/测试用：各层最后一次的贡献
var parts := {}

# Only the viewmodel is affected. Barricade clearance never moves the camera or ray origin.
# x = push, y = climb, z = return frequency. Unlisted slots keep the original spring.
const HANDLING := {
    "ak":Vector3(1.15,1.22,33.0),
    "ar15":Vector3(.94,.94,39.0),
    "mp5":Vector3(.67,.71,47.0),
    "m4a1":Vector3(.86,.91,42.0),
    "ar_longrail":Vector3(.94,.94,39.0),
    "m870":Vector3(1.58,1.48,29.0),
    "m870_realism":Vector3(1.58,1.48,29.0),
}
var handling := Vector3.ZERO
var feel := 0.0
var _near := 0.0
var _near_target := 0.0
var _acc := 0.0
var _phase := 0.0
var _kp := Vector3.ZERO     # 弹簧层位置 / 速度
var _kpv := Vector3.ZERO
var _kr := Vector3.ZERO     # 弹簧层旋转(度) / 速度
var _krv := Vector3.ZERO
var _lp := Vector3.ZERO     # 落地/起跳弹簧
var _lpv := Vector3.ZERO
var _lr := Vector3.ZERO
var _lrv := Vector3.ZERO
var _res_pos := Vector3.ZERO
var _res_rot := Vector3.ZERO
var _prev_action := 0
var _prev_t := 0.0
var _last_pos := Vector3.ZERO
var _last_rot := Vector3.ZERO
var _low_w := 1.0
var _low_start := 1.0
var _env := 0.0
var _env_t := 0.0
var _tgt := {}


## 回到“枪在下方、马上要抬起”的初始状态（首次拔枪/切回这把枪时用）。
func reset(low: bool = true) -> void:
    _near = 0.0
    _near_target = 0.0
    _kp = Vector3.ZERO
    _kpv = Vector3.ZERO
    _kr = Vector3.ZERO
    _krv = Vector3.ZERO
    _lp = Vector3.ZERO
    _lpv = Vector3.ZERO
    _lr = Vector3.ZERO
    _lrv = Vector3.ZERO
    _res_pos = Vector3.ZERO
    _res_rot = Vector3.ZERO
    _prev_action = 0
    _prev_t = 0.0
    _low_w = 1.0 if low else 0.0
    _low_start = _low_w
    _env = _low_w
    _last_pos = LOW["pos"] * _low_w
    _last_rot = LOW["rot"] * _low_w
    _acc = 0.0
    xf = _pose_xf(_last_pos, _last_rot)


## 开火冲量。jitter 来自状态机（种子化）。
func on_shot(jitter: Vector2, ads: float) -> void:
    var s := lerpf(1.0, RECOIL_ADS_SCALE, clampf(ads, 0.0, 1.0))
    var gain := feel if handling.z>0.0 else 0.0
    _kpv.z += RECOIL_BACK_V * s * lerpf(1.0,handling.x,gain)
    _krv.x += RECOIL_PITCH_V * s * lerpf(1.0,handling.y,gain)
    _krv.y += jitter.x * RECOIL_YAW_V * s
    _krv.z += jitter.y * RECOIL_ROLL_V * s


func on_land(strength: float) -> void:
    var s := clampf(strength, 0.0, 1.0)
    _lpv.y -= LAND_DIP_V * (1.0 + s)
    _lrv.x -= LAND_PITCH_V * (0.4 + 0.6 * s)


func on_jump() -> void:
    _lpv.y += JUMP_LIFT_V
    _lrv.x += JUMP_PITCH_V


## 主入口：snap 来自 FpsStateMachine.snapshot()；motion = {speed}；events = 本帧 sm.events
func step(dt: float, snap: Dictionary, motion: Dictionary, events: Array = []) -> Transform3D:
    for e in events:
        match e["name"]:
            &"shot":
                if not e["data"].get("rejected", false):
                    on_shot(e["data"].get("jitter", Vector2.ZERO), float(snap.get("ads", 0.0)))
            &"land":
                on_land(float(e["data"].get("strength", 0.5)))
            &"jump":
                on_jump()
    _acc = minf(_acc + maxf(dt, 0.0), MAX_CATCHUP)
    var a := int(snap.get("action", 0))
    _near_target = 0.0
    if handling.z>0.0 and a in [A_NONE,A_FIRE]:
        _near_target = clampf(float(snap.get("clearance",0.0)),0.0,1.0)
        if presentation_poses.has("near_start"):
            _near_target = smoothstep(presentation_poses.near_start, 1.0, _near_target)
    if _detect_change(snap):
        _low_start = _low_w
        var first := _action_target(a, float(snap.get("action_p", 0.0)))
        # 残差：把“上一帧实际输出”与“新目标在当前时刻的值”之间的差挂起来，指数衰减掉 —— 切换永远不跳
        _res_pos = _last_pos - (first["pos"] as Vector3)
        _res_rot = _last_rot - (first["rot"] as Vector3)
    _tgt = _action_target(a, float(snap.get("action_p", 0.0)))
    _env_t = float(_tgt["env"])
    if a == A_DRAW or a == A_HOLSTER:
        _low_w = float(_tgt["env"])
    var speed := float(motion.get("speed", 0.0))
    while _acc >= TICK - 1e-7:
        _acc -= TICK
        _tick(a, speed)
    _compose(snap)
    if gdq != null:
        var g := gdq.step(dt, snap, motion, events) as Transform3D
        if gdq_gain < 0.999:
            var k := clampf(gdq_gain, 0.0, 1.0)
            g = Transform3D(Basis(Quaternion.IDENTITY.slerp(g.basis.get_rotation_quaternion(), k)), g.origin * k)
        xf = xf * g
    return xf


func _detect_change(snap: Dictionary) -> bool:
    var a := int(snap.get("action", 0))
    var t := float(snap.get("action_t", 0.0))
    var changed := a != _prev_action or (a != 0 and t < _prev_t - 1e-6)
    _prev_action = a
    _prev_t = t
    return changed


func _tick(action: int, speed: float) -> void:
    # 后坐弹簧
    _near = move_toward(_near,_near_target,TICK*8.0)
    var omega := lerpf(RECOIL_OMEGA,handling.z,feel) if handling.z>0.0 else RECOIL_OMEGA
    var kk := omega * omega
    var kc := 2.0 * RECOIL_ZETA * omega
    _kpv += (-_kp * kk - _kpv * kc) * TICK
    _kp += _kpv * TICK
    _krv += (-_kr * kk - _krv * kc) * TICK
    _kr += _krv * TICK
    _kp.z = clampf(_kp.z, -RECOIL_MAX_BACK, RECOIL_MAX_BACK)
    _kr.x = clampf(_kr.x, -RECOIL_MAX_PITCH, RECOIL_MAX_PITCH)
    # 落地/起跳弹簧
    var lk := LAND_OMEGA * LAND_OMEGA
    var lc := 2.0 * LAND_ZETA * LAND_OMEGA
    _lpv += (-_lp * lk - _lpv * lc) * TICK
    _lp += _lpv * TICK
    _lrv += (-_lr * lk - _lrv * lc) * TICK
    _lr += _lrv * TICK
    # 步态相位按走过的距离推进
    _phase += speed * TICK * STEP_PHASE_PER_M
    # 残差衰减、冲刺压低权重限速（避免动作姿态进出时冲刺层跳变）
    var k := exp(-TICK / RESIDUAL_TAU)
    _res_pos *= k
    _res_rot *= k
    _env = move_toward(_env, _env_t, ENV_RATE * TICK)
    if action != A_DRAW and action != A_HOLSTER:
        _low_w = move_toward(_low_w, 0.0, 6.0 * TICK)


func _compose(snap: Dictionary) -> void:
    var ads := clampf(float(snap.get("ads", 0.0)), 0.0, 1.0)
    var apos: Vector3 = (_tgt["pos"] as Vector3) + _res_pos
    var arot: Vector3 = (_tgt["rot"] as Vector3) + _res_rot
    _last_pos = apos
    _last_rot = arot
    # 冲刺层：被机瞄和动作姿态压低
    var sw := smoothstep(0.0, 1.0, clampf(float(snap.get("sprint", 0.0)), 0.0, 1.0))
    var sk := sw * (1.0 - ads) * (1.0 - clampf(_env, 0.0, 1.0))
    var spos: Vector3 = (SPRINT["pos"] as Vector3) * sk
    var srot: Vector3 = (SPRINT["rot"] as Vector3) * sk
    spos += Vector3(sin(_phase) * SPRINT_BOB_POS.x, absf(sin(_phase)) * SPRINT_BOB_POS.y, 0.0) * sk
    srot += Vector3(0.0, sin(_phase) * SPRINT_BOB_YAW, sin(_phase) * SPRINT_BOB_ROLL) * sk
    # 弹簧层 + 空中/蹲/受击
    var air := smoothstep(0.0, 1.0, clampf(float(snap.get("air", 0.0)), 0.0, 1.0))
    var crouch := smoothstep(0.0, 1.0, clampf(float(snap.get("crouch", 0.0)), 0.0, 1.0))
    var hit := clampf(float(snap.get("hit", 0.0)), 0.0, 1.0)
    var hd: Vector2 = snap.get("hit_dir", Vector2.ZERO)
    var calm := 1.0 - ads * 0.5
    var kpos: Vector3 = _kp + _lp * calm + (AIR["pos"] as Vector3) * air * calm + (CROUCH["pos"] as Vector3) * crouch
    # 受击后仰（W5）：用 √hit 让小伤害也看得出（10 点 ≈ 0.45 档），封顶仍是 3cm / 4.5°，不抢 P6 红血丝的戏
    var hf := sqrt(hit)
    kpos += Vector3(-hd.x * HIT_KICK_POS.x, -HIT_KICK_POS.y, HIT_KICK_POS.z) * hf * calm
    var krot: Vector3 = _kr + _lr * calm + (AIR["rot"] as Vector3) * air * calm + (CROUCH["rot"] as Vector3) * crouch
    krot += Vector3(-HIT_KICK_ROT.x, 0.0, -hd.x * HIT_KICK_ROT.z) * hf * calm
    var tuck := smoothstep(0.0,1.0,_near)*feel*(1.0-ads)*(1.0-sw)
    if tuck>0.0:
        tuck *= float(presentation_poses.get("tuck_scale", 1.0))
        kpos += Vector3(.018,-.022,.055)*tuck
        krot += Vector3(-11.0,9.0,5.0)*tuck
    parts = {"sprint_pos": spos, "action_pos": apos, "spring_pos": kpos, "env": _env, "low": _low_w}
    xf = _pose_xf(spos, srot) * _pose_xf(apos, arot) * _pose_xf(kpos, krot)


## 绕枢轴的刚体姿态
static func pose_xf(pos: Vector3, rot_deg: Vector3) -> Transform3D:
    return _pose_xf(pos, rot_deg)


static func _pose_xf(pos: Vector3, rot_deg: Vector3) -> Transform3D:
    var b := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
    return Transform3D(b, PIVOT - b * PIVOT + pos)


static func _lerp_pose(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
    return {"pos": (a["pos"] as Vector3).lerp(b["pos"], k), "rot": (a["rot"] as Vector3).lerp(b["rot"], k)}


## 当前动作在进度 p 处的目标姿态 {pos, rot, env}（纯函数；env：压低冲刺层的权重，0..1）
func _action_target(a: int, p: float) -> Dictionary:
    p = clampf(p, 0.0, 1.0)
    var zero := {"pos": Vector3.ZERO, "rot": Vector3.ZERO}
    var r: Dictionary
    var env := 0.0
    if presentation_poses.get("internal_draw_inspect",false) and a in [A_DRAW,A_INSPECT]:
        return {"pos":Vector3.ZERO,"rot":Vector3.ZERO,"env":1.0-smoothstep(.8,1.0,p)}
    match a:
        A_DRAW:
            env = _low_start * (1.0 - _ease_out_cubic(p))
            r = _lerp_pose(zero, LOW, env)
        A_HOLSTER:
            env = lerpf(_low_start, 1.0, _ease_in_quad(p))
            r = _lerp_pose(zero, LOW, env)
        A_MELEE:
            if presentation_poses.get("melee_internal", false):
                return {"pos":Vector3.ZERO,"rot":Vector3.ZERO,"env":1.0}
            # 0..0.18 小幅前摇；0.18..0.34 出击（0.333 = 状态机 hit 标记）；之后快速收回
            if p < 0.18:
                r = _lerp_pose(zero, MELEE_WIND, smoothstep(0.0, 0.18, p))
            elif p < 0.34:
                r = _lerp_pose(MELEE_WIND, MELEE_STRIKE, smoothstep(0.18, 0.34, p))
            else:
                r = _lerp_pose(MELEE_STRIKE, zero, smoothstep(0.34, 1.0, p))
            env = _bell(p, 0.08, 0.30)
        A_THROW:
            env = smoothstep(0.0, 0.25, p) * (1.0 - smoothstep(0.70, 1.0, p))
            r = _lerp_pose(zero, presentation_poses.get("throw", THROW_DIP), env)
        A_INTERACT:
            env = _bell(p, 0.25, 0.25)
            r = _lerp_pose(zero, INTERACT_REACH, env)
        A_INSPECT:
            env = smoothstep(0.0, 0.18, p) * (1.0 - smoothstep(0.82, 1.0, p))
            r = _lerp_pose(zero, INSPECT_TURN, env)
        _:
            r = zero
    # Keep the movement envelope but avoid rotating authored poses twice.
    var authored: bool = presentation_poses.get("baked_pistol", false) or presentation_poses.get("authored_actions", false)
    if authored and a in [A_DRAW, A_HOLSTER, A_INSPECT]:
        r = zero
    r["env"] = env
    return r


static func _bell(p: float, rise: float, fall: float) -> float:
    return smoothstep(0.0, rise, p) * (1.0 - smoothstep(1.0 - fall, 1.0, p))


static func _ease_out_cubic(p: float) -> float:
    return 1.0 - pow(1.0 - p, 3.0)


static func _ease_in_quad(p: float) -> float:
    return p * p
