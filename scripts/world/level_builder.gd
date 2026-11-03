class_name LevelBuilder
## 夜间别墅关卡构建器：全部几何/碰撞/光照/门/掩体点/敌人布点由代码生成。
## 静态体挂在 NavigationRegion3D 下参与 navmesh 烘焙（门除外，挂 Level 直下）。
##
## 坐标系：Y 上；X 东；Z 南。别墅主体 x[-9,9] z[-6,6]。
## 层高：一层地板面 y=0，二层 y=3.2，二层天花板 y=6.2，地下室地板面 y=-2.6。

const M_EXT := Color(0.60, 0.54, 0.46)        # 外墙暖灰
const M_INT := Color(0.83, 0.80, 0.74)        # 内墙米白
const M_WOOD := Color(0.48, 0.34, 0.22)       # 木
const M_WOOD_D := Color(0.30, 0.20, 0.13)     # 深木
const M_TILE := Color(0.55, 0.58, 0.60)       # 瓷砖
const M_ROOF := Color(0.21, 0.19, 0.18)       # 屋顶
const M_CONC := Color(0.40, 0.40, 0.42)       # 混凝土
const M_GRASS := Color(0.12, 0.17, 0.10)      # 夜草
const M_PATH := Color(0.29, 0.28, 0.27)        # 车道
const M_SOFA := Color(0.20, 0.28, 0.24)       # 墨绿沙发
const M_STONE := Color(0.35, 0.36, 0.37)      # 石材
const M_FENCE := Color(0.45, 0.43, 0.40)      # 围墙

## 房间灯的实时数量预算（不用 class_name 注册，headless 跑回归时全局类表可能没更新）
const LightBudget = preload("res://scripts/world/light_budget.gd")
## 房间图与遮挡剔除器同理：新脚本没进全局类表，只能 preload 引用
const Rooms = preload("res://scripts/world/rooms.gd")
const OcclusionCuller = preload("res://scripts/world/occlusion.gd")
## 家具规格表（体积/颜色/能不能当掩体都写在那儿，这里只写「哪件、摆哪儿」）
const Kit = preload("res://scripts/world/furniture_kit.gd")

# 敌人布点池（16 选 12）
## 玩家着陆点（前院大门外），敌人布点会避开这一圈
const PLAYER_ENTRY := Vector3(0, 0.15, 13.2)
## 队友 VIPER-2 的着陆点：也在前院，但偏东一米多，开局两人不会撞在同一个胶囊里
const BUDDY_ENTRY := Vector3(1.4, 0.15, 14.0)

const SPAWNS := [
    {"pos": Vector3(2, 0.1, 11), "patrol": [Vector3(2, 0.1, 11), Vector3(-1.5, 0.1, 8.2), Vector3(3, 0.1, 9.5)]},
    {"pos": Vector3(0.5, 0.1, 7.8), "patrol": [Vector3(0.5, 0.1, 7.8), Vector3(2.5, 0.1, 10.5)]},
    {"pos": Vector3(0, 0.1, 4.5), "patrol": [Vector3(0, 0.1, 4.5), Vector3(1.5, 0.1, 3.8), Vector3(-1.5, 0.1, 4.2)]},
    {"pos": Vector3(-6, 0.1, -2), "patrol": [Vector3(-6, 0.1, -2), Vector3(-4, 0.1, 2), Vector3(-7, 0.1, 3)]},
    {"pos": Vector3(7, 0.1, 3), "patrol": [Vector3(7, 0.1, 3), Vector3(7.5, 0.1, 0.5), Vector3(6, 0.1, 4.5)]},
    # 客厅中央这一格是本图唯一的反应小组（behavior="rush"）：玩家一进门，
    # 全屋只有他会主动压上来 —— 据守改造后要的就是"这栋楼里有一个人是机动兵力"。
    {"pos": Vector3(1, 0.1, -1), "patrol": [Vector3(1, 0.1, -1), Vector3(3, 0.1, 0.5), Vector3(0.5, 0.1, -3.5)], "behavior": "rush"},
    # 这一格原来在 (-4, 0.1, -9)：±0.6m 的抖动盒正好盖到**泳池北沿**（pool_rim 在 (-4.5,0.425,-10.5)，
    # 顶面约 0.93m）。旧世界里他是巡逻兵、开局就走开了，看不出问题；据守改造之后他站着不动，
    # 就整天骑在池沿上（实测落点 y=1.04、离最近导航面 1.15m，回归的可达性账当场报新坏）。
    # 往南挪 1.6m 到 patio 与池沿之间的空地上，巡逻线一个字没动。
    {"pos": Vector3(-4, 0.1, -7.4), "patrol": [Vector3(-4, 0.1, -7.4), Vector3(-0.5, 0.1, -10.5), Vector3(2, 0.1, -9.5)]},
    {"pos": Vector3(1, 3.3, 4.5), "patrol": [Vector3(1, 3.3, 4.5), Vector3(-1, 3.3, 4), Vector3(3.2, 3.3, 4.2)]},
    {"pos": Vector3(-5.5, 3.3, -1), "patrol": [Vector3(-5.5, 3.3, -1), Vector3(-7, 3.3, 1.5), Vector3(-4, 3.3, -3)]},
    {"pos": Vector3(3.8, 3.3, -1.5), "patrol": [Vector3(3.8, 3.3, -1.5), Vector3(4.6, 3.3, 0.5)]},
    {"pos": Vector3(7, 3.3, -2), "patrol": [Vector3(7, 3.3, -2), Vector3(4.5, 3.3, -3), Vector3(7.5, 3.3, 0.5)]},
    {"pos": Vector3(0, -2.5, -3), "patrol": [Vector3(0, -2.5, -3), Vector3(-4.5, -2.5, -2), Vector3(3.5, -2.5, 3)]},
    {"pos": Vector3(12.4, 0.1, 1.6), "patrol": [Vector3(12.4, 0.1, 1.6), Vector3(11, 0.1, 1), Vector3(11, 0.1, 4.5)]},
    {"pos": Vector3(11.5, 0.1, -10.5), "patrol": [Vector3(11.5, 0.1, -10.5), Vector3(9.8, 0.1, -12), Vector3(14.2, 0.1, -9)]},
    # 集装箱背后的 (13,-13) 是孤立导航岛；岗点放到已连通的南侧巡逻端点。
    {"pos": Vector3(14.9, 0.1, -11.0), "patrol": [Vector3(14.9, 0.1, -11.0), Vector3(10.2, 0.1, -12.5), Vector3(14.9, 0.1, -11.0)]},
    {"pos": Vector3(-2.6, 0.1, -6.9), "patrol": [Vector3(-2.6, 0.1, -6.9), Vector3(-4.6, 0.1, -8.8), Vector3(-7.8, 0.1, -10.6)]},
    # 下面 8 个哨位是给「布点随机化」加的：原本 16 个里只有 13 个离出生点够远，
    # 抽 12 个等于每局几乎同一张图（回归实测：候选 13 → 只有 1 个位置会变）。
    # 每个点都填在已知空档里（沙发/灯具/餐桌/岛台/床/衣柜的占位框之外），
    # 并由回归测试拿烘焙好的 NavMesh 逐个复核，不通过的直接删。
    {"pos": Vector3(-7.8, 0.1, 3.4), "patrol": [Vector3(-7.8, 0.1, 3.4), Vector3(-5.0, 0.1, 4.4), Vector3(-7.0, 0.1, 1.0)]},
    {"pos": Vector3(5.6, 0.1, -0.6), "patrol": [Vector3(5.6, 0.1, -0.6), Vector3(7.0, 0.1, -1.6), Vector3(5.4, 0.1, 0.6)]},
    {"pos": Vector3(2.4, 0.1, -4.6), "patrol": [Vector3(2.4, 0.1, -4.6), Vector3(0.6, 0.1, -2.0)]},
    {"pos": Vector3(-7.4, 0.1, -5.4), "patrol": [Vector3(-7.4, 0.1, -5.4), Vector3(-7.6, 0.1, -3.4)]},
    {"pos": Vector3(10.6, 0.1, 3.4), "patrol": [Vector3(10.6, 0.1, 3.4), Vector3(11.5, 0.1, 1.2)]},
    {"pos": Vector3(5.0, -2.5, -1.0), "patrol": [Vector3(5.0, -2.5, -1.0), Vector3(4.6, -2.5, -3.6)]},
    {"pos": Vector3(-2.4, 3.3, 1.6), "patrol": [Vector3(-2.4, 3.3, 1.6), Vector3(-0.5, 3.3, 3.4)]},
    {"pos": Vector3(2.6, 3.3, -2.8), "patrol": [Vector3(2.6, 3.3, -2.8), Vector3(4.4, 3.3, -2.9)]},
    # 阁楼暂不放 SPAWN：阁楼家具 chest 顶 6.8 + agent_height 1.75 = 8.55,与阁楼地板 navmesh 不连通,
    # 整个阁楼 navmesh 都不可达,任何 SPAWN 都"不在网上"。Step 8 再用别的方式补阁楼验证。
]


static func build(root: Node3D) -> void:
    Effects.level_root = root
    Rooms.reset_windows()
    _environment(root)

    var nav := NavigationRegion3D.new()
    # Configure before the initial empty iteration can race the geometry bake.
    NavigationServer3D.region_set_use_async_iterations(nav.get_rid(), false)
    nav.name = "NavRegion"
    var nm := NavigationMesh.new()
    nm.set("source_geometry_mode", NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN)
    # 只解析碰撞体：解析渲染网格需要 GPU 回读，会在加载时阻塞渲染线程
    nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
    # cell 与 agent 参数取整数倍，避免引擎按体素取整时丢失精度
    # cell 取 0.125：agent_radius 0.375 恰好 3 格，且不小于玩家胶囊半径 0.34，
    # 保证 navmesh 能过的地方玩家也真能过
    nm.cell_size = 0.125
    nm.cell_height = 0.125
    nm.agent_radius = 0.375
    nm.agent_height = 1.75
    nm.agent_max_climb = 0.5
    nm.agent_max_slope = 50.0
    nav.navigation_mesh = nm
    root.add_child(nav)
    root.set_meta("nav_region", nav)
    # 导航图的体素默认 0.25，比网格粗会报警并降精度，这里对齐
    var map := root.get_world_3d().navigation_map
    NavigationServer3D.map_set_cell_size(map, 0.125)
    NavigationServer3D.map_set_cell_height(map, 0.125)

    _terrain(nav, root)
    _villa_shell(nav)
    _interior_walls(nav)
    _stairs(nav)
    # 家具与院子装饰各归一个容器：遮挡剔除只按容器收集（墙/楼板/屋顶不在里面，永远不剔）
    var furn := Node3D.new()
    furn.name = "Furniture"
    nav.add_child(furn)
    _furniture(furn)
    var props := Node3D.new()
    props.name = "Props"
    nav.add_child(props)
    _yard_props(props, root)
    _doors(root)
    _lights(root)
    _cover_points(root)

    # 房间灯只留离镜头最近的几盏亮着（性能：限制实时灯数量），见 light_budget.gd
    var budget := LightBudget.new()
    budget.name = "LightBudget"
    budget.add_to_group("light_budget")
    root.add_child(budget)

    # 看不见的房间里的家具不画（性能：遮挡剔除），见 occlusion.gd
    var culler := OcclusionCuller.new()
    culler.name = "OcclusionCuller"
    root.add_child(culler)


## navmesh 烘焙（在物理帧就绪后由 main 调用）
static func bake_nav(root: Node3D) -> void:
    var nav := root.get_meta("nav_region") as NavigationRegion3D
    if nav != null:
        # 异步烘焙（on_thread=true）。**调用方必须在生怪/发车前 await nav.bake_finished**——
        # 解析线程与主线程的后续加子节点并发，谁后谁先会改变烤出的网格
        # （2026-10-13：main.gd 生怪与解析线程竞态，增援入口/撤离点路线
        #   "时通时不通"全是它；main.gd 现在 await bake_finished 串行化）。
        nav.bake_navigation_mesh(true)


# ============================================================
#  环境：夜空 / 雾 / 月光 / glow
# ============================================================

## 时段变体表。0 号「夜间」的每一颗数都必须与接这套表之前 `_environment()` 里写死的值一字不差 ——
## 制作人实机验过的就是这一版氛围（含 06 两轮人验的亮度结论），加一档不等于顺手把已验的黑夜重调一遍。
const ENV_NIGHT := {
    "bg": Color(0.016, 0.023, 0.045), "bg_energy": 1.0,
    "ambient": Color(0.17, 0.21, 0.32), "ambient_energy": 0.9,
    "glow": 0.55, "bloom": 0.08,
    "fog": Color(0.10, 0.13, 0.2), "fog_density": 0.012,
    "sun": Color(0.62, 0.72, 0.95), "sun_energy": 0.3, "sun_rot": Vector3(-42, 38, 0),
}
## 白天：太阳压得很高、亮且偏暖；雾几乎抽掉（白天下雾会把整屏洗成灰）；glow 压低，
## 否则亮面会连成一片，反而比晚上更看不清门缝。
const ENV_DAY := {
    "bg": Color(0.60, 0.70, 0.82), "bg_energy": 1.0,
    "ambient": Color(0.74, 0.78, 0.84), "ambient_energy": 1.35,
    "glow": 0.22, "bloom": 0.03,
    "fog": Color(0.75, 0.79, 0.85), "fog_density": 0.004,
    "sun": Color(1.0, 0.96, 0.86), "sun_energy": 1.1, "sun_rot": Vector3(-58, 140, 0),
}
## 雨夜：比夜间更暗但 ambient 偏灰（云底反光，没有月光的蓝），雾最浓 —— 浓雾是这一档的视线控制手段，
## 长走廊的压迫感靠"看不见尽头"而不是靠黑。glow 略抬：湿面反光靠它。
const ENV_RAIN := {
    "bg": Color(0.055, 0.072, 0.095), "bg_energy": 1.0,
    "ambient": Color(0.30, 0.34, 0.40), "ambient_energy": 0.75,
    "glow": 0.62, "bloom": 0.12,
    "fog": Color(0.16, 0.20, 0.26), "fog_density": 0.026,
    "sun": Color(0.66, 0.70, 0.80), "sun_energy": 0.18, "sun_rot": Vector3(-50, 38, 0),
}
const ENV_VARIANTS := [ENV_NIGHT, ENV_DAY, ENV_RAIN]


## 越界编号夹回表内：存档是 user:// 下的明文文件，手改一个 9 不该让索引崩。
static func env_for(v: int) -> Dictionary:
    return ENV_VARIANTS[clampi(v, 0, ENV_VARIANTS.size() - 1)]


static func _environment(root: Node3D) -> void:
    var cfg: Dictionary = env_for(GameState.level_variant)
    var we := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = cfg["bg"]
    env.background_energy_multiplier = cfg["bg_energy"]
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = cfg["ambient"]
    env.ambient_light_energy = cfg["ambient_energy"]
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.glow_enabled = true
    env.glow_intensity = cfg["glow"]
    env.glow_bloom = cfg["bloom"]
    env.fog_enabled = true
    env.fog_light_color = cfg["fog"]
    env.fog_density = cfg["fog_density"]
    we.environment = env
    root.add_child(we)

    var moon := DirectionalLight3D.new()
    moon.light_color = cfg["sun"]
    moon.light_energy = cfg["sun_energy"]
    moon.shadow_enabled = true
    moon.directional_shadow_max_distance = 45.0
    moon.rotation_degrees = cfg["sun_rot"]
    root.add_child(moon)


# ============================================================
#  基础几何 helper
# ============================================================

## 带碰撞静态盒（挂 nav 下参与烘焙）。world_pos 为中心。
## surf 非空＝这是「能踩上去的地面」，脚步音色与音量查 SoundBus.STEP_LOUD。
static func _box_body(parent: Node3D, mat: Material, size: Vector3, world_pos: Vector3, rot_y: float = 0.0, surf: String = "") -> StaticBody3D:
    var body := StaticBody3D.new()
    body.collision_layer = 1
    body.collision_mask = 0
    var mi := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = size
    mi.mesh = mesh
    mi.material_override = mat
    body.add_child(mi)
    var shape := CollisionShape3D.new()
    var s := BoxShape3D.new()
    s.size = size
    shape.shape = s
    body.add_child(shape)
    parent.add_child(body)
    body.position = world_pos
    body.rotation.y = rot_y
    # 白膜期没有材质表，用厚度代替：≤14cm 的是内隔墙/家具板，步枪能穿；更厚的当承重墙
    body.set_meta("thin_wall", minf(size.x, minf(size.y, size.z)) <= 0.14)
    if surf != "":
        body.set_meta("surf", surf)
    return body


## 沿 X 倾斜的板：中心 y 给中点,西高 y_west / 东高 y_east
## 板厚厚,沿 x 长,沿 z 宽。rot.x 自动计算使板两端分别落到 y_west / y_east
static func _slope_roof(parent: Node3D, color: Color, size: Vector3, center: Vector3, y_west: float, y_east: float) -> StaticBody3D:
    var span := size.x
    var height_diff := y_west - y_east
    var body := StaticBody3D.new()
    body.collision_layer = 1
    body.collision_mask = 0
    var mi := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = size
    mi.mesh = mesh
    mi.material_override = Effects.mat(color)
    body.add_child(mi)
    var cs := CollisionShape3D.new()
    var shp := BoxShape3D.new()
    shp.size = size
    cs.shape = shp
    body.add_child(cs)
    parent.add_child(body)
    body.position = center
    # 西(x=-span/2) 抬到 y_west、东(x=+span/2) 落到 y_east：坡度沿 X 变化，必须绕 **Z 轴**转
    # （rotation.x 绕 X 转是让 Z 向两端翘——2026-10-13 才发现这轴一直搞错了：
    #   12m 的 z 边长只把板翘出 2m 的 y 包围盒，整个"斜屋顶"实际是块 y[6.8,8.8] 的近平板，
    #   把阁楼头部空间封死在 0.6m，阁楼 navmesh 从斜屋顶改版那天起就全灭）。
    # rotation.z = -angle：+x（东端）落下、-x（西端）抬起。
    body.rotation.z = -atan(height_diff / span)
    return body


## 纯视觉盒（无碰撞，不参与 navmesh）
static func _box_visual(parent: Node3D, mat: Material, size: Vector3, world_pos: Vector3, rot_y: float = 0.0) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = size
    mi.mesh = mesh
    mi.material_override = mat
    parent.add_child(mi)
    mi.position = world_pos
    mi.rotation.y = rot_y
    return mi


static func _slab(parent: Node3D, color: Color, x0: float, x1: float, z0: float, z1: float, y_top: float, surf: String = "") -> void:
    if absf(x1 - x0) < 0.01 or absf(z1 - z0) < 0.01:
        return
    _box_body(parent, Effects.mat(color), Vector3(x1 - x0, 0.2, z1 - z0), Vector3((x0 + x1) * 0.5, y_top - 0.1, (z0 + z1) * 0.5), 0.0, surf)


## 车道：只有视觉网格、没有碰撞体（它和草地地板同高重叠，加碰撞体会让脚底射线命中谁不确定，
## 也会给 NavMesh 烘焙塞进一块 12mm 薄板）。所以脚下材质在这里按矩形补一次判定 ——
## 走在水泥车道上却发出踩草的噗噗声，是"看到的不等于听到的"。
const LANE_SURF := "concrete"
const LANES := [
    Rect2(Vector2(-2.25, 5.55), Vector2(4.5, 10.5)),      # 主车道（大门 → 车库）
    Rect2(Vector2(-2.6, 6.4), Vector2(5.2, 1.6)),         # 车道靠大门那头的加宽段
]


static func on_lane(at: Vector3) -> bool:
    var p := Vector2(at.x, at.z)
    for r in LANES:
        if (r as Rect2).has_point(p):
            return true
    return false


## 脚下是什么材质：从脚底往下打一条短射线，读 ground 板的 surf 标记。
## 没标记的一律当木 —— 这栋别墅里能踩到的家具、楼梯踏步本来就是木头的。
static func surface_at(space: PhysicsDirectSpaceState3D, feet: Vector3) -> String:
    if space == null:
        return "wood"
    var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
            feet + Vector3.UP * 0.3, feet + Vector3.DOWN * 0.9, 1))
    if hit.is_empty():
        return "wood"
    var surf := String((hit.collider as Object).get_meta("surf", "wood"))
    # 车道是别墅这块地面上的几何事实，只在别墅那张图里补判。
    # 第二张图（北仓）的院落与草地用的是同一套坐标系，矩形会压在它的南草带上，
    # 不加这道门，北仓围栏外的草会被判成水泥。
    if surf == "grass" and GameState.mission == 0 and on_lane(feet):
        return LANE_SURF
    return surf


## 墙（沿 from→to 水平线，y_bottom..y_top，厚 thick）。
## holes: [{"center": Vector3(世界中心，取其水平投影), "width": float, "y0": float, "y1": float}]
static func wall(parent: Node3D, color: Color, from: Vector3, to: Vector3, y_bottom: float, y_top: float, thick: float, holes: Array = []) -> void:
    var flat := to - from
    flat.y = 0.0
    var length := flat.length()
    if length < 0.02:
        return
    var dir := flat / length
    # 盒子的长边在局部 +X 上，所以要让局部 +X 指向 dir（用 dir.z 求角会把墙转成 90° 立鳍）
    var rot_y := atan2(-dir.z, dir.x)
    var mat := Effects.mat(color)
    var mat_frame := Effects.mat(M_WOOD_D)

    # 水平区间（先整段，再挖洞）
    var segs: Array = [[0.0, length]]
    for h in holes:
        var t := Vector3(h.center.x - from.x, 0.0, h.center.z - from.z).dot(dir)
        var hw: float = h.width * 0.5
        segs = _subtract(segs, t - hw, t + hw)
        # 洞上梁
        if y_top > float(h.y1) + 0.01:
            _box_body(parent, mat, Vector3(h.width, y_top - float(h.y1), thick),
                    from + dir * t + Vector3(0, (float(h.y1) + y_top) * 0.5, 0), rot_y)
        # 窗台下段
        if float(h.y0) > y_bottom + 0.01:
            _box_body(parent, mat, Vector3(h.width, float(h.y0) - y_bottom, thick),
                    from + dir * t + Vector3(0, (y_bottom + float(h.y0)) * 0.5, 0), rot_y)
        # 门/窗框：洞口两侧立柱 + 顶部横枋，让洞口读成"开在墙里的洞"而不是断口
        var hole_h := float(h.y1) - float(h.y0)
        var hole_cy := (float(h.y0) + float(h.y1)) * 0.5
        for side in [-1.0, 1.0]:
            _box_visual(parent, mat_frame, Vector3(0.07, hole_h, thick + 0.08),
                    from + dir * (t + side * (float(h.width) * 0.5 - 0.03)) + Vector3(0, hole_cy, 0), rot_y)
        _box_visual(parent, mat_frame, Vector3(float(h.width) + 0.14, 0.07, thick + 0.08),
                from + dir * t + Vector3(0, float(h.y1) - 0.035, 0), rot_y)

    for seg in segs:
        var a: float = seg[0]
        var b: float = seg[1]
        if b - a < 0.02:
            continue
        var mid := (a + b) * 0.5
        _box_body(parent, mat, Vector3(b - a, y_top - y_bottom, thick),
                from + dir * mid + Vector3(0, (y_bottom + y_top) * 0.5, 0), rot_y)


static func _subtract(segs: Array, a: float, b: float) -> Array:
    var out: Array = []
    for seg in segs:
        var s0: float = seg[0]
        var s1: float = seg[1]
        if b <= s0 or a >= s1:
            out.append([s0, s1])
            continue
        if a > s0:
            out.append([s0, a])
        if b < s1:
            out.append([b, s1])
    return out


## 窗：玻璃（视觉）+ 窗台框
static func _window(parent: Node3D, center: Vector3, width: float, y0: float, y1: float, facing_z: bool) -> void:
    # 登记给房间图：窗是「永远通」的边，从屋里能看见外面、从外面能看见这屋。
    # 探测两边各 0.6m，所以法线符号无所谓，取当前这面墙朝外的方向只是为了读得懂。
    var outward := Vector3.ZERO
    if facing_z:
        outward = Vector3(0, 0, 1.0 if center.z >= 0.0 else -1.0)
    else:
        outward = Vector3(1.0 if center.x >= 0.0 else -1.0, 0, 0)
    Rooms.windows.append({"pos": center, "out": outward})
    var glass_mat := StandardMaterial3D.new()
    glass_mat.albedo_color = Color(0.45, 0.62, 0.8, 0.22)
    glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    glass_mat.roughness = 0.15
    glass_mat.metallic = 0.4
    glass_mat.emission_enabled = true
    glass_mat.emission = Color(0.10, 0.16, 0.26)
    glass_mat.emission_energy_multiplier = 0.5
    var size := Vector3(width, y1 - y0, 0.03) if facing_z else Vector3(0.03, y1 - y0, width)
    _box_visual(parent, glass_mat, size, center)
    var frame := Effects.mat(M_WOOD_D)
    if facing_z:
        _box_visual(parent, frame, Vector3(width + 0.12, 0.07, 0.08), Vector3(center.x, y0 - 0.02, center.z))
    else:
        _box_visual(parent, frame, Vector3(0.08, 0.07, width + 0.12), Vector3(center.x, y0 - 0.02, center.z))


# ============================================================
#  地形 / 院墙 / 车道
# ============================================================

static func _terrain(nav: Node3D, root: Node3D) -> void:
    # 草地：分块铺，中间给地下室（x[-6,6] z[-6,6]）留出空洞，
    # 否则整块地面会把地下室楼梯口封死，玩家永远下不去。
    # 东西两条只铺到屋外（西边到 x=-9 为止、东边从 x=9 起）：草坪顶面和楼板顶面都是 y=0，
    # 一旦伸进屋子底下就与楼板完全齐平重叠，「脚下是什么材质」的射线分不出高低——
    # 实测一层客厅和车库地面都会读成草地。车库那块也让混凝土板自己盖。
    var grass := Effects.mat(M_GRASS)
    _box_body(nav, grass, Vector3(34, 0.3, 10.5), Vector3(1, -0.15, -11.25), 0.0, "grass")
    _box_body(nav, grass, Vector3(34, 0.3, 11.5), Vector3(1, -0.15, 11.75), 0.0, "grass")
    _box_body(nav, grass, Vector3(7, 0.3, 12), Vector3(-12.5, -0.15, 0), 0.0, "grass")
    _box_body(nav, grass, Vector3(9, 0.3, 6), Vector3(13.5, -0.15, -3), 0.0, "grass")
    _box_body(nav, grass, Vector3(3, 0.3, 6), Vector3(16.5, -0.15, 3), 0.0, "grass")
    # 车道
    _box_visual(nav, Effects.mat(M_PATH), Vector3(4.5, 0.04, 10.5), Vector3(0, 0.02, 10.8))
    # 围墙（前开口作大门）+ 2026-10-13 边界封口：草地铺到 x[-16,18] z[-16.5,17.5]，
    # 原围墙 x[-14,16] z[-15,16] 且大门留缺口 —— 围墙外还有 2m 草地可绕行、缺口直通
    # 草沿，体检 14 个"掉出世界"点全从这儿来。补法：外圈沿草地边闭合 4 道 + 大门缺口横杠。
    var fm := Effects.mat(M_FENCE)
    _box_body(nav, fm, Vector3(30, 2.3, 0.3), Vector3(1, 1.15, 16))
    _box_body(nav, fm, Vector3(30, 2.3, 0.3), Vector3(1, 1.15, -15))
    _box_body(nav, fm, Vector3(0.3, 2.3, 31), Vector3(-14, 1.15, 0.5))
    _box_body(nav, fm, Vector3(0.3, 2.3, 31), Vector3(16, 1.15, 0.5))
    _box_body(nav, fm, Vector3(11, 2.3, 0.3), Vector3(-8.5, 1.15, 16))
    _box_body(nav, fm, Vector3(11, 2.3, 0.3), Vector3(10.5, 1.15, 16))
    _box_body(nav, fm, Vector3(8.6, 1.6, 0.3), Vector3(1, 0.8, 16))   # 大门缺口横杠（装饰门关上）
    _box_body(nav, fm, Vector3(34.8, 2.3, 0.3), Vector3(1, 1.15, -16.4))
    _box_body(nav, fm, Vector3(34.8, 2.3, 0.3), Vector3(1, 1.15, 17.35))
    _box_body(nav, fm, Vector3(0.3, 2.3, 34.2), Vector3(-16.05, 1.15, 0.475))
    _box_body(nav, fm, Vector3(0.3, 2.3, 34.2), Vector3(17.95, 1.15, 0.475))
    # 铁门（装饰，敞开）
    var iron := Effects.mat(Color(0.16, 0.17, 0.2), Color.BLACK, 0.5, 0.7)
    for sx in [-3.2, 3.2]:
        var gate := _box_visual(nav, iron, Vector3(0.08, 1.9, 0.05), Vector3(sx, 0.95, 15.2))
        gate.rotation.y = deg_to_rad(35 if sx < 0 else -35)
        _box_visual(nav, iron, Vector3(2.2, 0.1, 0.05), Vector3(sx + (0.9 if sx < 0 else -0.9), 1.75, 15.45))


# ============================================================
#  别墅外壳（楼板 + 外墙 + 屋顶 + 窗）
# ============================================================

static func _villa_shell(nav: Node3D) -> void:
    # ---- 一层地板（挖地下室楼梯口，洞 x[2.2,4.0] z[-6,-1.5]——比梯宽各宽 0.55/0.3，
    #      洞沿侵蚀吃不到梯面，见二层地板注释）----
    _slab(nav, M_WOOD, -12, 2.2, -6, 6, 0.0, "wood")
    _slab(nav, M_WOOD, 2.2, 4.0, -1.5, 6, 0.0, "wood")
    _slab(nav, M_WOOD, 4.0, 9, -6, 6, 0.0, "wood")

    # ---- 二层地板（挖主楼梯井）----
    # 井洞 east 边加宽到 5.55（梯东沿 5.0 + 0.55 侵蚀余量）。west 边保持 3.7 与梯沿
    # 重合：这里再往西 0.55 就是次卧A门洞（x[2.0,3.2]），洞沿、门洞、墙端三者的
    # 侵蚀带必须互不叠吃——west 用原位（主梯 nav 的 west 侧靠踏步与地板的潜入式
    # 齐平融合连接，不依赖 west 余量；实测 2026-10-13）。
    _slab(nav, M_WOOD, -12, 9, -6, 1.5, 3.2, "wood")
    _slab(nav, M_WOOD, -12, 3.7, 1.5, 5.8, 3.2, "wood")
    _slab(nav, M_WOOD, 5.55, 9, 1.5, 5.8, 3.2, "wood")
    _slab(nav, M_WOOD, 3.7, 5.55, 4.7, 6, 3.2, "wood")   # 井口南留过桥，否则二楼东侧走廊是孤岛

    # ---- 二层天花板 ----
    # 西扩 3m 后，最西一块的西边界 -9 → -12
    # 阁楼楼梯口：挖 z[2.0, 5.5] 段（3.5m 宽，留 14 级踏步深度 0.25m×14=3.5m 跑梯段）
    _slab(nav, M_INT, -12, 9, -6, 2.0, 6.2)
    _slab(nav, M_INT, -12, 9, 5.5, 6, 6.2)
    # 地下室地板
    _slab(nav, M_CONC, -6, 6, -6, 6, -2.6, "concrete")

    # ---- 一层外墙 ----
    # 南（正门 + 客厅窗×2）—— 西扩 3m 后，南外墙西端 -9 → -12
    wall(nav, M_EXT, Vector3(-12, 0, 6), Vector3(9, 0, 6), 0, 3.2, 0.25, [
        {"center": Vector3(0, 0, 6), "width": 1.4, "y0": 0, "y1": 2.1},
        {"center": Vector3(-6.5, 0, 6), "width": 1.5, "y0": 0.95, "y1": 2.15},
        {"center": Vector3(-4, 0, 6), "width": 1.5, "y0": 0.95, "y1": 2.15},
    ])
    _window(nav, Vector3(-6.5, 1.55, 6), 1.5, 0.95, 2.15, true)
    _window(nav, Vector3(-4, 1.55, 6), 1.5, 0.95, 2.15, true)
    # 北（后门 + 客厅窗 + 餐厅窗）—— 西扩 3m 后，北外墙西端 -9 → -12
    wall(nav, M_EXT, Vector3(-12, 0, -6), Vector3(9, 0, -6), 0, 3.2, 0.25, [
        {"center": Vector3(2, 0, -6), "width": 1.4, "y0": 0, "y1": 2.1},
        {"center": Vector3(-6, 0, -6), "width": 1.5, "y0": 0.95, "y1": 2.15},
        {"center": Vector3(7, 0, -6), "width": 1.4, "y0": 0.95, "y1": 2.15},
    ])
    _window(nav, Vector3(-6, 1.55, -6), 1.5, 0.95, 2.15, true)
    _window(nav, Vector3(7, 1.55, -6), 1.4, 0.95, 2.15, true)
    # 西（客厅窗×2）—— 西扩 3m 后，西外墙 x=-9 → -12（墙+窗同步挪到 -12）
    wall(nav, M_EXT, Vector3(-12, 0, -6), Vector3(-12, 0, 6), 0, 3.2, 0.25, [
        {"center": Vector3(-12, 0, -2), "width": 1.4, "y0": 0.95, "y1": 2.15},
        {"center": Vector3(-12, 0, 2), "width": 1.4, "y0": 0.95, "y1": 2.15},
    ])
    _window(nav, Vector3(-12, 1.55, -2), 1.4, 0.95, 2.15, false)
    _window(nav, Vector3(-12, 1.55, 2), 1.4, 0.95, 2.15, false)
    # 东（餐厅窗 + 侧门通车库 + 厨房窗）
    wall(nav, M_EXT, Vector3(9, 0, -6), Vector3(9, 0, 6), 0, 3.2, 0.25, [
        {"center": Vector3(9, 0, -3), "width": 1.4, "y0": 0.95, "y1": 2.15},
        {"center": Vector3(9, 0, 3), "width": 1.4, "y0": 0, "y1": 2.1},   # 1.15→1.4：门洞通道侵蚀后太窄，车库一度成孤岛
        {"center": Vector3(9, 0, 4.8), "width": 1.2, "y0": 0.95, "y1": 2.15},
    ])
    _window(nav, Vector3(9, 1.55, -3), 1.4, 0.95, 2.15, false)
    _window(nav, Vector3(9, 1.55, 4.8), 1.2, 0.95, 2.15, false)

    # ---- 二层外墙 ----
    # 南（走廊窗×2）—— 西扩 3m 后，二层南外墙西端 -9 → -12
    wall(nav, M_EXT, Vector3(-12, 0, 6), Vector3(9, 0, 6), 3.2, 6.2, 0.25, [
        {"center": Vector3(0, 0, 6), "width": 1.4, "y0": 4.15, "y1": 5.35},
        {"center": Vector3(1.8, 0, 6), "width": 1.4, "y0": 4.15, "y1": 5.35},
    ])
    _window(nav, Vector3(0, 4.75, 6), 1.4, 4.15, 5.35, true)
    _window(nav, Vector3(1.8, 4.75, 6), 1.4, 4.15, 5.35, true)
    # 北（主卧 + 卫生间 + 次卧A + 次卧B）—— 二层北外墙西端 -9 → -12
    wall(nav, M_EXT, Vector3(-12, 0, -6), Vector3(9, 0, -6), 3.2, 6.2, 0.25, [
        {"center": Vector3(-6, 0, -6), "width": 1.6, "y0": 4.15, "y1": 5.35},
        {"center": Vector3(0, 0, -6), "width": 0.9, "y0": 4.5, "y1": 5.2},
        {"center": Vector3(3.7, 0, -6), "width": 1.4, "y0": 4.15, "y1": 5.35},
        {"center": Vector3(7, 0, -6), "width": 1.4, "y0": 4.15, "y1": 5.35},
    ])
    _window(nav, Vector3(-6, 4.75, -6), 1.6, 4.15, 5.35, true)
    _window(nav, Vector3(0, 4.85, -6), 0.9, 4.5, 5.2, true)
    _window(nav, Vector3(3.7, 4.75, -6), 1.4, 4.15, 5.35, true)
    _window(nav, Vector3(7, 4.75, -6), 1.4, 4.15, 5.35, true)
    # 西（主卧）—— 二层西外墙同步从 x=-9 挪到 x=-12
    wall(nav, M_EXT, Vector3(-12, 0, -6), Vector3(-12, 0, 6), 3.2, 6.2, 0.25, [
        {"center": Vector3(-12, 0, 0), "width": 1.4, "y0": 4.15, "y1": 5.35},
    ])
    _window(nav, Vector3(-12, 4.75, 0), 1.4, 4.15, 5.35, false)
    # 东（次卧B + 走廊）
    wall(nav, M_EXT, Vector3(9, 0, -6), Vector3(9, 0, 6), 3.2, 6.2, 0.25, [
        {"center": Vector3(9, 0, -1), "width": 1.4, "y0": 4.15, "y1": 5.35},
        {"center": Vector3(9, 0, 4), "width": 1.2, "y0": 4.15, "y1": 5.35},
    ])
    _window(nav, Vector3(9, 4.75, -1), 1.4, 4.15, 5.35, false)
    _window(nav, Vector3(9, 4.75, 4), 1.2, 4.15, 5.35, false)

    # ---- 地下室墙（含小窗）----
    wall(nav, M_CONC, Vector3(-6, 0, -6), Vector3(6, 0, -6), -2.6, 0, 0.25, [
        {"center": Vector3(-2, 0, -6), "width": 0.8, "y0": -2.0, "y1": -1.2},
        {"center": Vector3(2, 0, -6), "width": 0.8, "y0": -2.0, "y1": -1.2},
    ])
    _window(nav, Vector3(-2, -1.6, -6), 0.8, -2.0, -1.2, true)
    _window(nav, Vector3(2, -1.6, -6), 0.8, -2.0, -1.2, true)
    wall(nav, M_CONC, Vector3(-6, 0, 6), Vector3(6, 0, 6), -2.6, 0, 0.25)
    wall(nav, M_CONC, Vector3(-6, 0, -6), Vector3(-6, 0, 6), -2.6, 0, 0.25)
    wall(nav, M_CONC, Vector3(6, 0, -6), Vector3(6, 0, 6), -2.6, 0, 0.25)

    # ---- 屋顶 / 檐口 ----
    # 平顶已弃用,改斜屋顶（西高 9.4 / 东低 6.2,3.2m 高差 over 21m 水平 → 8.65° 坡度）
    # BoxMesh 21×0.2×12 倾斜放置,中心 (-1.5, 7.8, 0),rot.x = -atan(3.2/21) 让西端抬起
    _slope_roof(nav, M_ROOF, Vector3(21, 0.2, 12), Vector3(-1.5, 7.8, 0), 9.4, 6.2)

    # ---- 阁楼（y[6.2, 9.4]）----
    # 阁楼地板：补 z[2, 5.5] 段被挖的二层天花板。**只补楼梯洞（x[-5.2,-2.8]）以外的两条**——
    # 第一版整条补死，楼梯往上撞的就是这层板的底面，整个阁楼 navmesh 不可达（商场同款坑）。
    # 洞沿与梯沿留 0.55m：地板侧壁的侵蚀半径 0.375 吃不到梯面。
    _slab(nav, M_WOOD, -12, -5.9, 2.0, 5.5, 6.2, "wood")
    _slab(nav, M_WOOD, -2.8, 9, 2.0, 5.5, 6.2, "wood")
    # 阁楼外墙 4 道 y[6.2, 9.4]（从二层外墙 y=6.2 延上去）
    wall(nav, M_EXT, Vector3(-12, 0, 6), Vector3(9, 0, 6), 6.2, 9.4, 0.25)
    wall(nav, M_EXT, Vector3(-12, 0, -6), Vector3(9, 0, -6), 6.2, 9.4, 0.25)
    wall(nav, M_EXT, Vector3(-12, 0, -6), Vector3(-12, 0, 6), 6.2, 9.4, 0.25)
    wall(nav, M_EXT, Vector3(9, 0, -6), Vector3(9, 0, 6), 6.2, 9.4, 0.25)
    # 阁楼内隔墙 1 道 y[6.2, 9.4]（卧室-储物 z=0）。
    # 原 z=3 那道（储物-楼梯）删除：它正压在楼梯井上方，台阶上部净空不足 1.75m，
    # 导航在墙下断链 —— 坡屋顶西高东低，楼梯本来就只有西边头顶才站得直（见楼梯注释）。
    wall(nav, M_INT, Vector3(-12, 0, 0), Vector3(9, 0, 0), 6.2, 9.4, 0.12, [
        {"center": Vector3(-7, 0, 0), "width": 1.4, "y0": 6.2, "y1": 8.3},  # 卧室门
    ])

    # ---- 阁楼家具（卧室 z[-6,0]、储物 z[0,3]、楼梯段 z[3,6]）----
    # 斜屋顶方程 y = 9.4 - 0.152*(x+12),x=-7 头顶 8.64m 够放 bed_single(2.1m 长) + chest
    # chest 改到阁楼卧室南沿 z=-1(贴 bed_single 1m),不挡 z=1.5 SPAWN[25] 巡逻路径
    #   chest 顶 6.8 会抬高 navmesh 0.3m,占 z[-1.4, -0.6] x[-7.55, -6.45]
    #   SPAWN[25] 巡逻 (-3, 1.5) (-5, 1.5) (-7, 1.5) 都在 chest 之外 0.5m+,navmesh 不受影响
    # cover 家具：bed_single、chest（cover=true）
    _kit_rows(nav, [
        ["bed_single", Vector3(-7, 6.36, -3.0)],     # 卧室中央（沿 z 长 2.1m,cover）
        ["chest", Vector3(-7, 6.5, -1.0)],           # 卧室南沿（贴床 1m,不挡 z=1.5 巡逻,cover）
        ["box_low", Vector3(0, 6.475, 4.5)],         # 楼梯段（造景）
    ])

    # ---- 车库（x[9,15] z[0,6]）----
    _slab(nav, M_CONC, 9, 15, 0, 6, 0.0, "concrete")
    wall(nav, M_EXT, Vector3(9, 0, 0), Vector3(15, 0, 0), 0, 2.8, 0.25)
    wall(nav, M_EXT, Vector3(15, 0, 0), Vector3(15, 0, 6), 0, 2.8, 0.25)
    wall(nav, M_EXT, Vector3(9, 0, 6), Vector3(15, 0, 6), 0, 2.8, 0.25, [
        {"center": Vector3(12, 0, 6), "width": 3.0, "y0": 0, "y1": 2.2},
    ])
    _slab(nav, M_ROOF, 9, 15, 0, 6, 2.8)
    # ---- 工作间（x[9.5,13] × z[0,2]，3.5m × 2m = 7m²）----
    # 2026-10-10 体检：南墙原来在 z=3，正对着厨房→车库那道门（洞中心 z=3，洞跨 z[2.425,3.575]）。
    # 从洞口往东 0.5m 就是这道墙，玩家胶囊半径 0.34 ⇒ 可用横向余量算出来是负的，
    # 也就是「新加的那个房间的墙把门的入口挡住了、进不去」那一条。南墙改到 z=2 之后
    # 洞口正对的那一段是车库空地，转身就能走到工作间门（改开在 x=10，避开堆在 x≈11 的胎与车）。
    # 三面新内墙：西墙 x=9.5 分工作间与车库入口段；东墙 x=13 分工作间与车库东段；南墙 z=2 分工作间与车库中段
    wall(nav, M_INT, Vector3(9.5, 0, 0), Vector3(9.5, 0, 2), 0, 2.8, 0.12)
    wall(nav, M_INT, Vector3(13, 0, 0), Vector3(13, 0, 2), 0, 2.8, 0.12)
    wall(nav, M_INT, Vector3(9.5, 0, 2), Vector3(13, 0, 2), 0, 2.8, 0.12, [
        {"center": Vector3(10.1, 0, 2), "width": 1.4, "y0": 0, "y1": 2.1},   # 1.0→1.4（中心随铰链东移 0.1，门板才落在洞内）
    ])
    # 卷帘门（半开装饰）
    var shutter := Effects.mat(Color(0.5, 0.5, 0.53), Color.BLACK, 0.4, 0.6)
    for i in 3:
        _box_visual(nav, shutter, Vector3(2.9, 0.06, 0.1), Vector3(12, 2.25 - i * 0.14, 6.0))
    # 卷帘下沿这道横杠：0.55 → 0.45 → 0.3（2026-10-13）。0.45 名义上低于 0.5 的
    # 爬升上限，但体素量化后梯口带宽吃紧，车库仍时通时不通（诊断实测卷帘内不可达）；
    # 0.3 留足余量，视觉上仍是"半开的卷帘底下有道杠"。
    _box_body(nav, shutter, Vector3(2.9, 0.3, 0.12), Vector3(12, 0.15, 6.0))


# ============================================================
#  内墙
# ============================================================

static func _interior_walls(nav: Node3D) -> void:
    # ---- 一层 ----
    # A：客厅 | 走廊（x=-2.5），门洞 z=0.5
    wall(nav, M_INT, Vector3(-2.5, 0, -6), Vector3(-2.5, 0, 6), 0, 3.0, 0.12, [
        {"center": Vector3(-2.5, 0, 0.5), "width": 1.4, "y0": 0, "y1": 2.1},
    ])
    # B：走廊 | 厨房（x=5），门洞 z=0
    wall(nav, M_INT, Vector3(5, 0, -6), Vector3(5, 0, 6), 0, 3.0, 0.12, [
        {"center": Vector3(5, 0, 0), "width": 1.4, "y0": 0, "y1": 2.1},
    ])
    # C：玄关 | 走廊（z=1.5）—— 玄关北扩 1.5m 后，墙 C z=3 → 1.5；门洞同步
    # 到 x=3.7 收口，给主楼梯留出井道
    wall(nav, M_INT, Vector3(-2.5, 0, 1.5), Vector3(3.7, 0, 1.5), 0, 3.0, 0.12, [
        {"center": Vector3(0, 0, 1.5), "width": 1.2, "y0": 0, "y1": 2.1},
    ])
    # D：客厅 | 西厢入口（z=-3, x[-12,-6.8]）—— 西扩 3m 后，客厅-西厢隔墙 from x=-9 延到 -12
    # 门洞 x=-7.9 距新西墙 4.1m，落在中段偏东（避开新西窗 1m+，玩家进门不会直接暴露在窗下）
    # 注：西厢包含储藏室(z[-6,-3])+书房(z[-3,0])+健身房(z[0,6])，z=-3 既是客厅-储藏室隔墙，
    #     也是储藏室-书房隔墙的一部分（D 段 z[-6,-3] 分储藏/书房，z[-3,0] 是书房-客厅开门段）
    wall(nav, M_INT, Vector3(-12, 0, -3), Vector3(-6.8, 0, -3), 0, 3.0, 0.12, [
        {"center": Vector3(-7.9, 0, -3), "width": 1.4, "y0": 0, "y1": 2.1},
    ])
    # E：储藏室隔墙（x=-6.8, z[-6,-3]）
    wall(nav, M_INT, Vector3(-6.8, 0, -6), Vector3(-6.8, 0, -3), 0, 3.0, 0.12)
    # F0：书房 | 健身房（z=0, x[-12,-6.8]）—— 西翼新隔墙，门洞 x=-9.4 居中
    # 西扩 3m 后，书房(z[-3,0])与健身房(z[0,6])在 z=0 平面需要墙隔开；
    # 健身房与客厅 z=0 段在 x[-6.8,-2.5] 仍然开放（无墙），玩家可从客厅西端绕进健身房
    wall(nav, M_INT, Vector3(-12, 0, 0), Vector3(-6.8, 0, 0), 0, 3.0, 0.12, [
        {"center": Vector3(-9.4, 0, 0), "width": 1.4, "y0": 0, "y1": 2.1},
    ])

    # ---- 二层 ----
    # F1：主卧 | 走廊（x=-2.5, z[3,6]），门洞 z=4.2
    wall(nav, M_INT, Vector3(-2.5, 0, 3), Vector3(-2.5, 0, 6), 3.2, 6.2, 0.12, [
        {"center": Vector3(-2.5, 0, 4.2), "width": 1.4, "y0": 3.2, "y1": 5.3},
    ])
    # F2：主卧 | 卫生间（x=-2.5, z[-6,3]）
    wall(nav, M_INT, Vector3(-2.5, 0, -6), Vector3(-2.5, 0, 3), 3.2, 6.2, 0.12)
    # G：卫生间 | 走廊（z=3, x[-2.5,2]），门洞 x=0.5
    wall(nav, M_INT, Vector3(-2.5, 0, 3), Vector3(2, 0, 3), 3.2, 6.2, 0.12, [
        {"center": Vector3(0.5, 0, 3), "width": 1.4, "y0": 3.2, "y1": 5.3},
    ])
    # H：次卧A | 走廊（z=3, x[2,3.7] 与 x[5,5.5]），门洞 x=3.2
    # 中间 x[3.7,5] 让给楼梯井，用护栏封边（否则墙会横穿斜坡，二层也下不来）
    wall(nav, M_INT, Vector3(2, 0, 3), Vector3(3.7, 0, 3), 3.2, 6.2, 0.12, [
        {"center": Vector3(3.2, 0, 3), "width": 1.05, "y0": 3.2, "y1": 5.3},   # 1.05：门洞东沿 3.725 必须窄于主梯井沿 3.7+0.375 侵蚀带——此门不能加宽（2026-10-13）
    ])
    wall(nav, M_INT, Vector3(5, 0, 3), Vector3(5.5, 0, 3), 3.2, 6.2, 0.12)
    # I：次卧A | 次卧B（x=5.5）
    wall(nav, M_INT, Vector3(5.5, 0, -6), Vector3(5.5, 0, 3), 3.2, 6.2, 0.12)
    # J：次卧B | 走廊（z=3, x[5.5,9]），门洞 x=7
    wall(nav, M_INT, Vector3(5.5, 0, 3), Vector3(9, 0, 3), 3.2, 6.2, 0.12, [
        {"center": Vector3(7, 0, 3), "width": 1.4, "y0": 3.2, "y1": 5.3},
    ])

    # ---- 地下室 ----
    # K：大厅 | 酒窖（x=-2.5），门洞 z=0
    # 门洞 1.2m（2026-10-13）：0.9m 减去两侧墙面的侵蚀半径（0.375×2）只剩 0.15m，
    # 边际翻转—— west 半个地下室时通时不通。1.2m 是全宅内门的统一宽度。
    wall(nav, M_CONC, Vector3(-2.5, 0, -6), Vector3(-2.5, 0, 6), -2.6, 0, 0.12, [
        {"center": Vector3(-2.5, 0, 0), "width": 1.4, "y0": -2.6, "y1": -0.5},
    ])
    # L：酒窖 | 储藏（z=2, x[-6,-2.5]），门洞 x=-4（同上加宽到 1.2）
    wall(nav, M_CONC, Vector3(-6, 0, 2), Vector3(-2.5, 0, 2), -2.6, 0, 0.12, [
        {"center": Vector3(-4, 0, 2), "width": 1.4, "y0": -2.6, "y1": -0.5},
    ])


# ============================================================
#  楼梯（两处：主楼梯一层→二层；走廊→地下室）
# ============================================================

static func _stairs(nav: Node3D) -> void:
    var wood := Effects.mat(M_WOOD_D)
    var rail := Effects.mat(M_WOOD)
    var ramp_t := 0.24      # 斜坡碰撞厚度


    # ---- 主楼梯：直跑 x[3.7,5]，z 5.8(y0) → 1.5(y3.2) ----
    # 梯段从 z=5.3 起（不是 5.8）：留出半米踏步平台，否则坡底被外墙挤死、上不去
    const Z_BOTTOM := 5.3
    const Z_TOP := 1.5
    var run_len := Z_BOTTOM - Z_TOP
    var rise := 3.2
    var angle := atan2(rise, run_len)
    var slope_len := sqrt(run_len * run_len + rise * rise)
    # 梯口必须与落地齐平：端头盖的最高点比盒子中线高出「半长×sin ＋ 半厚×cos」，
    # 中心就要按这个数压回去。高出地面一点就是 12cm、50° 的坎 —— 超过 CharacterBody3D
    # 45° 的坡上限会被当成墙，AI 上二楼后在楼梯口顶到自救上限（实测最长 1.4s，
    # 现场「脚下平地、射线前面没东西」就是因为坎矮过 0.35m 的胯部射线）；
    # 低于地面则是竖直台阶，上坡的人也一步都迈不上来。
    var lip := (slope_len + 0.3) * 0.5 * sin(angle) + ramp_t * 0.5 * cos(angle)
    var ramp := _box_body(nav, wood, Vector3(1.3, ramp_t, slope_len + 0.3), Vector3(4.35, rise - lip, (Z_TOP + Z_BOTTOM) * 0.5), 0.0, "wood")
    ramp.rotation.x = angle
    var steps := 14
    for i in steps:
        var t := (i + 0.5) / float(steps)
        _box_visual(nav, wood, Vector3(1.3, 0.09, run_len / steps * 0.9),
                Vector3(4.35, rise * t - 0.06, Z_BOTTOM - run_len * t))
    # 西侧不再立栏杆：坡面本身就是实心斜面，而扶手下端会悬在梯脚 0.95m 处堵住入口
    # 二层井口两侧护栏：立在**洞沿**（x=3.19/5.51）而不是梯沿 —— 原来贴着梯沿且
    # y[3.2,4.15] 正好在梯顶的胶囊高度带里，把 1.3m 梯面的行走带侵蚀到 0.39m，
    # 导航时通时断（烘焙的边际翻转）。挪到洞沿后距梯沿 0.55m，侵蚀够不着梯面；
    # z=1.5 一侧留作上梯出口，不能拦。
    # 二层井口两侧护栏：贴梯沿（x=3.74/4.96）——2026-10-13 曾挪到洞沿 3.19/5.51，
    # 结果西栏穿过次卧A门洞的侵蚀带、把门通道啃断（AI 绕主楼梯坠井超时），回退。
    # 主梯 west 侧的 nav 依赖踏步与地板的潜入式齐平融合（见 _stairs 注释）。
    _box_body(nav, rail, Vector3(0.08, 0.95, 3.2), Vector3(3.74, 3.68, 3.1))
    _box_body(nav, rail, Vector3(0.08, 0.95, 3.2), Vector3(4.96, 3.68, 3.1))

    # ---- 地下室楼梯：直跑 x[2.5,3.7]，z -1.5(y0) → -5.7(y-2.6) ----
    # 2026-10-13 三处：① 1F 楼板洞 x[2.5,3.7] 加边距到 x[2.2,4.0]（同主楼梯的侵蚀坑）；
    # ② run 4.5 → 4.2：原梯底端头盖（斜板比行程长 0.3）插进地下室南墙 z=-6 里，
    #    底部 0.5m 被墙挡住，导航下到一半断链；改 z=-5.7 落在地板上，离墙 0.3m；
    # ③ 东侧栏柱/扶手从 x=3.64（梯面正中偏东）挪到 x=3.78（梯沿外）。
    var run_len2 := 4.2
    var rise2 := 2.6
    var angle2 := atan2(rise2, run_len2)
    var slope_len2 := sqrt(run_len2 * run_len2 + rise2 * rise2)
    var lip2 := (slope_len2 + 0.3) * 0.5 * sin(angle2) + ramp_t * 0.5 * cos(angle2)
    var ramp2 := _box_body(nav, wood, Vector3(1.2, ramp_t, slope_len2 + 0.3), Vector3(3.1, 0.0 - lip2, -3.6), 0.0, "wood")
    ramp2.rotation.x = -angle2
    var steps2 := 10
    for i in steps2:
        var t := (i + 0.5) / float(steps2)
        _box_visual(nav, wood, Vector3(1.2, 0.09, run_len2 / steps2 * 0.9),
                Vector3(3.1, -rise2 * t - 0.06, -1.5 - run_len2 * t))
    # 侧栏（东侧，x=3.78 在梯沿 x=3.7 之外——原 3.64 立在梯面上，行走带被吃掉 0.14m）
    for i in 5:
        var t := (i + 0.5) / 5.0
        _box_body(nav, rail, Vector3(0.06, 0.9, 0.06),
                Vector3(3.78, -rise2 * t + 0.45, -1.5 - run_len2 * t))
    var hand2 := _box_body(nav, rail, Vector3(0.08, 0.08, slope_len2), Vector3(3.78, -rise2 * 0.5 + 0.92, -3.6))
    hand2.rotation.x = -angle2

    # ---- 阁楼楼梯：直跑从二层（z=5.5, y=3.2）到阁楼（z=2.0, y=6.2 齐平）----
    # 沿 z 向北跑 3.5m，升 3.0m，坡度 40.6°（< agent_max_slope 50°）。
    # 2026-10-13 两处改动：① x 2.0 → -4.0 —— 坡屋顶西高东低（y = 9.4 - 0.152(x+12)），
    #   梯口在 x=2 时屋顶只剩 7.27m，距阁楼地板 1.07m 站不住人；x=-4 屋顶 8.18m，
    #   落点净空 1.98m 才够 1.75m 的 agent_height。② RISE 2.8 → 3.0：梯顶原本比
    #   阁楼地板低 0.2m，差的就是这口气（与商场消防梯同一坑）。
    # RUN 3.5：梯顶（y=6.2）恰在洞沿 z=2.0，斜板端头再向北潜入地板条**下方** 0.15m ——
    # 与商场同款"潜入式齐平"：端头与楼板顶面共面融合，没有侧壁可侵蚀。
    # （若让梯顶戳出洞沿，尖端凸出地板条上表面 0.1~0.3m，洞沿侧壁的侵蚀会把
    #   梯顶与地板的连接啃断 —— 实测 2026-10-13。）
    const ATTIC_RUN := 3.5
    const ATTIC_RISE := 3.0
    var attic_angle := atan2(ATTIC_RISE, ATTIC_RUN)  # 40.6°
    var attic_slope_len := sqrt(ATTIC_RUN * ATTIC_RUN + ATTIC_RISE * ATTIC_RISE)
    var attic_lip := (attic_slope_len + 0.3) * 0.5 * sin(attic_angle) + ramp_t * 0.5 * cos(attic_angle)
    var attic_steps := 14
    var attic_mid_z := (5.5 + 2.0) * 0.5  # 梯段中心 z=3.75
    # 斜板端头（洞口 z=2.0 入口端与 z=5.5 出口端与二层地板/阁楼地板齐平）
    var attic_ramp := _box_body(nav, wood, Vector3(1.3, ramp_t, attic_slope_len + 0.3),
            Vector3(-5.0, 6.2 - attic_lip, attic_mid_z), 0.0, "wood")
    attic_ramp.rotation.x = attic_angle
    for i in attic_steps:
        var t := (i + 0.5) / float(attic_steps)
        # 踏步在 (z=5.5, 3.2) 到 (z=2.0, 6.2) 沿 z 走 -3.5m,沿 y 升 +3.0m（视觉，不碰 nav）
        _box_visual(nav, wood, Vector3(1.3, 0.09, ATTIC_RUN / attic_steps * 0.9),
                Vector3(-5.0, 3.2 + ATTIC_RISE * t - 0.06, 5.5 - ATTIC_RUN * t))
    # 西侧扶手改**视觉件**：梯井洞只有 2.4m 宽，实体栏贴着 1.3m 梯沿立会把行走带
    # 侵蚀到不足 0.75m（主楼梯踩过的坑）——阁楼扶手只求看着像，不参与碰撞。
    _box_visual(nav, rail, Vector3(0.08, 0.95, ATTIC_RUN),
            Vector3(-5.61, 3.2 + ATTIC_RISE * 0.5 + 0.4, 5.5 - ATTIC_RUN * 0.5))
    # 东侧扶手（沿梯段 z=2.0~5.5 中段）


# ============================================================
#  家具（兼掩体）
# ============================================================

## 按规格名摆一件套件里的家具：尺寸与材质全部取自 furniture_kit 的表，
## 节点上留一个 `kit` meta —— 回归据此审计「这屋里的盒子是不是都从套件来的」，
## 素材替换期要换成真模型，改的也只是这张表。
static func _kit_at(parent: Node3D, key: String, pos: Vector3, rot_y: float = 0.0) -> Node3D:
    var sp: Dictionary = Kit.spec(key)
    if sp.is_empty():
        push_error("家具套件里没有规格「%s」（表在 scripts/world/furniture_kit.gd）" % key)
        return null
    var mat: Material = Kit.mat_of(sp)
    var node: Node3D = null
    match Kit.shape_of(sp):
        "cyl":
            node = _cylinder_body(parent, mat, Kit.radius_of(sp), Kit.height_of(sp), pos)
        "sphere":
            node = _sphere_visual(parent, mat, Kit.radius_of(sp), pos)
        _:
            if Kit.is_visual(sp):
                node = _box_visual(parent, mat, Kit.size_of(sp), pos, rot_y)
            else:
                node = _box_body(parent, mat, Kit.size_of(sp), pos, rot_y, Kit.surf_of(sp))
    node.set_meta("kit", key)
    return node


## rows 的每一行是 [规格名, 中心坐标] 或 [规格名, 中心坐标, 绕 Y 角度]
static func _kit_rows(parent: Node3D, rows: Array) -> void:
    for r in rows:
        var row: Array = r
        var rot := 0.0
        if row.size() > 2:
            rot = float(row[2])
        _kit_at(parent, String(row[0]), row[1] as Vector3, rot)


static func _furniture(nav: Node3D) -> void:
    # ---- 客厅 ----
    _kit_rows(nav, [
        ["sofa_l", Vector3(-5.6, 0.375, 1.2)],
        ["sofa_s", Vector3(-7.3, 0.375, -0.5)],
        ["table_coffee", Vector3(-5.5, 0.21, -0.4)],
        ["tv_stand", Vector3(-5.9, 0.25, -2.5)],
        ["tv_screen", Vector3(-5.95, 1.05, -2.5)],
        ["rug", Vector3(-5.8, 0.012, -0.2)],
        ["dresser", Vector3(-2.9, 0.45, 4.8)],
        ["stand_tall", Vector3(-8.6, 0.85, 4.2)],
    ])

    # ---- 厨房（x[5,9] 南段）----
    _kit_rows(nav, [
        ["island", Vector3(6.9, 0.475, 1.4)],
        ["counter", Vector3(7.1, 0.45, 5.5)],
        ["fridge", Vector3(8.5, 0.925, 4.2)],
        ["cabinet_wall", Vector3(7.1, 2.0, 5.6)],
    ])

    # ---- 餐厅（北段）----
    _kit_rows(nav, [
        ["table_dining", Vector3(7, 0.39, -2.8)],
        ["stool", Vector3(6.1, 0.23, -3.3)],
        ["stool", Vector3(6.1, 0.23, -2.3)],
        ["stool", Vector3(7.9, 0.23, -3.3)],
        ["stool", Vector3(7.9, 0.23, -2.3)],
    ])

    # ---- 玄关 / 走廊 ----
    _kit_rows(nav, [
        ["shoe_cabinet", Vector3(-1.6, 0.425, 5.6)],
        ["console", Vector3(-0.9, 0.45, -5.5)],
        ["box_low", Vector3(1.6, 0.275, 4.6)],
        ["box_hi", Vector3(1.55, 0.75, 4.7)],
    ])

    # ---- 储藏室（x[-12,-6.8] × z[-6,-3]，5.2m × 3m = 15.6m²）----
    # 西扩 3m 后（Step 1+3 合并效果）：西墙中段实墙区（z[-1.3,1.3]）放 crate_wood 当大掩体，
    # 西北角 box_mid 顶墙角，南侧 drum 玩家进门立刻有掩体可蹲。
    # 西外墙 x=-12 厚 0.25m（内沿 x=-11.875），西墙家具 x=-11.3 留 0.575m 间距
    _kit_rows(nav, [
        ["crate_wood", Vector3(-11.3, 0.4, 0.0)],     # 西墙中段（避开 z=-2 / z=2 两个 1.4m 窗，z∈[-1.3,1.3] 实墙区）
        ["box_mid", Vector3(-11.3, 0.35, -5.5)],      # 西北角（贴西墙 0.575m + 贴北墙 0.4m）
        ["drum", Vector3(-8.85, 0.45, -3.5)],         # 门口西侧（原来在 x=-8.3：体检实测把客厅→储藏室那道门的洞内带宽压到 0，玩家挤不进去。挪到洞西沿外 0.4m，进门照样能蹲）
        ["box_low", Vector3(-10.5, 0.275, -3.5)],     # 储藏室南段增一件矮箱，造景兼掩体
    ])

    # ---- 书房（x[-12,-6.8] × z[-3,0] = 5.2m × 3m = 15.6m²）----
    # 西墙 z[-2.7,-1.3] 是窗，z[-1.3,0] 段实墙；东端 x=-6.8 z[-3,0] 段无墙（与客厅连）
    # desk + bookshelf 贴西墙（x=-11.3 距内墙 0.575m），矮箱在东端造景
    # cover 家具：desk（1.4m 沿 X,cover）；bookshelf 不算 cover，仅造景
    _kit_rows(nav, [
        ["desk", Vector3(-11.3, 0.375, -1.0)],       # 贴西墙中段（z=-1 避开 z=-2 窗 0.5m+）
        ["bookshelf", Vector3(-11.3, 0.9, -2.5)],     # 贴西墙 z=-2.5（z=-2 窗北边 0.5m,非 cover 造景）
        ["box_low", Vector3(-7.0, 0.275, -1.0)],      # 东端靠客厅开口（造景,非 cover）
    ])

    # ---- 健身房（x[-12,-6.8] × z[0,6] = 5.2m × 6m = 31.2m²）----
    # 西墙 z[1.3,2.7] 是 z=2 窗；workbench 2.2m 长沿 X，挪 z=4 错开窗
    # cover 家具：workbench（cover）、crate_wood（cover）；drum 非 cover，仅造景
    _kit_rows(nav, [
        ["workbench", Vector3(-9.4, 0.425, 4.0)],     # 中段（z=4 错开 z=2 窗 0.7m+,长边沿 X 2.2m,cover）
        ["crate_wood", Vector3(-11.25, 0.4, 1.0)],   # 西墙 z=1 段（实墙区,1m 沿 X,cover）
        ["drum", Vector3(-11.3, 0.45, 5.0)],         # 西墙南段 z=5（靠南外墙 1m,非 cover 造景）
    ])

    # ---- 主卧 ----
    _kit_rows(nav, [
        ["bed_double", Vector3(-6, 3.375, -2.2)],
        ["mattress_double", Vector3(-6, 3.66, -2.2)],
        ["pillow", Vector3(-6.5, 3.82, -2.8)],
        ["pillow", Vector3(-5.5, 3.82, -2.8)],
        ["nightstand", Vector3(-7.5, 3.45, -3.2)],
        ["nightstand", Vector3(-4.5, 3.45, -3.2)],
        ["wardrobe", Vector3(-8.6, 4.3, 1.2)],
        ["bureau", Vector3(-4.2, 3.6, 0.8)],
    ])

    # ---- 次卧A ----
    _kit_rows(nav, [
        ["bed_single", Vector3(3.1, 3.36, -4.4)],
        ["mattress_single", Vector3(3.1, 3.61, -4.4)],
        ["desk", Vector3(4.6, 3.575, -5.2)],
        ["bookshelf", Vector3(5.2, 4.1, -2.2)],
    ])

    # ---- 次卧B ----
    _kit_rows(nav, [
        ["bed_queen", Vector3(7.3, 3.375, -3.6)],
        ["mattress_queen", Vector3(7.3, 3.65, -3.6)],
        ["chest", Vector3(8.4, 3.5, -0.6)],
        ["desk_small", Vector3(6.2, 3.575, -0.5)],
    ])

    # ---- 卫生间 ----
    _kit_rows(nav, [
        ["vanity", Vector3(-1.2, 3.475, -5.2)],
        ["toilet", Vector3(1.4, 3.625, -5.3)],
        ["washbowl", Vector3(-1.9, 3.45, 2.2)],
    ])

    # ---- 地下室 ----
    # 酒架三件顶面齐平、越往里越矮；酒瓶摆在架子前的地面上方。
    _kit_rows(nav, [
        ["rack_tall", Vector3(-5.6, -1.65, -3.5)],
        ["rack_mid", Vector3(-5.6, -1.4, -3.5)],
        ["rack_low", Vector3(-5.6, -1.15, -3.5)],
        ["bottle", Vector3(-5.5, -1.9, -4.4)],
        ["bottle", Vector3(-5.5, -1.28, -4.1)],
        ["bottle", Vector3(-5.5, -0.66, -3.8)],
        ["crate_wood", Vector3(-4.8, -2.2, 1.0)],
        ["crate_wood_s", Vector3(-4.8, -1.5, 0.9)],
        ["boiler", Vector3(5.2, -1.75, 4.8)],
        ["workbench", Vector3(3.5, -2.175, 0.5)],
        ["box_mid", Vector3(-5.2, -2.25, -4.9)],
    ])

    # ---- 车库 ----
    # 车身原来写在 z=4.6：车是 4.4×1.9 横着停的（长边沿 X），z=4.6 让车身南沿到 5.55，
    # 而车库南墙那道 3m 宽卷帘洞口的内皮在 z=5.875 —— 中间只剩 0.325m，
    # 玩家胶囊 0.68、导航可走间隙 0.75 双双不够，等于**车停在门口把车库唯一的大开口堵死**
    # （体检实测：门里/门外 (8.3,3.0)/(9.7,3.0) 与车库全部掩体点正反都走不到）。
    # 胎在 z=2.6/4.2，两轮中线正好 3.4 ⇒ 车身本就该在 z=3.4，这是抄坐标时的错，不是设计。
    # 2026-10-11 体检：车身西沿正好落在 x=10.0，而西侧那道人行门 (9,0,3.58) 的「门外 1m」探针
    # 就在 x=10.0 —— 门一开就顶在车侧（swing 也撞）。整组往东挪 0.5m 让开门带，
    # 卷帘洞口（南墙 z=5.875 内皮）与车南沿的距离由 1.525m 变 1.525m（z 没动，不受影响）。
    # 2026-10-13：车头改成朝北（沿 Z 停，rot 90°）—— 原来沿 X 停时车身 x[10.5,14.9]，
    # 西侧过道（车身 → 房东墙）只剩 1.0m，侵蚀后 0.625m < 0.75m，车库内部从卷帘口
    # 进不去（诊断实测卷帘内可达、工作间哨位不可达）。沿 Z 停 x[12.85,14.75]，
    # 西侧过道 3.35m，卷帘口（x[10.5,13.5]）还剩 2.35m 可走。
    _kit_rows(nav, [
        ["car_body", Vector3(13.8, 0.605, 3.4), PI * 0.5],
        ["car_top", Vector3(13.8, 1.2, 3.4), PI * 0.5],
        ["tire", Vector3(13.1, 0.33, 1.9)],
        ["tire", Vector3(13.1, 0.33, 4.9)],
        ["tire", Vector3(14.5, 0.33, 1.9)],
        ["tire", Vector3(14.5, 0.33, 4.9)],
        ["rack_wide", Vector3(14.5, 0.9, 1.2), PI * 0.5],
        ["drum", Vector3(10.2, 0.45, 5.3)],
    ])

    # ---- 工作间（x[9.5,13] × z[0,2]，3.5m × 2m = 7m²）----
    # SPAWN[12] 起始 (12.4, 1.6) + 巡逻点 (11, 1) 都在工作间内,navmesh 必须让它们连通到门洞
    # cover 家具只剩 workbench（贴工作间东北角 z∈[0.25,0.95],避开 SPAWN 巡逻 z=1）
    # 2026-10-11 体检：门口 (9.5,0,2) 的「门里 1m」被一只油桶 + 一张凳子占死（这房间只有 3.5×2m，
    # 桶与凳都标着「造景,非 cover」）—— 挪到哪儿都还会撞别的东西，直接撤掉这两件装饰。
    # 2026-10-13：工作台挪出工作间 —— 房间进深只有 2m，0.7m 深的工作台贴北墙后，
    # 南侧行走带剩 1.05m，再被两面侵蚀只剩 0.24m < 0.75m，工作间内部 nav 成死区
    # （诊断实测：门口可达、哨位不可达）。工作台挪到车库东南角（ cover 还在库里），
    # 工作间留空给 SPAWN[12] 巡逻。
    _kit_rows(nav, [
        ["workbench", Vector3(10.5, 0.425, -15.2)],  # 北院（集装箱旁的户外工作台；车库内已被车占满）
        ["stool", Vector3(9.55, 0.23, 5.2)],         # 车库南段西南角（造景）
    ])


# ============================================================
#  院子装饰
# ============================================================

static func _yard_props(nav: Node3D, root: Node3D) -> void:
    # 树（圆柱干 + 球冠）：干走套件的 cyl，冠是纯视觉的球
    for tp in [Vector3(-11, 0, 11), Vector3(6, 0, 12), Vector3(-11, 0, -11), Vector3(11, 0, -11), Vector3(-8, 0, -12.5), Vector3(8.5, 0, -11)]:
        _kit_at(nav, "tree_trunk", Vector3(tp.x, 1.3, tp.z))
        _kit_at(nav, "tree_crown", Vector3(tp.x, 3.6, tp.z))

    # 后院树篱（掩体）+ patio + 泳池（池沿与水面）+ 信箱 + 车库外油桶
    # 货箱阵里 y 一律取「尺寸高的一半」＝坐在地上；深浅两色按位置棋盘交错。
    _kit_rows(nav, [
        ["hedge", Vector3(-6.5, 0.575, -12.5)],
        ["patio", Vector3(-4, 0.02, -8.4)],
        ["pool_rim", Vector3(-4.5, 0.425, -10.5)],
        ["pool_water", Vector3(-4.5, 0.06, -10.5)],
        ["post", Vector3(4.2, 0.5, 15.4)],
        ["mailbox", Vector3(4.2, 1.15, 15.4)],
        ["drum", Vector3(15.6, 0.45, 7.2)],
        ["crate_l_d", Vector3(10.5, 0.55, -8.6)],
        ["crate_l", Vector3(11.8, 0.55, -9.8)],
        ["crate_l", Vector3(13.3, 0.55, -8.9)],
        ["crate_m", Vector3(11.2, 0.5, -8.8)],
        ["crate_xl", Vector3(13.5, 0.6, -11.4)],
        ["crate_s", Vector3(9.5, 0.5, -10.9)],
        ["crate_s", Vector3(9.3, 0.5, -12.6)],
        ["crate_l_d", Vector3(14.6, 0.55, -13.2)],
        ["container", Vector3(12.4, 1.25, -13.6)],        # 集装箱体（大掩体）
        ["pillar", Vector3(-2.6, 1.2, 7.6)],              # 前门廊立柱
        ["pillar", Vector3(2.6, 1.2, 7.6)],
        ["canopy", Vector3(0, 2.5, 6.7)],                 # 顶棚
        ["path_slab", Vector3(0, 0.03, 7.2)],             # 门前步道
    ])


static func _cylinder_body(parent: Node3D, mat: Material, radius: float, height: float, pos: Vector3) -> StaticBody3D:
    var body := StaticBody3D.new()
    body.collision_layer = 1
    body.collision_mask = 0
    var mi := MeshInstance3D.new()
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = height
    mi.mesh = mesh
    mi.material_override = mat
    body.add_child(mi)
    var shape := CollisionShape3D.new()
    var cs := CylinderShape3D.new()
    cs.radius = radius
    cs.height = height
    shape.shape = cs
    body.add_child(shape)
    parent.add_child(body)
    body.position = pos
    return body


static func _sphere_visual(parent: Node3D, mat: Material, radius: float, pos: Vector3) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var mesh := SphereMesh.new()
    mesh.radius = radius
    mesh.height = radius * 2.0
    mi.mesh = mesh
    mi.material_override = mat
    parent.add_child(mi)
    mi.position = pos
    return mi


# ============================================================
#  门（挂 root 下，不参与 navmesh —— AI 走到门前自动开）
# ============================================================

static func _doors(root: Node3D) -> void:
    var dp := Node3D.new()
    dp.name = "Doors"
    root.add_child(dp)
    # 一律按"墙洞中心"给位，铰链偏移由 _door_at 负责；y 传该层地面标高
    _door_at(dp, Vector3(0, 0, 6), 1.4, "x", 0.0, 1.0)        # 前门 → 玄关
    _door_at(dp, Vector3(2, 0, -6), 1.4, "x", 0.0, -1.0)      # 后门 → 餐厅
    _door_at(dp, Vector3(9, 0, 3), 1.4, "z", 0.0, -1.0)       # 厨房 → 车库
    _door_at(dp, Vector3(10.1, 0, 2), 1.4, "x", 0.0, 1.0)         # 车库中段 → 工作间（洞随门宽东移 0.1）
    _door_at(dp, Vector3(0, 0, 1.5), 1.4, "x", 0.0, 1.0)        # 玄关 → 走廊（玄关北扩 1.5m，门洞跟着墙 C 挪到 z=1.5）
    _door_at(dp, Vector3(-2.5, 0, 0.5), 1.4, "z", 0.0, -1.0)  # 走廊 → 客厅
    _door_at(dp, Vector3(5, 0, 0), 1.4, "z", 0.0, -1.0)       # 走廊 → 厨房
    _door_at(dp, Vector3(-7.9, 0, -3), 1.4, "x", 0.0, 1.0, true)   # 客厅 → 储藏室（锁着）
    _door_at(dp, Vector3(-9.4, 0, 0), 1.4, "x", 0.0, 1.0)            # 书房 → 健身房（西翼新门，居中开）
    _door_at(dp, Vector3(-2.5, 0, 4.2), 1.4, "z", 3.2, -1.0)  # 二层走廊 → 主卧
    _door_at(dp, Vector3(0.5, 0, 3), 1.4, "x", 3.2, -1.0)     # 二层走廊 → 卫生间
    _door_at(dp, Vector3(3.2, 0, 3), 1.05, "x", 3.2, -1.0)     # 二层走廊 → 次卧A
    _door_at(dp, Vector3(7, 0, 3), 1.4, "x", 3.2, -1.0, true)   # 二层走廊 → 次卧B（锁着）


## 按墙洞中心放一扇关门。axis="x" 表示所在墙沿 X 走，"z" 表示沿 Z 走。
static func _door_at(dp: Node, center: Vector3, width: float, axis: String, y: float, open_sign: float, is_locked: bool = false) -> void:
    var rot := 0.0 if axis == "x" else deg_to_rad(90.0)
    # Door 的门板从铰链沿局部 +X 展开，所以铰链要退半个门宽（+90° 时展开方向是 -Z）
    var hinge := center + (Vector3(-width * 0.5, y, 0) if axis == "x" else Vector3(0, y, width * 0.5))
    Door.create(dp, hinge, width, rot, open_sign, is_locked)


# ============================================================
#  灯光
# ============================================================

static func _lights(root: Node3D) -> void:
    _omni(root, Vector3(0, 2.6, 4.5), Color(1.0, 0.8, 0.55), 1.1, 7.0)     # 玄关
    _omni(root, Vector3(-7, 8.0, -3.0), Color(1.0, 0.7, 0.45), 0.5, 4.5)   # 阁楼卧室（斜屋顶下,头顶 8.64m 挂 y=8.0 灯）
    _omni(root, Vector3(-9.4, 2.6, -1.5), Color(1.0, 0.85, 0.7), 0.7, 5.0) # 书房（西翼新加，书房中段）
    _omni(root, Vector3(-9.4, 2.6, 3.0), Color(1.0, 0.85, 0.7), 0.9, 6.5)  # 健身房（西翼新加，健身房中段）
    _omni(root, Vector3(-8.4, 1.9, 4.0), Color(1.0, 0.75, 0.5), 1.3, 7.5)  # 客厅落地灯
    _omni(root, Vector3(-5.9, 1.1, -2.5), Color(0.4, 0.6, 1.0), 0.5, 4.0)  # 电视蓝光
    _omni(root, Vector3(7, 2.6, 3), Color(0.95, 0.95, 1.0), 1.0, 6.5)     # 厨房
    _omni(root, Vector3(7, 2.5, -2.8), Color(1.0, 0.8, 0.5), 0.9, 5.5)    # 餐厅吊灯
    _omni(root, Vector3(1, 2.6, 0), Color(1.0, 0.85, 0.6), 0.7, 6.0)      # 走廊
    _omni(root, Vector3(4.4, 2.8, 3.5), Color(1.0, 0.85, 0.6), 0.7, 5.0)  # 楼梯间
    _omni(root, Vector3(-6, 5.5, -1), Color(1.0, 0.7, 0.45), 0.8, 6.0)    # 主卧
    _omni(root, Vector3(3.8, 5.5, -1.5), Color(1.0, 0.85, 0.6), 0.6, 5.5) # 次卧A
    _omni(root, Vector3(7, 5.5, -2), Color(1.0, 0.85, 0.6), 0.6, 5.5)     # 次卧B
    _omni(root, Vector3(1, 5.5, 4.5), Color(1.0, 0.85, 0.6), 0.5, 6.0)    # 二层走廊
    _omni(root, Vector3(0, 5.5, -1), Color(0.8, 0.9, 1.0), 0.35, 4.0)     # 卫生间
    _omni(root, Vector3(0, -0.2, 0), Color(1.0, 0.3, 0.2), 0.8, 8.0)      # 地下室大厅（红）
    _omni(root, Vector3(-4.5, -1.0, -2.5), Color(1.0, 0.65, 0.3), 0.6, 5.0) # 酒窖
    _omni(root, Vector3(3.5, -0.9, 0.5), Color(1.0, 0.9, 0.75), 0.5, 4.5)  # 工作台
    # 车库（闪烁）
    var garage := _omni(root, Vector3(12, 2.5, 3), Color(0.95, 0.93, 0.85), 1.1, 7.5)
    _omni(root, Vector3(11, 2.5, 1.5), Color(1.0, 0.95, 0.85), 0.6, 4.0)    # 工作间
    var tw := root.create_tween().set_loops()
    tw.tween_property(garage, "light_energy", 0.12, 0.07)
    tw.tween_property(garage, "light_energy", 1.1, 0.05)
    tw.tween_property(garage, "light_energy", 0.4, 0.1)
    tw.tween_property(garage, "light_energy", 1.15, 0.14)
    # 院子
    _omni(root, Vector3(2.6, 3.0, 7.6), Color(1.0, 0.75, 0.45), 1.4, 9.0)   # 门前路灯
    _omni(root, Vector3(-5, 2.6, -8), Color(1.0, 0.78, 0.5), 1.0, 8.0)     # 后院灯
    var pole := Effects.mat(M_WOOD_D)
    _box_visual(root, pole, Vector3(0.12, 3.0, 0.12), Vector3(2.6, 1.5, 7.6))
    _box_visual(root, pole, Vector3(0.12, 2.6, 0.12), Vector3(-5, 1.3, -8))


static func _omni(root: Node3D, pos: Vector3, color: Color, energy: float, range_: float) -> OmniLight3D:
    var l := OmniLight3D.new()
    l.light_color = color
    l.light_energy = energy
    l.omni_range = range_
    l.shadow_enabled = false
    l.light_specular = 0.3
    # 归进这个组的灯由 LightBudget 按离镜头远近轮流开关，不是全凭玩家看得见与否
    l.add_to_group("villa_lights")
    root.add_child(l)
    l.position = pos
    return l


# ============================================================
#  掩体点（Node3D + meta normal 朝开阔方向）
# ============================================================

static func _cover_points(root: Node3D) -> void:
    var holder := Node3D.new()
    holder.name = "CoverPoints"
    root.add_child(holder)
    var defs := [
        [Vector3(-5.6, 0, 0.1), Vector3(0, 0, -1)],      # 沙发后
        [Vector3(-7.3, 0, 0.6), Vector3(1, 0, 0)],        # 短沙发侧
        [Vector3(7, 0, 2.6), Vector3(0, 0, -1)],         # 岛台北
        [Vector3(5.65, 0, -2.8), Vector3(0, 0, 1)],        # 餐桌南
        [Vector3(-1.0, 0, 4.9), Vector3(0, 0, 1)],       # 鞋柜前
        [Vector3(0.2, 0, -5.5), Vector3(-1, 0, 0)],      # 走廊边柜东（贴着边柜东侧：柜子横在 -x 那侧，挡西面来的枪线）
        [Vector3(-10.2, 0, -1.0), Vector3(1, 0, 0)],     # 书房桌东（desk 东沿 -10.6,东侧 0.4m,挡西面窗的枪线）
        [Vector3(-10.25, 0, 1.0), Vector3(1, 0, 0)],    # 健身房跳箱东（crate_wood 东沿 -10.75,东侧 0.5m,挡西墙窗的枪线）
        [Vector3(-7.8, 0, 4.0), Vector3(-1, 0, 0)],      # 健身房工作台东（workbench 东沿 -8.3,东侧 0.5m,挡西面来的枪线）
        [Vector3(-6, 3.2, -1.1), Vector3(0, 0, 1)],      # 床尾（主卧）
        [Vector3(-7.4, 3.2, 1.2), Vector3(1, 0, 0)],     # 衣柜东
        [Vector3(4.6, 3.2, -4.7), Vector3(0, 0, 1)],      # 书桌前（次卧A）
        [Vector3(8.3, 3.2, -3.6), Vector3(-1, 0, 0)],     # 床侧（次卧B）
        [Vector3(11.4, 0, 4.65), Vector3(0, 0, 1)],         # 车尾南侧（车库；车身 z[2.45,4.35]，原来写 3.2 时车在 4.6，车挪回来这点就埋进车肚了）
        [Vector3(10.8, 0, 3.4), Vector3(1, 0, 0)],       # 车西侧过道（2026-10-13 车改沿 Z 停 x[12.85,14.75]，原车南点埋进车肚）
        [Vector3(10.5, 0, -14.3), Vector3(0, 0, 1)],    # 北院工作台北（workbench 挪到北院 (10.5,-15.2)）
        [Vector3(-7.55, 0, -10.3), Vector3(0, 0, 1)],     # 树篱后（后院）
        [Vector3(-4.5, 0, -8.3), Vector3(0, 0, 1)],       # 泳池沿
        [Vector3(-4.9, -2.6, -2.8), Vector3(1, 0, 0)],    # 酒架东
        [Vector3(5.35, -2.6, 4.0), Vector3(-1, 0, 0)],     # 锅炉西
        [Vector3(3.5, -2.6, -0.35), Vector3(0, 0, -1)],    # 工作台北
        [Vector3(-4.8, -2.6, 0.2), Vector3(0, 0, 1)],     # 木箱南
        [Vector3(11.8, 0, -7.9), Vector3(0, 0, 1)],      # 货箱阵北
        [Vector3(11.95, 0, -11.2), Vector3(-1, 0, 0)],     # 货箱阵东
        [Vector3(9.6, 0, -11.85), Vector3(0, 0, -1)],     # 货箱阵南
    ]
    for d in defs:
        var cp := Node3D.new()
        cp.add_to_group("cover_points")
        holder.add_child(cp)
        cp.position = d[0]
        cp.set_meta("normal", d[1])


# ============================================================
#  敌人生成（16 选 12，seed 决定布点；类型：7 步枪 + 3 冲锋 + 2 狙击）
# ============================================================

const ENEMY_COUNT := 12
## 玩家着陆区半径：以内不放哨，否则开局贴脸一个敌人，必死
const LANDING_SAFE := 9.0
## 没传难度表时的默认排布。这一组数**必须**与 `GameState.DIFF_PLAN[标准]` 一字不差，
## 回归里钉着这条：接难度系统不等于顺手把默认强度重平衡一遍。
const ENEMY_PLAN_STD := {"enemies": 12, "marksmen": 2, "rush": 3}


## 本局用哪些哨位（打乱后的顺序，前 ENEMY_COUNT 个生效）。
## 单独抽成纯函数是为了让回归测试能直接问「换个种子，布点真的会变吗」，
## 不必为了验证随机性重开一整局；自己带 RNG，不碰全局随机序列。
static func enemy_pick(sd: int) -> Array[int]:
    var indices: Array[int] = []
    for i in SPAWNS.size():
        if (SPAWNS[i]["pos"] as Vector3).distance_to(PLAYER_ENTRY) > LANDING_SAFE:
            indices.append(i)
    var rng := RandomNumberGenerator.new()
    rng.seed = sd
    for i in range(indices.size() - 1, 0, -1):
        var j := rng.randi_range(0, i)
        var tmp := indices[i]
        indices[i] = indices[j]
        indices[j] = tmp
    return indices


## 类型怎么摊：狙击手优先二楼（y≈3.3 的点位，有纵深、视野好），冲锋兵优先一层外围
## （z<0 的前院/侧院，冲起来的路线顺）。抽成纯函数是为了让回归能直接问「换一档难度，
## 排布真的跟着变吗」，不必为此重开一整局，也不碰全局随机序列。
static func assign_kinds(picked: Array, plan: Dictionary) -> Dictionary:
    var upstairs: Array[int] = []
    var ground: Array[int] = []
    for idx in picked:
        if (SPAWNS[idx]["pos"] as Vector3).y > 2.0:
            upstairs.append(idx)
        else:
            ground.append(idx)
    # 反应小组 = 表里明写 behavior=="rush" 的那几格（本图 1 个：客厅中央）。尾段与北仓共用。
    return assign_kinds_tail(plan, upstairs, ground,
        func(p: Vector3) -> String: return _behavior_for(p), SPAWNS)


## 兵种分配的共用尾段（P4-3 M3；北仓 DepotBuilder.assign_kinds 共用同一份）：
## 射手占 marksmen_from 前列（plan.marksmen 夹住）；反应小组（RUSH）只落在
## behavior=="rush" 的格子上——兵种跟着姿态走，不撒到据守岗（两图在 2026-10-11
## 据守改造里各栽过一次：以前按坐标撒 RUSH，落点全是据守岗、兵种与姿态打架）。
## 候选怎么选（别墅看二楼、北仓看长视线）是各图的事，留在各自 assign_kinds；
## behavior 查表各图一份，经 Callable 传入。
static func assign_kinds_tail(plan: Dictionary, marksmen_from: Array, rush_from: Array, behavior_of: Callable, spawns: Array) -> Dictionary:
    var kinds := {}   # idx -> Enemy.Kind
    for i in mini(int(plan.get("marksmen", 2)), marksmen_from.size()):
        kinds[marksmen_from[i]] = Enemy.Kind.MARKSMAN
    var rush_left := int(plan.get("rush", 3))
    for idx in rush_from:
        if rush_left <= 0:
            break
        if kinds.has(idx):
            continue
        if String(behavior_of.call(spawns[idx]["pos"] as Vector3)) != "rush":
            continue
        kinds[idx] = Enemy.Kind.RUSH
        rush_left -= 1
    return kinds


## 这张图的行为姿态推算（三级覆盖的中间一级）：
##   SPAWN 字典里明写 "behavior" > 本函数按坐标推 > `Enemy.behavior_of_kind(kind)` 兜底。
## 别墅以前**根本没有这一级**，也没有 behavior 键 —— `spawn_enemies` 压根不给 `e.behavior` 赋值，
## 24 个哨位全员 ""；而 enemy.gd 只在三处读 behavior（`== "hold"` ×2、`== "rush"` ×1），
## 从不比较 `== "patrol"`，所以 "" 一直等价于"巡逻/会追人"。这一条是 2026-10-11 核查抓到的：
## **不先接上这条管道，四张表里改的默认姿态在别墅一律无效。**
##
## 2026-10-11 据守改造：只有**前院与门廊**算外围巡逻（3 格 / 24 ≈ 12.5%），屋里各处一律据守；
## 反应小组由表里明写 `behavior="rush"` 的行决定（本图 1 个：客厅中央那格）。
static func _behavior_at(pos: Vector3) -> String:
    # 第一版把巡逻带画在「前院与门廊 z>3.5」，跑出来场上一个巡逻兵都没有 ——
    # 那三格 ((2,11)/(0.5,7.8)/(0,4.5)) 离出生点 (0,0.15,13.2) 只有 2.97/5.4/8.7m，
    # 全部被 LANDING_SAFE=9m 的着陆圈剔掉，标什么都不会 spawn 出来。
    # 现在画在**一层西翼与后屋**：四格都离出生点 16~21m、都在可行走上（不在车库/地下室那几块孤岛上），
    # 占 24 格里的 17%，正落在「10~20% 外围巡逻」那条规格里。
    if pos.y < 1.0 and pos.z < -1.5 and pos.x < -2.0:
        return "patrol"     # (-6,-2)、(-4,-7.4)、(-2.6,-6.9)、(-7.4,-5.4)
    return ""               # 其余一律据守（兜底 = hold）


## 表里明写 > 坐标推算。`assign_kinds` 与 `spawn_enemies` 都问这一个函数，
## 免得两边各写一套 —— 兵种跟着 A、姿态跟着 B，就会出现"冲锋兵蹲着守点"。
static func _behavior_for(pos: Vector3) -> String:
    for def in SPAWNS:
        if (def["pos"] as Vector3) == pos and String(def.get("behavior", "")) != "":
            return String(def["behavior"])
    return _behavior_at(pos)


static func spawn_enemies(root: Node3D, sd: int, plan: Dictionary = {}) -> int:
    var use_plan: Dictionary = plan if not plan.is_empty() else ENEMY_PLAN_STD
    seed(sd)
    used_positions.clear()
    var indices := enemy_pick(sd)
    var picked := indices.slice(0, mini(int(use_plan["enemies"]), indices.size()))

    var holder := Node3D.new()
    holder.name = "Enemies"
    root.add_child(holder)

    var kinds := assign_kinds(picked, use_plan)

    var count := 0
    for idx in picked:
        var def: Dictionary = SPAWNS[idx]
        var e := Enemy.new()
        if kinds.has(idx):
            e.kind = kinds[idx]
        holder.add_child(e)
        var pos: Vector3 = def["pos"]
        e.position = pos + Vector3(randf_range(-0.6, 0.6), 0.0, randf_range(-0.6, 0.6))
        for p in def["patrol"]:
            e.patrol_points.append(p)
        # 小队编号：同层同区算一队（前院/一层/二楼/地下室/侧院）
        e.squad_id = _squad_of(pos)
        # 行为姿态：SPAWN 字典 > 坐标推算 > kind 推算（与北仓/商场/旅舍同一套三级覆盖）
        var desired: String = String(def.get("behavior", ""))
        if desired == "":
            desired = _behavior_at(pos)
        if desired == "":
            desired = Enemy.behavior_of_kind(e.kind)
        e.behavior = desired
        used_positions.append(e.position)
        count += 1
    return count


## 嫌犯实际站过的点。人质布点要避开这些位置——否则一进门看到两个人叠在一起，
## 玩家分不清哪个该铐、哪个不能打。
static var used_positions: Array[Vector3] = []

# ============================================================
#  人质布点（2 名：一层西侧储藏室 + 地下室酒窖）
#  都放在屋内深处 —— 想救他就得进屋逐间搜，踹门冲进去的打法最容易先打死他
# ============================================================

## 每个位置给几个候选点：本局的嫌犯恰好守在这儿时换下一个
const HOSTAGE_SPOTS := [
    [Vector3(-8.0, 0.1, -4.5), Vector3(-4.2, 0.1, -4.6), Vector3(-7.6, 0.1, -0.6)],
    [Vector3(-4.5, -2.5, -4.0), Vector3(-4.0, -2.5, 4.2), Vector3(-0.6, -2.5, 4.6)],
]

## 人质与嫌犯的最小间距：再近就分不清谁该铐、谁不能打了
const HOSTAGE_CLEAR := 3.0


static func spawn_hostages(root: Node3D, sd: int) -> int:
    seed(sd + 7717)
    var holder := Node3D.new()
    holder.name = "Hostages"
    root.add_child(holder)

    var count := 0
    for spots in HOSTAGE_SPOTS:
        var base: Vector3 = _farthest_spot(spots)
        for cand in spots:
            if not _too_close(cand, HOSTAGE_CLEAR):
                base = cand
                break
        var h := Hostage.new()
        holder.add_child(h)
        h.position = base + Vector3(randf_range(-0.4, 0.4), 0.0, randf_range(-0.4, 0.4))
        count += 1
    return count


static func _too_close(pos: Vector3, dist: float) -> bool:
    for p in used_positions:
        if p.distance_to(pos) < dist:
            return true
    return false


# ============================================================
#  物证（3 件：记账本 / 手机 / 毒品袋，每件 4 张候选台面，seed 决定这局摆在哪张）
#  不收也能通关，但「清完整屋什么都没带走」这局就不算干净 —— 搜房才有证据
# ============================================================

## 候选点一律「摆在有碰撞的台面正中」，y = 台面顶 + 0.15（物证碰撞盒高 0.30 的一半），
## 所以东西是坐在桌上而不是悬空或嵌进桌面；台面横向尺寸都 ≥ 0.42×0.34（盒子底面），
## 再窄就会看到证据伸出桌沿。注释里的数字是那块台面在 _furniture() 里算出来的顶高。
const EVIDENCE_SPOTS := [
    {"label": "记账本", "spots": [
        Vector3(-5.5, 0.58, -0.4),      # 客厅茶几（顶 0.42）
        Vector3(-4.2, 4.15, 0.8),       # 主卧梳妆柜（顶 4.00）
        Vector3(4.6, 4.10, -5.2),       # 次卧A书桌（顶 3.95）
        Vector3(-1.6, 1.00, 5.6),       # 玄关鞋柜（顶 0.85）
    ]},
    {"label": "手机", "spots": [
        Vector3(7.0, 0.93, -2.8),       # 餐厅餐桌（顶 0.78）
        Vector3(6.9, 1.10, 1.4),        # 厨房岛台（顶 0.95）
        Vector3(-1.2, 3.90, -5.2),      # 二楼卫生间洗手台（顶 3.75）
        Vector3(-0.9, 1.05, -5.5),      # 一层走廊北端小柜（顶 0.90）
    ]},
    {"label": "毒品袋", "spots": [
        Vector3(-7.5, 3.85, -3.2),      # 主卧床头柜（顶 3.70）
        Vector3(3.5, -1.60, 0.5),       # 地下室工作台（顶 -1.75）
        Vector3(-5.2, -1.75, -4.9),     # 酒窖木箱（顶 -1.90）
        Vector3(8.4, 3.95, -0.6),       # 次卧B斗柜（顶 3.80）
    ]},
]


## 三件彼此至少隔这么远：挤在同一张桌子上就失去「逐间搜房」的意义了
const EVIDENCE_SEP := 2.5


## 纯函数：给定种子返回三件物证的落点（顺序与 EVIDENCE_SPOTS 一致）。
## 自带 RNG、不碰全局随机序列，所以回归测试可以直接拿它问「换个种子布点会不会变」，
## 也不会把游戏里下一次生成的随机数搅乱。
static func evidence_layout(sd: int) -> Array[Vector3]:
    var rng := RandomNumberGenerator.new()
    rng.seed = sd + 33711
    var out: Array[Vector3] = []
    for def in EVIDENCE_SPOTS:
        var cands: Array = (def["spots"] as Array).duplicate()
        for i in range(cands.size() - 1, 0, -1):
            var j := rng.randi_range(0, i)
            var tmp: Vector3 = cands[i]
            cands[i] = cands[j]
            cands[j] = tmp
        var choice: Vector3 = _farthest_from(cands, out)
        for cand in cands:
            if _all_far(cand as Vector3, out, EVIDENCE_SEP):
                choice = cand
                break
        out.append(choice)
    return out


static func spawn_evidence(root: Node3D, sd: int) -> int:
    var holder := Node3D.new()
    holder.name = "Evidence"
    root.add_child(holder)
    var layout := evidence_layout(sd)
    for i in layout.size():
        var ev := Evidence.new()
        holder.add_child(ev)
        ev.setup(String((EVIDENCE_SPOTS[i] as Dictionary)["label"]), layout[i])
    return layout.size()


static func _all_far(pos: Vector3, taken: Array[Vector3], dist: float) -> bool:
    for p in taken:
        if pos.distance_to(p) < dist:
            return false
    return true


## 候选点彼此太挤时的保底：挑离已摆下的最远那个。宁可近一点也要凑满 3 件，
## 少一件「铁证如山」徽章就永远拿不到，那比两件挨着放严重得多
static func _farthest_from(cands: Array, taken: Array[Vector3]) -> Vector3:
    var best: Vector3 = cands[0]
    var best_d := -1.0
    for cand in cands:
        var d := 1e9
        for p in taken:
            d = minf(d, (cand as Vector3).distance_to(p))
        if d > best_d:
            best_d = d
            best = cand as Vector3
    return best


## 三个候选点都被占了也要把人放下：人数必须稳定，否则评级门槛每局都在飘
static func _farthest_spot(spots: Array) -> Vector3:
    var best: Vector3 = spots[0]
    var best_d := -1.0
    for cand in spots:
        var d := 1e9
        for p in used_positions:
            d = minf(d, p.distance_to(cand))
        if d > best_d:
            best_d = d
            best = cand
    return best


static func _squad_of(pos: Vector3) -> int:
    if pos.y < -1.0:
        return 4           # 地下室
    if pos.y > 2.0:
        return 3           # 二楼
    if pos.x > 6.0:
        return 5           # 右侧院/车库
    if pos.z > 5.0:
        return 0           # 前院
    return 1                # 一层室内
