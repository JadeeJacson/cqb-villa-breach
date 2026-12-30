class_name SiteLevel
extends Node3D
## site 关卡装配器：把一个 site 数据目录（<map_key>.level/geometry/props.json）建成完整场景：
## 几何（site_level_builder）+ 门（site_level_doors，走 CQB 的 Door）+ 摆件（site_level_props，
## 走摆件库 PropCatalog）+ 导航区。只读数据契约，不 import 生成器内部（见 procedural-city
## docs/WORKFLOW.md 第 3 节）。
##
## 导航的做法（本仓库的新切片口径，与 LevelSampleBuilder 一致）：
##   - NavigationRegion3D 在赋 mesh / 进地图之前先 configure_navigation_region（仅本区同步迭代）；
##   - agent / cell 参数逐字取 level.json 的 profile（生成端导航自检用的就是同一套数）；
##   - 只解析碰撞层 1 的静态体；结构与摆件挂在导航区下参与烘焙，门挂在本节点直下、不进烘焙
##     （与 LevelBuilder 同例：关着的门不堵导航）。
## build() 只做同步构建；烘焙单独 bake_nav() + await wait_nav_ready()，与 LevelBuilder 的
## build / bake_nav 分工一致 —— 调用方必须在刷怪 / 路径查询前等导航就绪。
## 本装配器不接默认入口、不刷怪、不动存档；任务接线是后续切片的事。
##
## 连通性契约靠 NavigationLink3D 兜底：level.json 的每个 portal 与 geometry 的每段楼梯
## 都生成一条双向链接。原因（2026-11-03 实测）：运行时烘焙在 1.0~1.2m 门洞处的
## 多边形链接是临界状态——几何汤任何改动都可能让某处门槛的链接翻转（电视台楼梯
## 改梯道后，o_stair2 链接断开、整个 2F 与楼梯间骨架脱钩，烘焙自检却全绿）。
## 数据里声明的连通（portals / stairs）本就是契约，用链接显式兑现，不赌烘焙运气；
## 开阔区域的移动仍走烘焙网格。

const ScanProfile := preload("res://scripts/world/materials/site_scan_profile.gd")
const FoldedCurtain := preload("res://scripts/world/materials/folded_curtain_visual.gd")
const SampleBuilder = preload("res://scripts/world/level_sample_builder.gd")

var level_data: Dictionary = {}
var geometry_data: Dictionary = {}
var props_data: Dictionary = {}
var nav_region: NavigationRegion3D = null
var builder: SiteLevelBuilder = null
var props_builder: SiteLevelProps = null
var doors_builder: SiteLevelDoors = null
var summary: Dictionary = {}

## map_dir 形如 res://data/levels/tv_station（目录内含 <map_key>.level.json 等四件数据）。
## 调用时本节点应已进树（导航地图的 cell 对齐需要 World3D）。返回 summary（含 ok 标志）。
func build(map_dir: String) -> Dictionary:
    summary = {"ok": false}
    var dir := map_dir.trim_suffix("/")
    var level_name := _find_file(dir, ".level.json")
    if level_name.is_empty():
        push_error("SiteLevel: %s 下找不到 *.level.json" % dir)
        return summary
    var map_key := level_name.trim_suffix(".level.json")
    level_data = _read_json(dir + "/" + level_name)
    geometry_data = _read_json(dir + "/" + map_key + ".geometry.json")
    props_data = _read_json(dir + "/" + map_key + ".props.json")
    if level_data.is_empty() or geometry_data.is_empty() or props_data.is_empty():
        push_error("SiteLevel: %s 数据不完整" % dir)
        return summary

    var profile: Dictionary = level_data.get("profile", {})
    nav_region = NavigationRegion3D.new()
    nav_region.name = "NavRegion"
    var mesh := NavigationMesh.new()
    mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
    mesh.geometry_collision_mask = 1
    mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
    mesh.cell_size = float(profile.get("cell_size", 0.1))
    mesh.cell_height = float(profile.get("cell_height", 0.05))
    mesh.agent_radius = float(profile.get("nav_radius", 0.375))
    mesh.agent_height = float(profile.get("nav_height", 1.8))
    mesh.agent_max_climb = float(profile.get("max_climb", 0.25))
    mesh.agent_max_slope = float(profile.get("max_slope", 40.0))
    # 赋 mesh / 进地图之前配置（LevelSampleBuilder 的新切片边界，不许事后改开关伪装修复）
    SampleBuilder.configure_navigation_region(nav_region)
    nav_region.navigation_mesh = mesh

    builder = SiteLevelBuilder.new()
    builder.name = "Geometry"
    # P2 精品化：建筑面程序化 PBR 材质（噪点反照率/粗糙度），打破纯色白盒塑料感。
    # 色调沿用原配色口径，只补表面颗粒；glass 仍走 builder 默认透明材质。
    var scanned: bool = ScanProfile.enabled(map_key)
    builder.materials = ScanProfile.building_set() if scanned else SiteMaterials.building_set()
    nav_region.add_child(builder)
    props_builder = SiteLevelProps.new()
    props_builder.name = "Props"
    if scanned:
        props_builder.materials = ScanProfile.prop_set(PropMaterials.default())
    nav_region.add_child(props_builder)
    add_child(nav_region)
    set_meta("nav_region", nav_region)
    if is_inside_tree():
        var map := get_world_3d().navigation_map
        NavigationServer3D.map_set_cell_size(map, mesh.cell_size)
        NavigationServer3D.map_set_cell_height(map, mesh.cell_height)

    doors_builder = SiteLevelDoors.new()
    doors_builder.name = "Doors"
    add_child(doors_builder)

    var geo_counts := builder.build(geometry_data)
    var prop_counts := props_builder.build(props_data)
    var curtain_stats: Dictionary = {}
    if scanned:
        curtain_stats = FoldedCurtain.install(props_builder.by_id,props_data.get("props",[]),geometry_data)
    var door_counts := doors_builder.build(geometry_data.get("doors", []))
    var link_count := _build_nav_links()
    summary = {
        "ok": true, "map_key": map_key,
        "floors": level_data.get("floors", []).size(),
        "rooms": level_data.get("rooms", []).size(),
        "walls": geo_counts.walls, "slabs": geo_counts.slabs,
        "windows": geo_counts.windows, "stairs": geo_counts.stairs,
        "doors": door_counts.doors, "locked_doors": door_counts.locked,
        "props": prop_counts.total, "props_failed": prop_counts.failed,
        "nav_links": link_count,
    }
    if not curtain_stats.is_empty():
        summary.folded_curtains = curtain_stats
    return summary


## 数据声明的每条连通都兑现为一条 NavigationLink3D（见文件头「连通性契约」）。
## portal 的 start/end 本就在门洞两侧 0.6m，直接用作链接端点；楼梯端点取梯道
## 两端内缩 0.3m 的中点（落在梯面网格上）。链接挂在本节点下（不进烘焙）。
func _build_nav_links() -> int:
    var holder := Node3D.new()
    holder.name = "NavLinks"
    add_child(holder)
    var count := 0
    for p in level_data.get("portals", []):
        var l := NavigationLink3D.new()
        l.name = "link_" + str(p.get("id", count))
        l.start_position = Vector3(p.start[0], p.start[1], p.start[2])
        l.end_position = Vector3(p.end[0], p.end[1], p.end[2])
        l.bidirectional = bool(p.get("bidirectional", true))
        holder.add_child(l)
        count += 1
    for s in geometry_data.get("stairs", []):
        var run: Array = s.get("run", [])
        if run.size() != 4:
            continue
        var cx := (float(run[0]) + float(run[1])) * 0.5
        var cz := (float(run[2]) + float(run[3])) * 0.5
        var low := Vector3(cx, float(s.get("y0", 0.0)), cz)
        var high := Vector3(cx, float(s.get("y1", 0.0)), cz)
        match str(s.get("ascend", "-z")):
            "-z":
                low.z = float(run[3]) - 0.3
                high.z = float(run[2]) + 0.3
            "+z":
                low.z = float(run[2]) + 0.3
                high.z = float(run[3]) - 0.3
            "-x":
                low.x = float(run[1]) - 0.3
                high.x = float(run[0]) + 0.3
            "+x":
                low.x = float(run[0]) + 0.3
                high.x = float(run[1]) - 0.3
        var l := NavigationLink3D.new()
        l.name = "link_" + str(s.get("id", count))
        l.start_position = low
        l.end_position = high
        l.bidirectional = true
        holder.add_child(l)
        count += 1
    return count


## 启动异步烘焙（on_thread=true）。调用方随后必须 await wait_nav_ready() 再做路径查询。
func bake_nav() -> void:
    if nav_region == null:
        return
    nav_region.set_meta("nav_iter0", NavigationServer3D.map_get_iteration_id(get_world_3d().navigation_map))
    nav_region.bake_navigation_mesh(true)


## 等导航地图把烘焙结果同步进去（区域登记与地图迭代不在同一帧完成，就绪后再稳几帧）。
## 超时返回 false 并记错，不把「没等到」当通过。
##
## 2026-11-11 收紧：只检查「资源层有多边形」不足以保证路径查询可用。正式 main.tscn
## 开局（--fixed-fps 60 + 大装配负载）实测：region 已 791 多边形、map active、迭代 +1，
## 但 server graph 尚未提交，map_get_closest_point_owner 返回 RID(0)、最近点塌到原点，
## 于是所有 fit_error 报 wrong_nav_owner、建图失败。独立冒烟场景负载小，靠 settle 帧
## 侥幸同步完成——这是时序竞态不是地图缺陷。此处复用仓库既有判据
## LevelSampleBuilder.navigation_status().queryable（证明本 region 拥有查询所有权），
## 不再赌帧数；与 classroom 走 Nav.bake() 的口径一致。
func wait_nav_ready(max_frames := 3600, settle_frames := 4) -> bool:
    if nav_region == null:
        return false
    var map := get_world_3d().navigation_map
    var iter0: int = nav_region.get_meta("nav_iter0", 0)
    for i in max_frames:
        await get_tree().physics_frame
        if nav_region.is_baking():
            continue
        if NavigationServer3D.map_get_iteration_id(map) > iter0 \
                and not NavigationServer3D.map_get_regions(map).is_empty() \
                and nav_region.navigation_mesh.get_polygon_count() > 0:
            # bake_finished 排队的 region setter 要先到达 server 再强制地图，
            # 过早 force 会把旧的空图提交进去（LegacyNavigationReady 的既有教训）。
            NavigationServer3D.map_force_update(map)
            var st: Dictionary = SampleBuilder.navigation_status(nav_region)
            if not bool(st.get("queryable", false)):
                continue
            for j in settle_frames:
                await get_tree().physics_frame
            return true
    push_error("SiteLevel: 导航烘焙 %d 帧内未就绪（或 region 查询所有权未提交）" % max_frames)
    return false


## 导航路径（端点先吸附到导航面，锚点 y 是地面标高而导航面略高，直接查会得到空路径）。
func nav_path(from: Vector3, to: Vector3) -> PackedVector3Array:
    var map := get_world_3d().navigation_map
    var a := NavigationServer3D.map_get_closest_point(map, from)
    var b := NavigationServer3D.map_get_closest_point(map, to)
    return NavigationServer3D.map_get_path(map, a, b, true)


## 路径是否真正到达目标：终点与目标的水平距离 ≤ tol 且同层（标高差 ≤ max_vertical）。
## 锚点 y 是楼面标高、导航面至多高出一个台阶量级，标高差跨层即 ≥3.4，
## 只看水平距离会把「正下方那层」误判为到达（实测踩过），故加标高闸。
static func reaches(p: PackedVector3Array, to: Vector3, tol := 0.6, max_vertical := 1.2) -> bool:
    if p.size() < 2:
        return false
    var e := p[p.size() - 1]
    return Vector2(e.x - to.x, e.z - to.z).length() <= tol and absf(e.y - to.y) <= max_vertical


func _find_file(dir: String, suffix: String) -> String:
    var da := DirAccess.open(dir)
    if da == null:
        return ""
    for f in da.get_files():
        if f.ends_with(suffix):
            return f
    return ""


func _read_json(path: String) -> Dictionary:
    if not FileAccess.file_exists(path):
        push_error("SiteLevel: 缺文件 %s" % path)
        return {}
    var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
    if not parsed is Dictionary:
        push_error("SiteLevel: %s 不是 JSON 对象" % path)
        return {}
    return parsed
