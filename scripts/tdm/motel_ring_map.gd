extends Node3D
## TDM 竞技场「双环旅馆」：主线正位新图（motel_ring 生产线）零改动复用。
## 2026-12-04 制作人指令：5v5 旅馆槽位从老「夜栖旅舍」（motel_builder）换成新图。
## mission_builder.initialize = 蓝图几何 + 全家具 + 门 + 灯光 + 导航烘焙 + 锚点体检；
## 本文件只加 TDM 出生池/航路/观战位（契约见 tdm_maps.gd），不碰主线任务规则。
## 老图适配器原样保留在 motel_map.gd（可单文件回退；经典地图入口走主线 legacy 构建器）。
## 布局（data/levels/motel_ring/motel.level.json）：36.8×30.8m 双环围合，
## 内环客房 + 外廊 + 中央庭院（-8..8, -5..5）+ 南侧前场（z15.4..21）+ 双楼梯上 2F。

const Builder = preload("res://scripts/motel_ring/mission_builder.gd")
const TdmMaps = preload("res://scripts/tdm/tdm_maps.gd")

## 出生带：蓝=南侧前场西段（玩家入口一侧），橙=北侧外廊（后巷一侧）。
## 两带相距 ≥28m，跨队出生池分离由构造保证；外廊净宽约 1.65m（导航半径 0.375），
## 采样加密到 1.2m、两行落在廊道中段，避开两侧墙脚。
const SPAWN_ZONES := [
    {"x0": -17.0, "x1": -2.0, "z0": 16.0, "z1": 20.0},
    {"x0": -16.0, "x1": 16.0, "z0": -14.8, "z1": -13.6},
]
## 三条南北走廊（蓝队自前场北上；橙队同走廊反向）：
## 西线沿外廊西段穿西楼梯间进内环西廊到庭院；中线穿大堂/内环南廊直抵北外廊；
## 东线沿外廊东段北上。逐点导航吸附 + 逐段可达由 tdm_maps 契约检查；
## 门不进导航烘焙（层4），关着的门不切断航路（与既有 TDM 口径一致）。
const LANES: Array = [
    [Vector3(-12, 0, 18), Vector3(-17.2, 0, 12), Vector3(-17.2, 0, 0), Vector3(-9.2, 0, 0), Vector3(-4, 0, -3)],
    [Vector3(-2, 0, 18), Vector3(-2, 0, 11), Vector3(0, 0, 6.2), Vector3(0, 0, 0), Vector3(0, 0, -6.2), Vector3(0, 0, -14.2)],
    [Vector3(12, 0, 18), Vector3(17.2, 0, 12), Vector3(17.2, 0, 0), Vector3(17.2, 0, -12), Vector3(8, 0, -14.2)],
]

## 个人战（FFA）出生池（2026-12-05 制作人口径）：十人不再从两端边缘带开局，
## 而是散布进「中央庭院 + 一层客房 + 大堂 + 东休息厅」核心区。坐标取自关卡蓝图
## 房间边界（data/levels/motel_ring/motel.level.json，bounds=[x0,x1,z0,z1]），
## 每边内缩约 1.1m 避开墙体与门框；采样后再过「能否沿导航走到庭院」连通性关，
## 防止把人生成在被家具封死的孤格里。只用 1F（导航主战场在首层，2F 留给战术机动）。
const FFA_SPAWN_ZONES := [
    {"id": "court", "x0": -6.9, "x1": 6.9, "z0": -3.9, "z1": 3.9},
    {"id": "lobby", "x0": -4.9, "x1": 1.3, "z0": 8.5, "z1": 11.9},
    {"id": "lounge_e", "x0": 11.5, "x1": 14.9, "z0": -1.4, "z1": 1.4},
    {"id": "f1.n1", "x0": -9.3, "x1": -6.3, "z0": -9.7, "z1": -8.5},
    {"id": "f1.n2", "x0": -4.1, "x1": -1.1, "z0": -9.7, "z1": -8.5},
    {"id": "f1.n3", "x0": 3.5, "x1": 6.1, "z0": -9.7, "z1": -8.5},
    {"id": "f1.w1", "x0": -12.7, "x1": -11.5, "z0": 2.5, "z1": 6.3},
    {"id": "f1.e1", "x0": 11.5, "x1": 12.7, "z0": -6.3, "z1": -3.6},
    {"id": "f1.e2", "x0": 11.5, "x1": 12.7, "z0": 3.6, "z1": 6.3},
]
## 连通性锚点＝中央庭院硬点位：每个候选都必须能沿导航走到这里。
const FFA_ANCHOR := Vector3(-3.2, 0, 0)

var nav: NavigationRegion3D
var _ffa_pool: Array[Vector3] = []


func initialize() -> Dictionary:
    var result: Dictionary = await Builder.initialize(self)
    if not bool(result.get("ok", false)):
        return {"ready": false, "reason": str(result.get("error", "motel_ring_build_failed"))}
    # motel_ring 建造器把导航节点放在状态字典（root meta "motel_mission"），
    # 与 depot 的顶层 meta 口径不同；这里按它自己的契约取。
    var state: Dictionary = Builder.state(self)
    nav = state.get("nav_region") as NavigationRegion3D
    if nav == null:
        return {"ready": false, "reason": "motel_ring_nav_region_missing"}
    # 构建器把特效根挂在图内；回挂 match 根，match._exit_tree 的清理钩子才认得。
    preload("res://scripts/tdm/tdm_breakables.gd").place(self, "motel")
    Effects.level_root = get_parent()
    return {"ready": true, "reason": ""}


func spawn_points(team: int) -> Array[Vector3]:
    return TdmMaps.sample_zone(nav, SPAWN_ZONES[team if team >= 0 and team < SPAWN_ZONES.size() else 0],
        1.2, 0.4, 2.2)


## 个人战出生池（契约：match.choose_spawn 在 ffa 下改取这里）。九个核心区别名采样
## → 逐点验「能沿导航走到中央庭院」，走不到的（被家具封死的孤格）丢掉；跨区再做
## 2.0m 去重，保证十个参战者既有得挑、又不会挤在同一间房。结果缓存（图不变则池不变）。
func ffa_spawn_points() -> Array[Vector3]:
    if not _ffa_pool.is_empty():
        return _ffa_pool
    var out: Array[Vector3] = []
    if nav == null or nav.get_navigation_map() == RID():
        return out
    var rid: RID = nav.get_navigation_map()
    for zone: Dictionary in FFA_SPAWN_ZONES:
        for point: Vector3 in TdmMaps.sample_zone(nav, zone, 1.1, 0.4, 1.6):
            var path := NavigationServer3D.map_get_path(rid, point, FFA_ANCHOR, true)
            if path.size() < 2 or path[-1].distance_to(FFA_ANCHOR) > 1.2:
                continue
            var clear := true
            for kept: Vector3 in out:
                if kept.distance_to(point) < 2.0:
                    clear = false
                    break
            if clear:
                out.append(point)
    _ffa_pool = out
    return out


func route_points(team: int, lane: int) -> Array[Vector3]:
    var pts: Array = LANES[clampi(lane, 0, LANES.size() - 1)]
    return TdmMaps.snap_route(nav, pts, team != 0)


## 硬点轮换位（P1）：中央庭院 / 大堂 / 东休息厅——取主线已体检锚点同坐标。
func hardpoint_points() -> Array[Vector3]:
    return [Vector3(-3.2, 0, 0), Vector3(-5.475, 0, 7.9), Vector3(10.9, 0, -1.975)]


func overview_transform() -> Transform3D:
    return Transform3D(Basis.IDENTITY, Vector3(0, 34, 26)).looking_at(Vector3(0, 0, 0), Vector3.UP)
