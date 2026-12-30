extends "res://scripts/world/depot_builder.gd"
## 经典地图 · 老北仓（2026-10-25 三新图转正后，北仓槽位 = 北仓重置，老北仓进「经典地图」入口）。
## 只覆写清剿行的名字：正位合成行现在带 op_label「封存行动」，那说的是重置图，
## 老北仓的清剿/解救/守点还是老口径（解救与守点两行仍在 scenarios.ROWS 里，逐字没动）。

static func configure_scenario(row: Dictionary, _root: Node3D) -> Dictionary:
    if int(row.get("op", 0)) == 0:
        row["name"] = "北仓 · 清剿"
        row["op_name"] = "清剿"
    return row
