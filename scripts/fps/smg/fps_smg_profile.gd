extends RefCounted
## VK-9 profile: straight-in mag reload on the SMG model, closed-bolt charge on empty.
## Durations scale from the 1.72s SMG reload datum, same construction as CS01.
const Base = preload("res://scripts/fps/core/fps_weapon_profile.gd")
const Frame = preload("res://scripts/fps/core/fps_view_frame.gd")
static func make(data = null, feel_mult: float = 1.0) -> Dictionary:
    var p := Base.smg()
    p.id = "vk9"
    p.eye_relief_m = 0.42
    p.view_fov = Frame.VM_FOV
    p.reload_charge = {"dur":0.72,"markers":{"charge_handle":0.46}}
    var scale_time := 1.0
    if data != null:
        p.capacity = int(data.mag_size)
        p.fire_interval = 60.0 / maxf(float(data.rpm), 1.0)
        p.auto = bool(data.auto_fire)
        scale_time = maxf(float(data.reload_time), 0.3) / 1.72
    scale_time /= maxf(feel_mult, 0.1)
    for key in ["reload_tac", "reload_empty", "reload_charge"]:
        p[key].dur *= scale_time
        for marker in p[key].markers:
            p[key].markers[marker] *= scale_time
    p["frame"] = {"hip_origin": Vector3(0.10, -0.18, -0.34)}   # 画框适配（2026-11-04 前移修订：z 由 -0.40 前移至 -0.34，见 FpsViewFrame）
    return p
