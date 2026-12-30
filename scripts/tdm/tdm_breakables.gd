extends RefCounted
## TDM 可破坏散件（P1）：木箱/纸箱/金属桶三型，Bullet-only 层 128（不进导航、
## 不挡人走位，纯弹着目标——想打碎练枪/清视线）。由各竞技场 initialize 末尾摆点，
## BreakableProp 机制与别墅可破坏小件同源（weapon._fire_bullet 认 meta("breakable")）。

const BreakableProp = preload("res://scripts/props/breakable_prop.gd")

const ENTRIES := {
    "crate": {"id": "tdm_crate", "hp": 3.0, "material": "wood", "size": [0.72, 0.72, 0.72],
        "parts": [
            {"box": [0.72, 0.72, 0.72], "pos": [0, 0.36, 0], "mat": "wood_dark"},
            {"box": [0.78, 0.06, 0.78], "pos": [0, 0.7, 0], "mat": "wood"},
        ]},
    "carton": {"id": "tdm_carton", "hp": 1.6, "material": "paper", "size": [0.56, 0.5, 0.44],
        "parts": [
            {"box": [0.56, 0.5, 0.44], "pos": [0, 0.25, 0], "mat": "paper"},
            {"box": [0.58, 0.05, 0.1], "pos": [0, 0.48, 0], "mat": "white"},
        ]},
    "barrel": {"id": "tdm_barrel", "hp": 2.2, "material": "metal", "size": [0.62, 0.88, 0.62],
        "parts": [
            {"cyl": [0.31, 0.88], "pos": [0, 0.44, 0], "mat": "metal"},
            {"cyl": [0.33, 0.06], "pos": [0, 0.86, 0], "mat": "metal_dark"},
        ]},
}

## 每图摆点（世界坐标，走道边/掩体脚——128 层不挡路，但摆开点不碍眼）。
const SPOTS := {
    "cargo": [
        ["crate", Vector3(-11.2, 0, 13.0)], ["carton", Vector3(-11.6, 0, 12.2)],
        ["barrel", Vector3(11.2, 0, 13.0)], ["crate", Vector3(11.6, 0, -12.2)],
        ["carton", Vector3(-2.2, 0, -9.4)], ["barrel", Vector3(2.2, 0, 9.4)],
        ["crate", Vector3(-6.4, 0, -16.2)], ["carton", Vector3(6.4, 0, 16.2)],
        ["barrel", Vector3(-3.4, 0, 20.2)], ["crate", Vector3(3.4, 0, -20.2)],
    ],
    "depot": [
        ["crate", Vector3(-14.5, 0, 8.5)], ["carton", Vector3(-13.6, 0, 7.8)],
        ["barrel", Vector3(7.5, 0, 8.5)], ["crate", Vector3(6.6, 0, -2.2)],
        ["carton", Vector3(-13.2, 0, -10.5)], ["barrel", Vector3(-2.0, 0, -12.2)],
        ["crate", Vector3(12.4, 0, -6.2)], ["carton", Vector3(4.2, 0, 2.2)],
        ["barrel", Vector3(-16.2, 0, 16.2)], ["crate", Vector3(12.2, 0, 16.2)],
    ],
    # 双环旅馆（2026-12-04 换图）：庭院四角 / 东西外廊 / 大堂南墙 / 前场南缘。
    "motel": [
        ["crate", Vector3(-7.2, 0, -4.2)], ["carton", Vector3(-6.3, 0, -4.5)],
        ["barrel", Vector3(7.2, 0, 4.2)], ["crate", Vector3(6.3, 0, 4.5)],
        ["carton", Vector3(-17.2, 0, 8.0)], ["barrel", Vector3(17.2, 0, -8.0)],
        ["crate", Vector3(-4.5, 0, 12.2)], ["carton", Vector3(5.0, 0, 12.2)],
        ["barrel", Vector3(-12.0, 0, 20.2)], ["crate", Vector3(12.0, 0, 20.2)],
    ],
    "freight": [
        ["crate", Vector3(-6.4, 0, 6.4)], ["carton", Vector3(-5.6, 0, 5.7)],
        ["barrel", Vector3(6.4, 0, -6.4)], ["crate", Vector3(5.6, 0, -5.7)],
        ["carton", Vector3(0.6, 0, 12.4)], ["barrel", Vector3(-0.6, 0, -12.4)],
        ["crate", Vector3(12.6, 0, -8.4)], ["carton", Vector3(11.8, 0, -7.7)],
        ["barrel", Vector3(-12.6, 0, 8.4)], ["crate", Vector3(-11.8, 0, 7.7)],
    ],
}


## 在竞技场上摆一圈可破坏散件。返回摆成数量（全失败不致命，图照常可用）。
static func place(parent: Node3D, map_id: String) -> int:
    var placed := 0
    for row: Array in SPOTS.get(map_id, []):
        var entry: Dictionary = ENTRIES.get(String(row[0]), {})
        if entry.is_empty():
            continue
        var prop := BreakableProp.create(parent, entry, row[1])
        if prop != null:
            placed += 1
    return placed
