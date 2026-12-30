extends RefCounted
## TDM 地图工厂：map_id → 竞技场节点。每个地图节点的鸭子接口（match.gd 消费）：
##   initialize() -> Dictionary        # {ready: bool, reason: String}
##   spawn_points(team: int) -> Array[Vector3]    # 出生候选池（≥8）
##   route_points(team: int, lane: int) -> Array[Vector3]  # 3 条航路/队
##   overview_transform() -> Transform3D          # 观战相机位
##   nav: NavigationRegion3D
## 地图实现：cargo（运输船，原创）/ depot（北仓重置生产线原图复用）/
## motel（双环旅馆 motel_ring 生产线原图复用，2026-12-04 换图；老夜栖旅舍适配器
## 保留在 motel_map.gd 供回退）/ freight（原创港区堆场，含双包点与破坏切片）。
## 复用图只加出生池/航路，几何/贴图/光照/导航零改动。
## catalog() 是设置面板与文案的唯一真值；display_name 同源。

const CargoMap = preload("res://scripts/tdm/cargo_map.gd")
const DepotMap = preload("res://scripts/tdm/depot_map.gd")
const MotelRingMap = preload("res://scripts/tdm/motel_ring_map.gd")
const FreightMap = preload("res://scripts/tdm/freight_map.gd")


static func catalog() -> Array:
    return [
        {"id": "cargo", "name": "运输船", "blurb": "原创近海支线货轮「MERIDIAN / 07」· 甲板集装箱丛林 · 快节奏"},
        {"id": "depot", "name": "北仓", "blurb": "北仓货运站生产线原图 · 库房大院 · 中距交火"},
        {"id": "motel", "name": "双环旅馆", "blurb": "双环围合旅馆生产线原图 · 客房回廊+中央庭院 · 两层贴脸 CQB"},
        {"id": "freight", "name": "货运中转场", "blurb": "原创港区堆场「PORT / 12」· 黄昏门机廊柱 · 宽走廊滑铲线 · 普通爆破双包点同图"},
    ]


static func display_name(map_id: String) -> String:
    for row in catalog():
        if String(row.id) == map_id:
            return String(row.name)
    return map_id


static func build(map_id: String) -> Node3D:
    match map_id:
        "depot":
            return DepotMap.new()
        "motel":
            return MotelRingMap.new()
        "freight":
            return FreightMap.new()
        _:
            return CargoMap.new()


## 出生池采样（depot/motel 共用）：在区域矩形上按 step 打网格，
## 每个候选吸附到导航面，贴不上（≥snap_max，被家具/墙体占住）就丢弃。
## 返回吸附后的点——确定性给定同一张建好的图，测试的「出生点贴导航」契约
## （≤0.3）由构造保证。min_sep 去重防出生叠罗汉。
## zone 里可以带 "y"（楼层标高，默认 0）：二楼出生带就靠它 —— 贴不上该层的导航时
## 吸附点会掉回一楼，垂直距离 3.3m 远超 snap_max，于是整条带自动作废，不会把人
## 生成进墙体里。
static func sample_zone(nav: NavigationRegion3D, zone: Dictionary, step := 4.0,
        snap_max := 0.4, min_sep := 2.5) -> Array[Vector3]:
    var out: Array[Vector3] = []
    if nav == null or nav.get_navigation_map() == RID():
        return out
    var rid := nav.get_navigation_map()
    var y := float(zone.get("y", 0.0))
    var x := float(zone.x0)
    while x <= float(zone.x1) + 0.01:
        var z := float(zone.z0)
        while z <= float(zone.z1) + 0.01:
            var want := Vector3(x, y, z)
            var snapped := NavigationServer3D.map_get_closest_point(rid, want)
            if snapped.distance_to(want) <= snap_max:
                var clear := true
                for existing: Vector3 in out:
                    if existing.distance_to(snapped) < min_sep:
                        clear = false
                        break
                if clear:
                    out.append(snapped)
            z += step
        x += step
    return out


## 航路吸附：每点吸到导航面（契约检查按吸附后算可达），队 1 反向复用同一条走廊。
static func snap_route(nav: NavigationRegion3D, points: Array, reverse := false) -> Array[Vector3]:
    var out: Array[Vector3] = []
    if nav == null or nav.get_navigation_map() == RID():
        return out
    var rid := nav.get_navigation_map()
    for p: Vector3 in points:
        out.append(NavigationServer3D.map_get_closest_point(rid, p))
    if reverse:
        out.reverse()
    return out
