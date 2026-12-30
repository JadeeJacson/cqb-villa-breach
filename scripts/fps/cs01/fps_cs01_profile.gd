extends RefCounted
## CS-01 has its own straight-in reload, never AK rocking-mag markers.
const Base = preload("res://scripts/fps/core/fps_weapon_profile.gd")
const Frame = preload("res://scripts/fps/core/fps_view_frame.gd")
## 时间缩放基线 = vk9/cs01 的 reload_time（同为 1.72）：口径同 ArProfile.BASE_RELOAD，
## 回归有等式断言钉着（原先是裸常数，P4-2 M2）。
const BASE_RELOAD := 1.72
static func make(data = null, feel_mult: float = 1.0) -> Dictionary:
    var p := Base.smg()
    p.id = "cs01"
    p.eye_relief_m = 0.50
    p.view_fov = Frame.VM_FOV
    p.reload_charge = {"dur":0.72,"markers":{"charge_handle":0.46}}
    var scale_time := 1.0
    if data != null:
        p.capacity = int(data.mag_size)
        p.fire_interval = 60.0 / maxf(float(data.rpm), 1.0)
        p.auto = bool(data.auto_fire)
        scale_time = maxf(float(data.reload_time), 0.3) / BASE_RELOAD
    scale_time /= maxf(feel_mult, 0.1)
    for key in ["reload_tac", "reload_empty", "reload_charge"]:
        p[key].dur *= scale_time
        for marker in p[key].markers:
            p[key].markers[marker] *= scale_time
    p["frame"] = {"hip_origin": Vector3(0.12, -0.20, -0.36)}   # 画框适配（2026-11-04 前移修订：z 由 -0.42 前移至 -0.36，见 FpsViewFrame）
    # 支撑手握法（2026-11-05 精修，字段口径同 ArProfile grips 表）：卡宾口径
    # 收 C 形握——腕滚转+下沉、拇指离护木上沿贴侧面、手指自下包握；握点不动。
    p["grip"] = {"wrist_rot": Vector3(-10, 0, 14), "curl": [8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 6.0, 6.0, 6.0], "thumb": [12.0, 8.0, 3.0]}
    return p
