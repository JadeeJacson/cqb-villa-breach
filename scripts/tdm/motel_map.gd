extends Node3D
## TDM 竞技场「夜栖旅舍」：motel_builder 生产线原图零改动复用
## （该构建器自述「只有几何与布点，没有一条游戏规则」——正是竞技场要的）。
## build() = 夜空环境 + 两层主楼 + 附楼 + 院落道具 + 门 + 灯 + 掩体点；本文件只加
## TDM 出生池/航路/观战位与导航烘焙。院落围栏内 31×29m，客房门全朝院（贴脸 CQB）。

const MotelBuilder = preload("res://scripts/world/motel_builder.gd")
const NavigationReady = preload("res://scripts/world/legacy_navigation_ready.gd")
const TdmMaps = preload("res://scripts/tdm/tdm_maps.gd")

## 出生带：蓝=院落西南（附楼前），橙=院落东北（车位/前廊东头）。
## 院落比北仓小，采样加密到 2.5m（4m 网格只筛出 4~5 个可立点，不够 8）。
const SPAWN_ZONES := [
    {"x0": -17.0, "x1": -5.0, "z0": 2.0, "z1": 8.0},
    {"x0": 0.0, "x1": 10.0, "z0": -9.0, "z1": -3.0},
]
## 三条院内走廊（蓝队东北上；橙队同走廊反向）：
## 西线沿西围栏北上转前廊西头；中线穿草坪矮树丛（唯一低姿掩体）；东线穿车位带侧翼。
const LANES: Array = [
    [Vector3(-14, 0, 6), Vector3(-16, 0, 0), Vector3(-15, 0, -6), Vector3(-12, 0, -9.5)],
    [Vector3(-10, 0, 5), Vector3(-6, 0, -1), Vector3(-2, 0, -5), Vector3(-1, 0, -9)],
    [Vector3(-8, 0, 6), Vector3(-3, 0, 2), Vector3(3, 0, -2), Vector3(6, 0, -6)],
]

var nav: NavigationRegion3D


func initialize() -> Dictionary:
    MotelBuilder.build(self)
    nav = get_meta("nav_region") as NavigationRegion3D
    if nav == null:
        return {"ready": false, "reason": "motel_nav_region_missing"}
    # 与主线同款：几何全落完再异步烘焙，调用方 await bake_finished 串行化
    # （解析线程与主线程加子节点的竞态教训见 level_builder.bake_nav 注释）。
    MotelBuilder.bake_nav(self)
    await nav.bake_finished
    var query: Dictionary = await NavigationReady.wait_queryable(nav, 8000)
    if not bool(query.get("ready", false)):
        return {"ready": false, "reason": "motel_nav_timeout"}
    preload("res://scripts/tdm/tdm_breakables.gd").place(self, "motel")
    Effects.level_root = get_parent()
    return {"ready": true, "reason": ""}


func spawn_points(team: int) -> Array[Vector3]:
    return TdmMaps.sample_zone(nav, SPAWN_ZONES[team if team >= 0 and team < SPAWN_ZONES.size() else 0],
        2.5, 0.4, 2.2)


func route_points(team: int, lane: int) -> Array[Vector3]:
    var pts: Array = LANES[clampi(lane, 0, LANES.size() - 1)]
    return TdmMaps.snap_route(nav, pts, team != 0)


## 硬点轮换位（P1）：院心 / 西围栏带 / 东南开院（躲开花槽与售货机实体）。
func hardpoint_points() -> Array[Vector3]:
    return [Vector3(-3, 0, -2), Vector3(-14, 0, -4), Vector3(2, 0, -1)]


func overview_transform() -> Transform3D:
    return Transform3D(Basis.IDENTITY, Vector3(-4, 26, 15)).looking_at(Vector3(-4, 0, -5), Vector3.UP)
