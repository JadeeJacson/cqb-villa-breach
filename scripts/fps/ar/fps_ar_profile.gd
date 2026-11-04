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
    return p
