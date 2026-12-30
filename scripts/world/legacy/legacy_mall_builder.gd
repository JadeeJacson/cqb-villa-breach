extends "res://scripts/world/mall_builder.gd"
## 经典地图 · 老商场（2026-10-25 三新图转正后，商场槽位 = 商场重制，老商场进「经典地图」入口）。
## 只覆写清剿行的名字（正位合成行现在带 op_label「证物撤离」，那说的是重制图）。
##
## 入口选点要显式转发一层：main.gd 用 has_method 查入口 API，而 has_method 在
## **子类脚本**上看不见继承来的静态方法（实测当场掉到 map.PLAYER_ENTRY 兜底报错）。

static func get_player_entry() -> Vector3:
    return super.get_player_entry()

static func get_buddy_entry() -> Vector3:
    return super.get_buddy_entry()

static func configure_scenario(row: Dictionary, _root: Node3D) -> Dictionary:
    if int(row.get("op", 0)) == 0:
        row["name"] = "商场 · 清剿"
        row["op_name"] = "清剿"
    return row
