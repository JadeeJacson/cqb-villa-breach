extends RefCounted
## M490 专属换弹时间轴（折转双管，非盒式弹匣）：纯数据 + 纯函数，永不碰
## 库存/弹药。语义时刻归 SpecialProfile 的 markers 所有（open / load /
## close，落账提交在 load——壳压入膛即结算，Weapon 权威不变），本文件只
## 在锚点之间排演出关键帧。动作原语与盒式弹匣枪不同：铰链开合角、抽壳器
## 行程、支撑手移向膛尾——没有弹匣实体可动，就动机构本身。
## 开铰角直接复用 m490_break_present.gd 的 OPEN_ANGLE（同一几何口径，
## 该文件的 angle() 按原始进度查表是存量路径，本文件按 markers 时刻驱动）。
## 时间一律是状态机动作秒（与视图 t = action_p * dur 同钟）。
const Motion = preload("res://scripts/fps/motion/fps_action_motion.gd")
const BreakPresent = preload("res://scripts/fps/shotgun/m490_break_present.gd")

# ---- 分段（相对语义锚点，秒） ----
const CLOSE_DUR := 0.18       # close 标记起铰链合拢的时长
const RING_DUR := 0.22        # 合拢到位后的铰链衰减铃振
const RING_RAD := 0.02        # 铃振幅值（弧度，绕铰链横轴）
const EXT_UP := 0.07          # 铰开到位后抽壳器顶壳的时长
const EXT_DOWN_A := 0.04      # load 前抽壳器开始回落（相对 load）
const EXT_DOWN_B := 0.08      # load 后抽壳器回落到位（相对 load）
const EXT_TRAVEL := 0.012     # 抽壳器行程（m，膛尾方向 +z）
# ---- 枪身呈现（亮出膛尾） ----
const PRESENT_EULER := Vector3(0.10, 0.22, 0.16)
const PRESENT_LIFT := Vector3(-0.03, -0.01, 0.02)
const ARMS_SHIFT := Vector3(-0.02, 0.0, -0.05)
# ---- 事件反应 ----
const REACTION_GAIN := 1.6

static func _w(a: float, b: float, t: float) -> float:
    return smoothstep(a, b, t)

static func _prog(a: float, b: float, t: float, drive: float) -> float:
    return Motion.progress((t - a) / maxf(b - a, 0.0001), drive)

## 主采样：返回一帧的全部演出量。markers 需含 open / load / close。
static func sample_reload(t: float, dur: float, markers: Dictionary) -> Dictionary:
    var open := float(markers.get("open", dur * 0.25))
    var load := float(markers.get("load", dur * 0.60))
    var close := float(markers.get("close", dur * 0.80))
    # ---- 呈现权重 ----
    var present := _prog(0.0, open * 0.8, t, 1.2) * (1.0 - _prog(close, dur, t, 1.0))
    present = clampf(present, 0.0, 1.0)
    # ---- 枪身偏移（呈现 + 事件反应） ----
    var rot := Basis.from_euler(PRESENT_EULER * present)
    var weapon_offset := Transform3D(rot, PRESENT_LIFT * present)
    weapon_offset = weapon_offset * _reaction(t, open, load, close)
    # ---- 铰链：开铰走 drive 曲线（先滞后、管身自重落下），合拢后带铃振 ----
    var hinge_u := _prog(0.0, open, t, 1.35) * (1.0 - _prog(close, close + CLOSE_DUR, t, 1.15))
    var hinge := BreakPresent.OPEN_ANGLE * hinge_u
    hinge += BreakPresent.OPEN_ANGLE * (RING_RAD / absf(BreakPresent.OPEN_ANGLE)) \
        * Motion.damped_wave(t, close + CLOSE_DUR, RING_DUR, 1.5, 4.0)
    if t >= dur:
        hinge = 0.0
    # ---- 抽壳器：铰开到位顶壳（抛壳拍），压壳前回落 ----
    var extractor := _prog(open, open + EXT_UP, t, 1.2) * (1.0 - _prog(load - EXT_DOWN_A, load + EXT_DOWN_B, t, 1.0))
    # ---- 支撑手：离开前护木 → 膛尾压壳 → 回护木 ----
    var hand_breech := _prog(open + 0.03, load - 0.08, t, 1.15) * (1.0 - _prog(load + 0.05, close + 0.02, t, 1.0))
    return {
        "present": present,
        "weapon_offset": weapon_offset,
        "hinge": hinge,
        "extractor": clampf(extractor, 0.0, 1.0) * EXT_TRAVEL,
        "hand_breech": clampf(hand_breech, 0.0, 1.0),
    }

# ---- 手指层（相对语义锚点，秒；通道 0..1，与 sample_reload 同钟） ----
# 左手：移向膛尾途中张开接壳（open_L 随接近包络）、load 瞬间收拢压壳
# （curl_L 脉冲对齐落账标记）；右手食指：开膛全程离扳机伸直。
const F_CURL_DEG := [18.0, 22.0, 12.0, 16.0, 20.0, 12.0, 10.0, 12.0, 8.0, 6.0, 8.0, 5.0]   # 左 2-5 指压壳（度，与 Hands.FINGERS_L 同序）
const F_THUMB_DEG := [16.0, 10.0, 6.0]       # 左拇指抵壳底缘
const F_TRIGGER_DEG := [-17.0, -24.0, -15.0] # 右食指伸直（负角 = 向掌外伸）

## 手指层采样：三通道起止严格为 0；视图翻成 Hands.open_hand / Hands.curl。
static func sample_fingers(t: float, dur: float, markers: Dictionary) -> Dictionary:
    var open := float(markers.get("open", dur * 0.25))
    var load := float(markers.get("load", dur * 0.60))
    var close := float(markers.get("close", dur * 0.80))
    var reach := _prog(open + 0.02, load - 0.06, t, 1.1) * (1.0 - _prog(load + 0.04, close + 0.05, t, 1.0))
    var curl_l := 0.85 * _prog(load - 0.10, load, t, 1.2) * (1.0 - _prog(load + 0.04, close + 0.02, t, 1.0))
    var trig := _prog(0.0, open * 0.8, t, 1.0) * (1.0 - _prog(close, dur, t, 1.0))
    return {
        "open_L": clampf(0.5 * reach, 0.0, 1.0),
        "curl_L": clampf(curl_l, 0.0, 1.0),
        "trigger_R": clampf(trig, 0.0, 1.0),
    }

## 事件反应：开铰管身一沉、压壳一顿、合拢一磕。只作用于枪身。
static func _reaction(t: float, open: float, load: float, close: float) -> Transform3D:
    var entries: Array = [
        {"at": open, "duration": 0.20, "attack": 0.30, "rebound": 0.25,
            "move": Vector3(0, -0.0015, 0.0012), "turn": Vector3(0.008, 0, -0.004)},
        {"at": load, "duration": 0.18, "attack": 0.25, "rebound": 0.30,
            "move": Vector3(0, 0.0012, -0.0012), "turn": Vector3(-0.006, 0.001, 0.003)},
        {"at": close + CLOSE_DUR, "duration": 0.24, "attack": 0.22, "rebound": 0.35,
            "move": Vector3(0, 0.0020, -0.0020), "turn": Vector3(-0.009, 0.002, 0.004)},
    ]
    return Motion.sample(t, entries, REACTION_GAIN)
