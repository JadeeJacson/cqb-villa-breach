extends RefCounted

const Base = preload("res://scripts/fps/core/fps_weapon_profile.gd")
const Frame = preload("res://scripts/fps/core/fps_view_frame.gd")

static func make(data = null, feel_mult: float = 1.0) -> Dictionary:
    var p := Base.smg()
    p.id = "special"
    p.eye_relief_m = 0.58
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
    # 画框适配：FOV 72→75 时曾按相似变换 ×tan(36°)/tan(37.5°)≈0.947 补偿腰射原点
    # （旧字面量 (0.14,-0.20,-0.50) → (0.133,-0.189,-0.474)）；2026-11-04 前移修订
    # 再沿视线轴前移至 -0.414（见 FpsViewFrame）。
    p["frame"] = {"hip_origin": Vector3(0.133, -0.189, -0.414)}
    return p
