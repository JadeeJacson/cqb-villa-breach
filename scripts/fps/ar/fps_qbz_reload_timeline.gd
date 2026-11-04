extends RefCounted
## QBZ 专属换弹时间轴：纯数据 + 纯函数，永不碰库存/弹药。
## 结构与 ar15 样板（fps_ar15_reload_timeline.gd）逐段同构，语义时刻仍归
## ArProfile 的 markers 所有（状态机按它们结算弹药），本文件只在锚点之间排
## 演出关键帧。逐枪差异只在常量，且因牛犊式布局必须单独配：
## 弹匣在握把后方（其 interface.json：落座点 (0,-0.035,0.014)、弹匣井枢轴
## WPN_Magwell (0,-0.034,0.008)），呈现以更大滚转把后置弹匣井亮出来、偏航
## 收小（井口本就贴近身体中线）；拔出按其 display_pull (0,-1,0)×0.26——
## 注意该行程终点 (0,-0.295,0.014) 与其 WPN_MagazineOut 锚 (0,-0.3,0.008)
## 差约 8mm：display_pull 是模型定义的拔出路径、锚点是标称位，以路径为准。
## 时间一律是状态机动作秒（与视图 t = action_p * dur 同钟，已含 reload_time 缩放）。
## 坐标口径：弹匣路径在武器空间（WPN_Body 系，与 interface.json 锚点同系）；
## 携带段在视图空间（腰带点），由视图把两端全局变换交给弧线求值。
const Motion = preload("res://scripts/fps/motion/fps_action_motion.gd")

# ---- 演出分段（相对语义锚点的偏移/时长，秒） ----
const PULL_DUR := 0.30        # mag_release 后弹匣直拉到位的时长
const INSERT_DUR := 0.26      # mag_seat 前插入行程的时长
const SETTLE_DUR := 0.16      # 落座后过冲回稳的时长
const RETURN_DELAY := 0.06    # 落座后支撑手开始离匣的延迟
const RETURN_DUR := 0.36      # 支撑手离匣回到护木的时长
const CHARGE_RISE_A := 0.10   # 空仓：落座后手开始移向拉机柄的延迟
const CHARGE_RISE_B := 0.34   # 空仓：手到达拉机柄的时刻（相对落座）
const STROKE_BACK := 0.16     # 空仓：拉机柄在 charge_handle 标记前开始后拉的时长
const STROKE_DWELL := 0.04    # 后拉到位停顿（s）：锁到位再松手，重量感来源
const STROKE_RETURN := 0.24   # 空仓：标记后枪机复进的时长（qbz 缩放后 charge 距动作尾仅 0.31s，DWELL+RETURN 须收进尾窗保证结束归零）
# 机械行程（m，2026-11-04 包二标定）：QBZ-95 短行程活塞+旋转枪机、牛犊
# 布局，枪机行程按公开口径长于弹长许多（同类牛犊 AUG 约 102mm 量级），
# 取 HANDLE 108mm 为类别推算（非原厂数据）；提把内拉柄随枪机全程，枪机
# 本体行程短于机框。此前视图硬编码 45/35mm 与机构量级不符。
const HANDLE_TRAVEL := 0.108
const BOLT_TRAVEL := 0.078
# ---- 枪身呈现（绕弹匣井枢轴倾斜亮井；牛犊式井在握把后，滚转加大亮井） ----
const WELL_PIVOT := Vector3(0, -0.034, 0.008)   # = qbz interface.json WPN_Magwell
const PRESENT_ROLL := 0.52
const PRESENT_YAW := 0.18
const PRESENT_PITCH := -0.02
const PRESENT_LIFT := Vector3(-0.04, 0.02, -0.03)
const ARMS_SHIFT := Vector3(-0.03, 0.0, -0.07)  # 呈现时肩组位移（与存量 tuck 同量级）
# ---- 弹匣路径（武器空间） ----
const PULL := Vector3(0, -1, 0)      # qbz interface.json display_pull_vector（直拉式）
const PULL_DIST := 0.26              # qbz interface.json display_pull_distance
const PULL_DRIVE := 1.5              # 先滞后蓄力再加速拔出（Motion.progress 的 drive）
const INSERT_DRIVE := 1.7            # 末段加速落座
const OVERSHOOT_M := 0.007           # 落座过冲（沿 -PULL，即向上顶过 7mm 再回稳）
# ---- 携带段（视图空间） ----
const BELT := Vector3(-0.17, -0.31, 0.03)      # 腰带/弹匣包点（视图空间）
const CARRY_DIP := 0.055                       # 弧线下沉量，避免手持匣走直线
const CARRY_EULER := Vector3(-0.30, 0.10, 0.45)  # 携带中弹匣在视图空间的握持朝向
# ---- 手指层（相对语义锚点，秒；通道 0..1，与 sample_reload 同钟） ----
# 结构与 ar15 样板同构（见 fps_ar15_reload_timeline.gd 的口径注释）；逐枪
# 差异：qbz 拉柄在提把下、手指自上钩柄，钩柄幅度收至 0.9。
const F_OPEN_LEAD := 0.10     # mag_release 前左手开始松开的提前量
const F_OPEN_PEAK := 0.38     # 拔匣前张开峰值（open_hand 向 rest 的混合比）
const F_SEAT_OPEN := 0.45     # 落座瞬间松开峰值
const F_TRIG_IN := 0.12       # 扳机指伸直到位的时长
const F_CURL_DEG := [10.0, 14.0, 9.0, 11.0, 15.0, 10.0, 11.0, 15.0, 10.0, 9.0, 13.0, 8.0]   # 左 2-5 指握匣微屈（度，与 Hands.FINGERS_L 同序）
const F_THUMB_DEG := [12.0, 9.0, 5.0]        # 左拇指压匣前面
const F_HANDLE_DEG := [34.0, 44.0, 26.0, 36.0, 46.0, 28.0, 34.0, 44.0, 26.0, 28.0, 38.0, 22.0]  # 左 2-5 指钩拉机柄
const F_HANDLE_GAIN := 0.9                   # 逐枪钩柄幅度标量（提把下钩柄，收一成）
const F_TRIGGER_DEG := [-17.0, -24.0, -15.0] # 右食指伸直（负角 = 向掌外伸）
# ---- 事件反应（Motion.sample 脉冲 + 落座衰减波；只加在枪身呈现上） ----
const REACTION_GAIN := 2.0
const RING_DUR := 0.34
const STROKE_MAX := 1.0

static func _w(a: float, b: float, t: float) -> float:
    return smoothstep(a, b, t)

static func _prog(a: float, b: float, t: float, drive: float) -> float:
    return Motion.progress((t - a) / maxf(b - a, 0.0001), drive)

## 主采样：返回一帧的全部演出量。seated 是弹匣节点在武器空间的静止原点
## （视图的 mag_rest.origin，与 WPN_MagazineSeated 同点）。
## from_seat=true 是 charge_only（弹匣已落座、只补拉机柄）：跳过弹匣段，手从护木起步。
static func sample_reload(t: float, dur: float, markers: Dictionary, empty: bool, seated: Vector3, from_seat: bool = false) -> Dictionary:
    var rel := float(markers.get("mag_release", 0.225))
    var stow := float(markers.get("mag_stow", 0.775))
    var draw := float(markers.get("mag_draw", 0.9375))
    var seat := float(markers.get("mag_seat", 1.70))
    var charge := float(markers.get("charge_handle", dur))
    var pull_end := minf(rel + PULL_DUR, stow - 0.04)
    var insert_start := maxf(seat - INSERT_DUR, draw + 0.05)
    # ---- 呈现权重 ----
    var present := 0.0
    if from_seat:
        present = _prog(seat, seat + 0.20, t, 1.1) * (1.0 - _prog(charge + 0.02, dur, t, 1.0))
    else:
        present = _prog(0.0, rel + 0.06, t, 1.2)
        if empty:
            present *= 1.0 - _prog(charge + 0.02, dur, t, 1.0)
        else:
            present *= 1.0 - _prog(seat + RETURN_DELAY, dur, t, 1.0)
    present = clampf(present, 0.0, 1.0)
    # ---- 枪身偏移（呈现 + 事件反应） ----
    var rot := Basis(Vector3.FORWARD, PRESENT_ROLL * present) * Basis(Vector3.RIGHT, PRESENT_PITCH * present) * Basis(Vector3.UP, PRESENT_YAW * present)
    var weapon_offset := Transform3D(rot, WELL_PIVOT - rot * WELL_PIVOT)
    weapon_offset.origin += PRESENT_LIFT * present
    weapon_offset = weapon_offset * _reaction(t, rel, seat, charge, empty, from_seat)
    # ---- 支撑手权重 ----
    var grip_mag := 0.0
    var grip_handle := 0.0
    var stroke := 0.0
    if from_seat:
        grip_handle = _prog(seat + 0.02, seat + CHARGE_RISE_B, t, 1.2) * (1.0 - _prog(charge + 0.03, dur - 0.02, t, 1.0))
        stroke = _stroke(t, charge)
    elif empty:
        grip_mag = _prog(0.0, rel, t, 1.3) * (1.0 - _prog(seat + CHARGE_RISE_A, seat + CHARGE_RISE_B, t, 1.0))
        grip_handle = _prog(seat + CHARGE_RISE_A, seat + CHARGE_RISE_B, t, 1.2) * (1.0 - _prog(charge + 0.03, dur - 0.02, t, 1.0))
        stroke = _stroke(t, charge)
    else:
        grip_mag = _prog(0.0, rel, t, 1.3) * (1.0 - _prog(seat + RETURN_DELAY, seat + RETURN_DELAY + RETURN_DUR, t, 1.0))
    # ---- 弹匣 ----
    var mag_mode := 0            # 0 武器空间 / 1 携带弧线 / 2 藏于腰带
    var mag_xf := Transform3D(Basis.IDENTITY, seated)
    var mag_visible := true
    var carry_u := 0.0
    var carry_down := true
    if from_seat:
        pass                     # 弹匣全程落座
    elif t < rel:
        pass                     # 落座静止（手在接近中）
    elif t < pull_end:
        var k := _prog(rel, pull_end, t, PULL_DRIVE)
        mag_xf.origin = seated + PULL * (PULL_DIST * k)
    elif t < stow:
        mag_mode = 1; carry_down = true
        carry_u = _prog(pull_end, stow, t, 1.1)
    elif t < draw:
        mag_mode = 2; mag_visible = false
        mag_xf = Transform3D(Basis.from_euler(CARRY_EULER), BELT)
    elif t < insert_start:
        mag_mode = 1; carry_down = false
        carry_u = _prog(draw, insert_start, t, 1.1)
    elif t < seat:
        var k2 := _prog(insert_start, seat, t, INSERT_DRIVE)
        mag_xf.origin = seated + PULL * (PULL_DIST * (1.0 - k2))
    elif t < seat + SETTLE_DUR:
        var bump := Motion.damped_wave(t, seat, SETTLE_DUR, 1.25, 3.5)
        mag_xf.origin = seated - PULL * (OVERSHOOT_M * bump)
    return {
        "present": present,
        "weapon_offset": weapon_offset,
        "grip_mag": clampf(grip_mag, 0.0, 1.0),
        "grip_handle": clampf(grip_handle, 0.0, 1.0),
        "stroke": clampf(stroke, 0.0, STROKE_MAX),
        "mag_mode": mag_mode,
        "mag_xf": mag_xf,
        "mag_visible": mag_visible,
        "carry_u": carry_u,
        "carry_down": carry_down,
    }

## 手指层采样：入参与 sample_reload 同钟同锚（from_seat 时 t 已被视图重映射
## 到 [seat, dur] 段，与 sample_reload 的 from_seat 支同口径）。四通道起止
## 严格为 0；视图把通道翻成 Hands.open_hand / Hands.curl 调用，手指姿态不
## 反过来影响 IK 目标与接触关系。
static func sample_fingers(t: float, dur: float, markers: Dictionary, empty: bool, from_seat: bool = false) -> Dictionary:
    var rel := float(markers.get("mag_release", 0.225))
    var seat := float(markers.get("mag_seat", 1.70))
    var charge := float(markers.get("charge_handle", dur))
    var open_l := 0.0
    var squeeze := 0.0
    var handle := 0.0
    var trig := 0.0
    if from_seat:
        trig = _prog(seat, seat + F_TRIG_IN, t, 1.0) * (1.0 - _prog(charge + STROKE_RETURN * 0.5, dur, t, 1.0))
        handle = _prog(seat + 0.02, seat + CHARGE_RISE_B, t, 1.2) * (1.0 - _prog(charge + 0.03, dur - 0.02, t, 1.0))
    else:
        # 扳机指：动作开始即离扳机，支撑手归位（空仓为枪机复进）后才回位
        var out_at := charge + STROKE_RETURN * 0.5 if empty else seat + RETURN_DELAY + RETURN_DUR * 0.5
        trig = _prog(0.0, F_TRIG_IN, t, 1.0) * (1.0 - _prog(out_at, dur, t, 1.0))
        # 左手张开：拔匣前松开护木 + 落座瞬间松开弹匣
        open_l = F_OPEN_PEAK * _prog(rel - F_OPEN_LEAD, rel, t, 1.0) * (1.0 - _prog(rel, rel + PULL_DUR * 0.55, t, 1.0))
        open_l += F_SEAT_OPEN * _prog(seat - 0.03, seat + 0.08, t, 1.0) * (1.0 - _prog(seat + RETURN_DELAY, seat + RETURN_DELAY + RETURN_DUR, t, 1.0))
        # 握匣握力：拔出蓄力渐紧、携带保持、落座后泄掉
        squeeze = _prog(rel - 0.02, rel + PULL_DUR * 0.6, t, 1.2) * (1.0 - _prog(seat + 0.02, seat + SETTLE_DUR + 0.10, t, 1.0))
        if empty:
            handle = _prog(seat + CHARGE_RISE_A, seat + CHARGE_RISE_B, t, 1.2) * (1.0 - _prog(charge + 0.03, dur - 0.02, t, 1.0))
    return {
        "open_L": clampf(open_l, 0.0, 1.0),
        "squeeze_L": clampf(squeeze, 0.0, 1.0),
        "curl_handle": clampf(handle * F_HANDLE_GAIN, 0.0, 1.0),
        "trigger_R": clampf(trig, 0.0, 1.0),
    }

static func _stroke(t: float, charge: float) -> float:
    var back := _prog(charge - STROKE_BACK, charge, t, 1.25)
    var fwd := _prog(charge + STROKE_DWELL, charge + STROKE_DWELL + STROKE_RETURN, t, 0.8)
    return back * (1.0 - fwd)

## 事件反应：拔匣一沉、落座一顿（带衰减铃振）、拉机柄一带。只作用于枪身，
## 不碰手部目标（接触关系由 IK 目标保证，不靠反应曲线造假）。
static func _reaction(t: float, rel: float, seat: float, charge: float, empty: bool, from_seat: bool) -> Transform3D:
    var entries: Array = []
    if not from_seat:
        entries.append({"at": rel, "duration": 0.18, "attack": 0.30, "rebound": 0.25,
            "move": Vector3(0, -0.0012, 0.0010), "turn": Vector3(0.006, 0, -0.004)})
        entries.append({"at": seat, "duration": 0.30, "attack": 0.22, "rebound": 0.38,
            "move": Vector3(0, 0.0022, -0.0022), "turn": Vector3(-0.010, 0.002, 0.005)})
    if empty:
        entries.append({"at": charge, "duration": 0.22, "attack": 0.30, "rebound": 0.30,
            "move": Vector3(0, 0.0012, 0.0018), "turn": Vector3(-0.006, 0, 0.003)})
    var xf := Motion.sample(t, entries, REACTION_GAIN)
    if not from_seat:
        var ring := Motion.damped_wave(t, seat, RING_DUR, 2.0, 5.0)
        xf = xf * Transform3D(Basis.from_euler(Vector3(-0.006, 0.001, 0.003) * ring), Vector3(0, 0.0012, -0.0012) * ring)
    return xf

## 视图空间二次弧线（中点下沉 dip、横向略向支撑侧），端点与两端朝向严格过点。
static func arc(a: Transform3D, b: Transform3D, u: float, dip: float) -> Transform3D:
    var mid := (a.origin + b.origin) * 0.5 + Vector3(-0.02, -dip, 0.015)
    var p := a.origin.lerp(mid, u).lerp(mid.lerp(b.origin, u), u)
    var basis := a.basis.orthonormalized().slerp(b.basis.orthonormalized(), u)
    return Transform3D(basis, p)
