extends RefCounted
## Long-rail AR: straight-in magazine, non-reciprocating rear charging handle.
## State-machine marker time is the only action clock; no AK rocking-mag events.
const Base = preload("res://scripts/fps/core/fps_weapon_profile.gd")
const Frame = preload("res://scripts/fps/core/fps_view_frame.gd")
## 时间缩放基线 = 基枪（ak）的 reload_time：动画时长按它标定，各枪按自己
## 的 reload_time 等比缩放。基枪数值一改这里必须跟着改——回归有等式断言钉着
## （原先是散在表达式里的裸常数 2.15，脱锚了没人知道，P4-2 M2）。
const BASE_RELOAD := 2.15
static func make(data = null, feel_mult: float = 1.0) -> Dictionary:
    var p := Base.smg()
    p.id = "ar_longrail"
    p.fire_interval = 60.0 / 780.0
    p.ads_time = 0.18
    p.eye_relief_m = 0.50
    p.view_fov = Frame.VM_FOV
    p.reload_tac = {"dur":2.15,"markers":{"mag_release":0.225,"mag_stow":0.775,"mag_draw":0.9375,"mag_seat":1.70},"commit":"mag_seat"}
    p.reload_empty = {"dur":2.60,"markers":{"mag_release":0.225,"mag_stow":0.775,"mag_draw":0.9375,"mag_seat":1.70,"charge_handle":2.275},"commit":"mag_seat"}
    p.reload_charge = {"dur":0.90,"markers":{"charge_handle":0.575}}
    var scale_time := 1.0
    if data != null:
        p.capacity = int(data.mag_size)
        p.fire_interval = 60.0 / maxf(float(data.rpm), 1.0)
        p.auto = bool(data.auto_fire)
        scale_time = maxf(float(data.reload_time), 0.3) / BASE_RELOAD
    scale_time /= maxf(feel_mult, 0.1)
    for key in ["reload_tac", "reload_empty", "reload_charge"]:
        p[key] = p[key].duplicate(true)
        p[key].dur *= scale_time
        for marker in p[key].markers:
            p[key].markers[marker] *= scale_time
    # 逐枪画框适配（画框契约）：腰射原点 + 孔径目镜距，视图 weapon_pose 优先读
    # 这里。2026-11-04 前移修订后与视图 FAMILY_FRAMING 兜底值分工：生产一律走
    # 本表，FAMILY_FRAMING 只保留给无 frame 数据的构造（见 FpsViewFrame）。
    # relief 于 2026-11-04 包三按托顶黑影判据逐枪重标定（ADS 帧实测，见
    # FpsViewFrame 契约注记）：ar 0.34→0.44、br01 0.50→0.58、qbz 0.40→0.50。
    var frames := {
        "ar15": {"hip_origin": Vector3(0.12, -0.20, -0.28), "relief": 0.44},
        "ar_longrail": {"hip_origin": Vector3(0.12, -0.20, -0.28), "relief": 0.44},
        "br01": {"hip_origin": Vector3(0.12, -0.20, -0.32), "relief": 0.58},
        "qbz": {"hip_origin": Vector3(0.12, -0.20, -0.36), "relief": 0.50},
    }
    var gid := String(data.id) if data != null and "id" in data else "ar_longrail"
    p["frame"] = frames.get(gid, frames["ar_longrail"])
    # 逐枪支撑手握法（2026-11-05 精修，捕获定标、结账见 grip_polish 报告）：
    # 视图只读本表、不按枪分支。字段口径——
    #   wrist_rot：腕部 IK 目标基底的武器空间欧拉偏移（度，x 俯仰/y 偏航/z 沿
    #     枪管滚转）；目标原点按新基底重算，掌心接触点仍钉在 WPN_Support_L。
    #   curl / thumb：保持态手指附加卷曲（度，与 Hands.FINGERS_L / THUMB_L
    #     同序），权重 (1-grip_mag)(1-curl_handle)，换弹两端与保持姿势连续。
    #   support_shift（仅 br01）：保持态握点微移（武器空间，米，同权重衰减）；
    #     br01 锚点在护木后段，微移 14mm 仍在后段范围内（上限 3cm）。
    # 定性：卡宾组（ar15/ar_longrail）把 C 形握收自然——腕滚转+下沉后拇指离
    # 导轨顶面贴护木侧面、手指自下包握；qbz 只修腕（下沉+内扣破直腕）+轻贴
    # 卷曲，握法本体不动；br01 换托底式（大滚转+下沉+握点下移后移，掌心朝上
    # 托护木下侧、手指自远侧轻扣、拇指放平），与卡宾前伸握明确区分。
    var grips := {
        "ar15": {"wrist_rot": Vector3(-10, 0, 16), "curl": [8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 6.0, 6.0, 6.0], "thumb": [12.0, 8.0, 3.0]},
        "ar_longrail": {"wrist_rot": Vector3(-10, 0, 16), "curl": [8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 6.0, 6.0, 6.0], "thumb": [12.0, 8.0, 3.0]},
        "br01": {"wrist_rot": Vector3(-16, 0, 30), "curl": [-4.0, 2.0, 8.0, -4.0, 2.0, 8.0, -4.0, 2.0, 8.0, -3.0, 2.0, 6.0], "thumb": [-4.0, 2.0, 0.0], "support_shift": Vector3(0, -0.008, 0.012)},
        "qbz": {"wrist_rot": Vector3(-12, 0, 12), "curl": [6.0, 6.0, 6.0, 6.0, 6.0, 6.0, 6.0, 6.0, 6.0, 5.0, 5.0, 5.0], "thumb": [10.0, 6.0, 2.0]},
    }
    p["grip"] = grips.get(gid, {})
    return p
