extends RefCounted

const Base = preload("res://scripts/fps/core/fps_weapon_profile.gd")
const Frame = preload("res://scripts/fps/core/fps_view_frame.gd")

static func make(data = null, feel_mult: float = 1.0) -> Dictionary:
    var p := Base.smg()
    p.id = "special"
    p.eye_relief_m = 0.50
    p.view_fov = Frame.VM_FOV
    var duration := 1.8
    if data != null:
        p.capacity = int(data.mag_size)
        p.fire_interval = 60.0 / maxf(float(data.rpm), 1.0)
        p.auto = bool(data.auto_fire)
        duration = maxf(float(data.reload_time), 0.5)
    duration /= maxf(feel_mult, 0.1)
    var markers := {"open": duration * 0.25, "load": duration * 0.60, "close": duration * 0.80}
    p.reload_tac = {"dur": duration, "markers": markers.duplicate(true), "commit": "load"}
    p.reload_empty = {"dur": duration, "markers": markers.duplicate(true), "commit": "load"}
    p.reload_charge = {"dur": 0.01, "markers": {}}
    return p
