extends RefCounted
## IR40 专属换弹时间轴（五巢转轮，非盒式弹匣）：纯数据 + 纯函数，永不碰
## 库存/弹药。语义时刻归 SpecialProfile 的 markers 所有（open / load /
## close，落账提交在 load，Weapon 权威不变），本文件只在锚点之间排演出
## 关键帧。动作原语：转轮在装填窗内整转一圈、五巢逐个停在装填口（每巢
## 前段停驻给支撑手压弹、末段加速转入下一巢），整圈结束角度与起点严格
## 同位（-TAU ≡ 0），不改变击发索引的计数口径（drum_index 仍归视图的
## 击发推进，本文件只给换弹期的附加角）。
## 时间一律是状态机动作秒（与视图 t = action_p * dur 同钟）。
const Motion = preload("res://scripts/fps/motion/fps_action_motion.gd")
const DrumPresent = preload("res://scripts/fps/launcher/ir40_drum_present.gd")

# ---- 枪身呈现（亮出转轮后脸） ----
const PRESENT_EULER := Vector3(0.22, 0.15, 0.30)
const PRESENT_LIFT := Vector3(-0.02, -0.02, 0.03)
const ARMS_SHIFT := Vector3(-0.02, 0.0, -0.05)
# ---- 支撑手压弹 ----
const PRESS_DEPTH := 0.012    # 每巢压弹时手向膛内的附加行程（m，沿 -z）
# ---- 事件反应 ----
const REACTION_GAIN := 1.6
const RING_DUR := 0.26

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
    var present := _prog(0.0, open, t, 1.2) * (1.0 - _prog(close, dur, t, 1.0))
    present = clampf(present, 0.0, 1.0)
    # ---- 枪身偏移（呈现 + 事件反应 + 合巢铃振） ----
    var rot := Basis.from_euler(PRESENT_EULER * present)
    var weapon_offset := Transform3D(rot, PRESENT_LIFT * present)
    weapon_offset = weapon_offset * _reaction(t, load, close)
    var ring := Motion.damped_wave(t, close, RING_DUR, 2.0, 5.0)
    weapon_offset = weapon_offset * Transform3D(Basis.from_euler(Vector3(-0.005, 0.001, 0.002) * ring), Vector3(0, 0.001, -0.001) * ring)
    # ---- 转轮：装填窗内分五步整转一圈（每步前段停驻、末段加速换巢） ----
    var drum_angle := 0.0
    var press := 0.0
    if t >= close:
        drum_angle = -TAU
    elif t > open:
        var u := (t - open) / maxf(close - open, 0.0001)
        var steps := float(DrumPresent.CHAMBERS)
        var su := clampf(u, 0.0, 1.0) * steps
        var idx := floorf(su)
        var frac := su - idx
        var stepped := (idx + Motion.progress(frac, 1.7)) / steps
        drum_angle = -TAU * stepped
        press = _w(0.05, 0.30, frac) * (1.0 - _w(0.45, 0.70, frac))
    # ---- 支撑手：离开护木 → 转轮后脸逐巢压弹 → 回护木 ----
    var hand_drum := _prog(open, open + 0.10, t, 1.15) * (1.0 - _prog(close - 0.02, close + 0.14, t, 1.0))
    return {
        "present": present,
        "weapon_offset": weapon_offset,
        "drum_angle": drum_angle,
        "hand_drum": clampf(hand_drum, 0.0, 1.0),
        "hand_press": clampf(press, 0.0, 1.0) * clampf(hand_drum, 0.0, 1.0),
    }

# ---- 手指层（相对语义锚点，秒；通道 0..1，与 sample_reload 同钟） ----
# 左手跟转轮分步同节拍：每巢停驻段收拢压弹（curl_L 脉冲与 sample_reload
# 的 press 同相位）、换巢转动段微微张开换位（open_L 脉冲）；右手食指：
# 开巢全程离扳机伸直。
const F_CURL_DEG := [20.0, 24.0, 14.0, 18.0, 22.0, 12.0, 12.0, 14.0, 9.0, 8.0, 10.0, 6.0]   # 左 2-5 指压 40mm 弹（度，与 Hands.FINGERS_L 同序）
const F_THUMB_DEG := [14.0, 9.0, 5.0]        # 左拇指抵弹底缘
const F_TRIGGER_DEG := [-17.0, -24.0, -15.0] # 右食指伸直（负角 = 向掌外伸）

## 手指层采样：三通道起止严格为 0；视图翻成 Hands.open_hand / Hands.curl。
static func sample_fingers(t: float, dur: float, markers: Dictionary) -> Dictionary:
    var open := float(markers.get("open", dur * 0.25))
    var close := float(markers.get("close", dur * 0.80))
    # 手指包络比手位包络（0.10s 到位）多一口缓动：手指在手落位后才收拢，
    # 曲线斜率与盒式枪手指层同量级（verify 的 5ms 步差 ≤0.09 口径）。
    var hand_drum := _prog(open, open + 0.16, t, 1.15) * (1.0 - _prog(close - 0.02, close + 0.14, t, 1.0))
    var settled := _prog(open + 0.02, open + 0.12, t, 1.0)
    var press := 0.0
    var rot_ph := 0.0
    if t > open and t < close:
        var u := (t - open) / maxf(close - open, 0.0001)
        var su := clampf(u, 0.0, 1.0) * float(DrumPresent.CHAMBERS)
        var frac := su - floorf(su)
        press = _w(0.05, 0.30, frac) * (1.0 - _w(0.45, 0.70, frac))
        rot_ph = _w(0.68, 0.86, frac) * (1.0 - _w(0.86, 1.0, frac))
    var trig := _prog(0.0, open, t, 1.2) * (1.0 - _prog(close, dur, t, 1.0))
    return {
        "open_L": clampf(hand_drum * rot_ph * 0.35, 0.0, 1.0),
        "curl_L": clampf(hand_drum * (0.35 + 0.65 * press * settled), 0.0, 1.0),
        "trigger_R": clampf(trig, 0.0, 1.0),
    }

## 事件反应：压满落账一顿、合巢转轮锁定一磕。只作用于枪身。
static func _reaction(t: float, load: float, close: float) -> Transform3D:
    var entries: Array = [
        {"at": load, "duration": 0.20, "attack": 0.25, "rebound": 0.30,
            "move": Vector3(0, 0.0012, -0.0012), "turn": Vector3(-0.006, 0.001, 0.003)},
        {"at": close, "duration": 0.24, "attack": 0.22, "rebound": 0.35,
            "move": Vector3(0, 0.0020, -0.0020), "turn": Vector3(-0.009, 0.002, 0.004)},
    ]
    return Motion.sample(t, entries, REACTION_GAIN)
