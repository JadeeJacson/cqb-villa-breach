extends RefCounted
## 楼层表 —— 「同不同层」这件事的唯一出处。
##
## 由来：2026-10-13 接手复查时，全工程有 6 处各自用 `|dy| < 某阈值` 判同层
## （目击 2.2 / 守点 1.8 / 警报 2.2 / 门口预瞄 2.2 / 增援落点没有 / 人质牵引没有），
## 四个阈值互不相同，且都答不了「这人在几楼」。本表把每张图的可行走面标高钉死，
## 上层一律问 `same_floor()`，不再各自比高差。
##
## 数据来历：tests/probe_floorplan.gd 导出的楼板顶面标高实测（2026-10-13）：
##   别墅 -2.6 / 0.0 / 3.2 / 6.2（阁楼）；北仓 -2.2（地下）/ 0.0；
##   旅舍 0.0 / 3.2；商场 -3.2 / 0.0 / 4.2 / 8.4（2026-10-13 四层重构）。
## 商场边界取相邻楼板中点；别墅/北仓/旅舍保留既有过渡阈值。边界只服务
## 「站在不同楼板上的两个点算不算同层」这个问题。输入应是角色脚点/门铰链脚点，
## 不是眼睛或抬高的洞口中心；楼梯过渡位置按区间归层。
##
## 不注册 class_name：与 missions.gd 同理由（headless 跑回归时全局类表可能没更新），
## 引用方一律 preload。未来重构先核对本表与 builder，不以菜单序号绑定几何。

const Missions = preload("res://scripts/world/missions.gd")

## 键是稳定地图身份，不是菜单序号。
const BANDS := {
    "villa": [   # 夜袭别墅：地下室 / 1F / 2F / 阁楼（第 6 批已修通）
        {"lo": -9.0, "hi": -1.4, "name": "B1 地下室"},
        {"lo": -1.4, "hi": 2.6, "name": "1F"},
        {"lo": 2.6, "hi": 4.6, "name": "2F"},
        {"lo": 4.6, "hi": 99.0, "name": "3F 阁楼"},
    ],
    "depot": [   # 北仓：地下通道 / 库房
        {"lo": -9.0, "hi": -1.2, "name": "B1 地下"},
        {"lo": -1.2, "hi": 99.0, "name": "1F"},
    ],
    "motel": [   # 夜栖旅舍：1F 客房 / 2F 客房
        {"lo": -9.0, "hi": 2.6, "name": "1F"},
        {"lo": 2.6, "hi": 99.0, "name": "2F"},
    ],
    "mall": [   # 商场：B1 停车场 / 1F 卖场 / 2F 商铺 / 3F 交易层
        {"lo": -9.0, "hi": -1.6, "name": "B1 停车场"},
        {"lo": -1.6, "hi": 2.1, "name": "1F"},
        {"lo": 2.1, "hi": 6.3, "name": "2F"},
        {"lo": 6.3, "hi": 99.0, "name": "3F 交易层"},
    ],
}

## 没有表可查时（探针/未登记图）沿用的旧近似：高差 2.2m 内算同层。
const LEGACY_DY := 2.2


static func bands(map_id: int) -> Array:
    return BANDS.get(Missions.map_key(map_id), [])


## 这个 y 在第几层；没有这张图的表或 y 落在表外返回 -1。
static func floor_of(map_id: int, y: float) -> int:
    var bs: Array = bands(map_id)
    for i in bs.size():
        var b: Dictionary = bs[i]
        if y >= float(b["lo"]) and y < float(b["hi"]):
            return i
    return -1


static func floor_name(map_id: int, idx: int) -> String:
    var bs: Array = bands(map_id)
    if idx < 0 or idx >= bs.size():
        return "?"
    return String((bs[idx] as Dictionary)["name"])


## 两个点算不算同层。任一点问不出层号（没有表）时退回旧近似 |dy| < 2.2，
## 这样探针和没登记的图不会因为本表突然改变行为。
static func same_floor(map_id: int, a: Vector3, b: Vector3) -> bool:
    var fa := floor_of(map_id, a.y)
    var fb := floor_of(map_id, b.y)
    if fa < 0 or fb < 0:
        return absf(a.y - b.y) < LEGACY_DY
    return fa == fb
