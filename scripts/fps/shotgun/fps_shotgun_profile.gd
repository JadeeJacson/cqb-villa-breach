class_name FpsShotgunProfile
extends RefCounted
## Dedicated tube-fed shotgun timings. The generic FPS state machine may consume
## the high-level values, while the shotgun adapter owns repeated shell commits
## and the post-shot pump cycle. It must never use the AK magazine timeline.

const CAPACITY := 6
const FOV_DEG := 72.0   # 画框契约（FpsViewFrame.SHOTGUN_VM_FOV）：霰弹线例外 72°。
                         # 沿革：2026-10-25 制作人裁决「霰弹偏小 → FOV 72→64」写进了本文件与
                         # grip_profile.json，但生产里 WeaponManager._select_director 一直以 72
                         # 覆盖导演的进场写入，64 从未在生产生效、验收观感即 72。2026-11-04 视角
                         # 统一把三处来源对齐到生产实效 72（画面零变化），64 的放大意图如需恢复，
                         # 须同时改 wm 覆盖并重过两道几何标定闸（枪托 50mm 后坐余量/前臂 45° 连续性）。
const EYE_RELIEF_M := 0.145
const PUMP_TRAVEL_M := 0.105

const RELOAD_BEGIN := {
    "dur": 0.28,
    "markers": {"reload_open": 0.18},
}
const SHELL_CYCLE := {
    "dur": 0.62,
    "markers": {
        "shell_draw": 0.08,
        "shell_port": 0.34,
        "shell_insert": 0.48,
    },
    "commit": "shell_insert",
}
const RELOAD_END := {
    "dur": 0.36,
    "markers": {"reload_close": 0.20},
}
const PUMP_CYCLE := {
    "dur": 0.42,
    "markers": {
        "unlock": 0.08,
        "rear": 0.18,
        "eject": 0.20,
        "forward": 0.34,
        "lock": 0.42,
    },
}


static func shotgun() -> Dictionary:
    return {
        "id": "m870",
        "capacity": CAPACITY,
        "auto": false,
        "fire_interval": 60.0 / 68.0,
        "ads_time": 0.19,
        "fov": FOV_DEG,
        "eye_relief_m": EYE_RELIEF_M,
        "draw": {"dur": 0.46},
        "holster": {"dur": 0.25},
        "melee": {"dur": 0.52, "markers": {"hit": 0.18}},
        "throw": {"dur": 0.85, "markers": {"release": 0.30}},
        "interact": {"dur": 0.5, "markers": {"use": 0.25}},
        "inspect": {"dur": 3.4},
        "reload_type": "tube_per_shell",
        "reload_begin": RELOAD_BEGIN.duplicate(true),
        "reload_shell": SHELL_CYCLE.duplicate(true),
        "reload_end": RELOAD_END.duplicate(true),
        "pump": PUMP_CYCLE.duplicate(true),
    }


static func shells_needed(current: int, reserve: int, capacity: int = CAPACITY) -> int:
    return mini(maxi(capacity - maxi(current, 0), 0), maxi(reserve, 0))


static func reload_duration(current: int, reserve: int, capacity: int = CAPACITY) -> float:
    var count := shells_needed(current, reserve, capacity)
    if count <= 0:
        return 0.0
    return float(RELOAD_BEGIN["dur"]) + float(SHELL_CYCLE["dur"]) * count + float(RELOAD_END["dur"])


static func pump_offset(t: float) -> float:
    var rear := float(PUMP_CYCLE["markers"]["rear"])
    var forward := float(PUMP_CYCLE["markers"]["forward"])
    var end := float(PUMP_CYCLE["dur"])
    if t <= 0.0 or t >= end:
        return 0.0
    if t < rear:
        return PUMP_TRAVEL_M * smoothstep(0.0, rear, t)
    if t < forward:
        return lerpf(PUMP_TRAVEL_M, 0.0, smoothstep(rear, forward, t))
    return 0.0


static func timeline_failures() -> Array[String]:
    var errors: Array[String] = []
    if String(SHELL_CYCLE.get("commit", "")) != "shell_insert":
        errors.append("shell commit marker mismatch")
    var shell_markers: Dictionary = SHELL_CYCLE["markers"]
    if not (float(shell_markers["shell_draw"]) < float(shell_markers["shell_port"])
            and float(shell_markers["shell_port"]) < float(shell_markers["shell_insert"])
            and float(shell_markers["shell_insert"]) < float(SHELL_CYCLE["dur"])):
        errors.append("shell marker order invalid")
    var pump_markers: Dictionary = PUMP_CYCLE["markers"]
    if not (float(pump_markers["unlock"]) < float(pump_markers["rear"])
            and float(pump_markers["rear"]) < float(pump_markers["eject"])
            and float(pump_markers["eject"]) < float(pump_markers["forward"])
            and float(pump_markers["forward"]) <= float(PUMP_CYCLE["dur"])):
        errors.append("pump marker order invalid")
    if pump_offset(float(pump_markers["rear"])) < PUMP_TRAVEL_M * 0.99:
        errors.append("pump does not reach rear stop")
    if absf(pump_offset(float(PUMP_CYCLE["dur"]))) > 0.0001:
        errors.append("pump does not reset")
    return errors