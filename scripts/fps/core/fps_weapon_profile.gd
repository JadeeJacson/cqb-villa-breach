class_name FpsWeaponProfile
extends RefCounted
## 第一人称状态机用的武器参数表（纯数据，单位：秒）。
## 手感基调（2026-10-21 制作人定）：像 COD —— 前摇后摇短、动作可被及时打断、衔接连贯。
## 换弹沿用 scripts/fps/ak/fps_reload_timeline.gd 的 AK 战术换弹标记，整体按 AK_RELOAD_SPEED 倍速播放
## （视图的 `rate` 同步放到这个倍速，所以动画与状态机标记在同一时刻）。
## 提交点 = 前钩挂上（mag_hook，对应视图 Timeline.T_HOOK）：与视图 rules 的“钩挂后不可取消”同一语义。
## 空仓换弹目前与战术换弹同一条动画（P5 再加拉机柄）；近战/投掷/互动/检视为占位值，实机校准。
## 每把枪各自一份：状态机复用，枪的性格（节奏、时长）留在数据里。

const Frame = preload("res://scripts/fps/core/fps_view_frame.gd")

## AK 战术换弹：视图时间轴 2.80s → 1.93s
const AK_RELOAD_SPEED := 1.45
const AK_RELOAD_BASE := {
    "mag_release": 0.34, "mag_stow": 1.30, "mag_draw": 1.46, "mag_hook": 2.12, "mag_seat": 2.42,
}
const AK_RELOAD_END := 2.80


## 把视图时间轴上的换弹标记换算成状态机时间（秒）。
static func reload_def(speed: float = AK_RELOAD_SPEED) -> Dictionary:
    var markers := {}
    for k in AK_RELOAD_BASE:
        markers[k] = float(AK_RELOAD_BASE[k]) / speed
    return {"dur": AK_RELOAD_END / speed, "markers": markers, "commit": "mag_hook"}


static func ak() -> Dictionary:
    return {
        "id": "ak",
        "capacity": 30,
        "auto": true,
        "fire_interval": 0.1,
        "ads_time": 0.16,
        "draw": {"dur": 0.40},
        "holster": {"dur": 0.22},
        "melee": {"dur": 0.45, "markers": {"hit": 0.15}},
        "throw": {"dur": 0.85, "markers": {"release": 0.30}},
        "interact": {"dur": 0.5, "markers": {"use": 0.25}},
        "inspect": {"dur": 3.2},
        "reload_tac": reload_def(),
        "reload_empty": reload_def(),
        # 画框适配（AK 家族）：导演写入视图 frame_data；缺省 = 契约基准值。
        "frame": {"gun_scale": Frame.AK_GUN_SCALE, "view_forward_m": Frame.AK_VIEW_FORWARD_M},
    }


## Compact SMG: straight detachable-box insertion. Tactical reload commits when the
## replacement magazine seats; empty reload continues to a visible charge-handle stroke.
const SMG_RELOAD_TAC := {
    "dur": 1.72,
    "markers": {"mag_release": 0.20, "mag_stow": 0.64, "mag_draw": 0.76, "mag_seat": 1.38},
    "commit": "mag_seat",
}
const SMG_RELOAD_EMPTY := {
    "dur": 2.08,
    "markers": {"mag_release": 0.18, "mag_stow": 0.62, "mag_draw": 0.75, "mag_seat": 1.36, "charge_handle": 1.82},
    "commit": "mag_seat",
}


static func smg() -> Dictionary:
    return {
        "id": "smg",
        "capacity": 30,
        "auto": true,
        "fire_interval": 0.075,
        "ads_time": 0.145,
        "view_fov": 72.0,
        "eye_relief_m": 0.120,
        "draw": {"dur": 0.34},
        "holster": {"dur": 0.20},
        "melee": {"dur": 0.42, "markers": {"hit": 0.14}},
        "throw": {"dur": 0.82, "markers": {"release": 0.29}},
        "interact": {"dur": 0.48, "markers": {"use": 0.24}},
        "inspect": {"dur": 2.8},
        "reload_tac": SMG_RELOAD_TAC.duplicate(true),
        "reload_empty": SMG_RELOAD_EMPTY.duplicate(true),
    }
