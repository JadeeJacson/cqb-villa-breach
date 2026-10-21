class_name FpsWeaponProfile
extends RefCounted
## 第一人称状态机用的武器参数表（纯数据，单位：秒）。
## 时间点沿用 scripts/fps/ak/fps_reload_timeline.gd 的 AK 战术换弹标记；
## 空仓换弹/近战/投掷/互动/检视为占位值，P3/P5 在手臂实模上校准。
## 每把枪各自一份：状态机复用，枪的性格（节奏、时长）留在数据里。


static func ak() -> Dictionary:
    return {
        "id": "ak",
        "capacity": 30,
        "auto": true,
        "fire_interval": 0.1,
        "ads_time": 0.16,
        "draw": {"dur": 0.5},
        "holster": {"dur": 0.3},
        "melee": {"dur": 0.6, "markers": {"hit": 0.2}},
        "throw": {"dur": 1.0, "markers": {"release": 0.4}},
        "interact": {"dur": 0.6, "markers": {"use": 0.3}},
        "inspect": {"dur": 3.2},
        "reload_tac": {
            "dur": 2.8,
            "markers": {"mag_release": 0.34, "mag_stow": 1.30, "mag_draw": 1.46, "mag_seat": 2.42},
            "commit": "mag_seat",
        },
        "reload_empty": {
            "dur": 3.4,
            "markers": {"mag_release": 0.34, "mag_stow": 1.30, "mag_draw": 1.46, "mag_seat": 2.42, "bolt_release": 2.85},
            "commit": "mag_seat",
        },
    }
