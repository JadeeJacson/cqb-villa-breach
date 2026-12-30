extends "res://scripts/world/motel_builder.gd"
## 经典地图 · 老夜栖旅舍（2026-10-25 三新图转正后，老图统一收进「经典地图」入口）。
## 只覆写玩法行的文案与分数线（回到老任务表口径），几何/布点/机制全部继承 motel_builder。
## objective_director 检测到 configure_scenario 就会拿这份行覆写正位的合成行
## （正位 2 号槽现在是双环旅馆，合成行的名字/分数线对老图不适用）。

static func configure_scenario(row: Dictionary, _root: Node3D) -> Dictionary:
    row["name"] = "夜栖旅舍 · 清剿"
    row["op_name"] = "清剿"
    row["brief_head"] = "夜间行动 · 肃清公路旅舍两层客房与附楼，旅客可能还锁在房里"
    row["span_note"] = "主楼 21m 两层带外廊 + 三间附楼 + 24×15m 院子与后巷"
    # 老任务表（转正前）的口径：446.6m / 别墅当天重测 388.2m → 170/230/300 × 1.15
    row["par"] = [196.0, 265.0, 345.0]
    return row
