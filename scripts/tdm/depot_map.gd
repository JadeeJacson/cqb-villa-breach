extends Node3D
## TDM 竞技场「北仓」：北仓重置生产线原图零改动复用。
## production_builder.initialize = 蓝图几何 + Art 贴图 dress + 光照 + 门 + 导航烘焙，
## 全套「北仓水平」视觉由生产线原图保证；本文件只加 TDM 出生池/航路/观战位。
## 蓝图（data/levels/depot_reset.json）：装卸前场 z10..24（南）、北消防通道 z-20..-14、
## 库房中段收货/出货/打包/退货/储存五进深，48×44m。

const Builder = preload("res://scripts/world/depot_reset/production_builder.gd")
const TdmMaps = preload("res://scripts/tdm/tdm_maps.gd")

## 出生带：蓝=装卸前场南带，橙=北消防通道。区域网格采样 + 导航吸附（见 tdm_maps）。
const SPAWN_ZONES := [
    {"x0": -18.0, "x1": 16.0, "z0": 17.0, "z1": 21.0},
    {"x0": -16.0, "x1": 16.0, "z0": -18.0, "z1": -15.0},
]
## 三条南北通廊（蓝队北上；橙队同走廊反向）：
## 西线穿收货/打包/储存；中线穿收发货接缝/退货/储存；东线穿出货/员工内廊折回储存北口。
const LANES: Array = [
    [Vector3(-12, 0, 19), Vector3(-12, 0, 7), Vector3(-10, 0, 0), Vector3(-10, 0, -7), Vector3(-10, 0, -16)],
    [Vector3(0, 0, 19), Vector3(2, 0, 6), Vector3(4, 0, 0), Vector3(2, 0, -7), Vector3(2, 0, -16)],
    [Vector3(10, 0, 19), Vector3(7, 0, 6), Vector3(11.6, 0, 2), Vector3(11.6, 0, -6), Vector3(8, 0, -16)],
]

var nav: NavigationRegion3D


func initialize() -> Dictionary:
    var result: Dictionary = await Builder.initialize(self)
    if not bool(result.get("ok", false)):
        return {"ready": false, "reason": str(result.get("error", "depot_build_failed"))}
    nav = get_meta("nav_region") as NavigationRegion3D
    if nav == null:
        return {"ready": false, "reason": "depot_nav_region_missing"}
    # 构建器把特效根挂在图内；回挂 match 根，match._exit_tree 的清理钩子才认得。
    preload("res://scripts/tdm/tdm_breakables.gd").place(self, "depot")
    Effects.level_root = get_parent()
    return {"ready": true, "reason": ""}


func spawn_points(team: int) -> Array[Vector3]:
    return TdmMaps.sample_zone(nav, SPAWN_ZONES[team if team >= 0 and team < SPAWN_ZONES.size() else 0])


func route_points(team: int, lane: int) -> Array[Vector3]:
    var pts: Array = LANES[clampi(lane, 0, LANES.size() - 1)]
    return TdmMaps.snap_route(nav, pts, team != 0)


## 硬点轮换位（P1）：前场 / 打包区 / 出货区——取生产线锚点附近的可立足面。
func hardpoint_points() -> Array[Vector3]:
    return [Vector3(0, 0, 18), Vector3(-7, 0, -1.5), Vector3(2, 0, 5.5)]


func overview_transform() -> Transform3D:
    return Transform3D(Basis.IDENTITY, Vector3(0, 42, 27)).looking_at(Vector3(0, 0, -4), Vector3.UP)
