extends RefCounted
## 「夜栖旅舍」——第四张图：公路汽车旅馆（court motel），21×17m 的两层主楼 + 三间附楼 + 一个院子。
## 与别墅/北仓共用全部机制（门、AI、伤害、音效、灯预算、容器约定），
## 这张文件里只有几何与布点，没有一条游戏规则。
##
## 为什么要这张图（制作人 2026-10-09 拍选型，判据是"建筑类型自己带来的战术命题"）：
## - 全游戏最多门的别墅也只有 13 扇、锁 2 把，而 `Door.KICK_ODDS` 的破锁、`Door.gap_slot()`
##   的门缝投掷、`Door.ai_clear_way()` 的 AI 过门口，都是按"门是主循环"设计的；
## - `Weapon.MATERIAL_PEN.drywall = 26` 这条石膏板穿透，全图只有别墅 6 面 0.12 内墙用得上
##   （步枪 34 能穿、手枪 16 与鹿弹 6 穿不过）——做完了、验过了，却没有一张图让它成为常规。
## 旅舍把"一条立面上排着 12 扇一样的门、每扇后面一个 3.5×4.6m 的小房间、
## 房间之间只隔一层石膏板"变成了这张图本身的形状，而它的占地比别墅还小。
##
## 三条别顺手改掉的形状决定：
##  1. **客房的门全部朝院子开**（1F 直接开向前廊，2F 开向 1.8m 宽的外廊）。
##     这是 court motel 的身份：玩家在院子里能数清有几扇门。改成内廊就变成别墅二楼的翻版。
##  2. **客房之间不开门**（12 扇房门各自独立）——想从隔壁进去只有一条路：步枪打穿石膏板。
##     这条是这张图的命题本身，补一扇互通的门就等于取消它。
##  3. **客房里不做带门的独立浴室**：洁具直接摆在房间角落。加 12 扇浴室门会让这张图
##     变成开门模拟器，而每扇浴室门没有战术身份。
##
## 坐标系与两张老图一致（Y 上、X 东、Z 南）：一层地面 y=0，二层楼面 3.2，二层墙顶 5.9。
## 一层墙顶 3.0 正好坐在二层楼板的底面 —— 楼板与地面只共边、不重叠（同高的两块板，
## 脚底射线命中谁是不确定的，别墅的车道就栽在这条上）。
##
## 不注册 class_name：headless 跑回归时全局类表可能没更新，引用走 Missions 表里的路径。

const LB = preload("res://scripts/world/level_builder.gd")

# ---- 颜色（外墙是煤渣砖刷漆，内墙沿用别墅的石膏板米白）----
const WALL_EXT := Color(0.46, 0.42, 0.38)
const WALL_ANX := Color(0.52, 0.47, 0.41)
const RAIL := Color(0.30, 0.27, 0.24)
const METAL_DECK := Color(0.36, 0.38, 0.40)

# ---- 标高 ----
const Y1 := 0.0
const Y2 := 3.2
const CEIL1 := 3.0          # 一层墙顶＝二层楼板底
const CEIL2 := 5.9          # 二层墙顶
const ROOF2 := 6.0          # 主楼屋顶顶面
const ROOF_A := 3.0         # 附楼屋顶顶面

# ---- 构件厚度 ----
const EXT_T := 0.3
const DRY_T := 0.12         # 石膏板：min edge 0.12 ≤ 14 → _box_body 打 thin_wall（步枪穿）
const RAIL_T := 0.18        # 护栏故意 >SOLID_MIN_EDGE：它不是纸墙，不该被步枪穿
const DOOR_W := 1.05
const DOOR_H := 2.1
const WIN_W := 1.4
const WIN_SILL := 0.95      # 一层窗台高：低于玩家 MANTLE_UP 1.45 → 后巷破窗是条真路线

# ---- 主楼包围盒 ----
const MB_X0 := -17.5
const MB_X1 := 3.5
const MB_ZN := -16.0        # 朝后巷
const MB_ZS := -11.4        # 朝院（12 扇房门都在这面）
const COL_Z := -9.6         # 外廊/前廊的南缘
const ROOMS := 6
const ROOM_W := 3.5

# ---- 附楼包围盒 ----
const ANX_X0 := -14.0
const ANX_X1 := -2.0
const ANX_Z0 := 4.0         # 朝院
const ANX_Z1 := 9.0         # 临街
const ANX_PX := [-9.0, -5.5]

# ---- 外楼梯（两道，宽度 1.4m，都不在房门正前方）----
const STAIR_W := 1.4
const STAIR_WX := -16.0
const STAIR_EX := 1.4
const STAIR_Z_BOT := -5.5
const STAIR_Z_TOP := -9.6
const STAIR_RISE := 3.2

## 玩家落位：东端临街缺口（院门）外。敌人布点沿用 LB.LANDING_SAFE 那条 9m 圈。
const PLAYER_ENTRY := Vector3(13.6, 0.15, 0.2)
const BUDDY_ENTRY := Vector3(14.4, 0.15, -1.2)

## 没传难度表时的默认排布。与别墅/北仓同一条契约：**必须**逐字等于 `GameState.DIFF_PLAN[标准]`。
const PLAN_STD := {"enemies": 12, "marksmen": 2, "rush": 3}


# ============================================================
#  入口
# ============================================================

static func build(root: Node3D) -> void:
    Effects.level_root = root
    LB._environment(root)

    var nav := NavigationRegion3D.new()
    # Configure before the initial empty iteration can race the geometry bake.
    NavigationServer3D.region_set_use_async_iterations(nav.get_rid(), false)
    nav.name = "NavRegion"
    var nm := NavigationMesh.new()
    nm.set("source_geometry_mode", NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN)
    nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
    # 体素与 agent 参数逐字抄别墅与北仓：cell 0.125 / radius 0.375 / climb 0.5 / slope 50°。
    # 三张图各调一套的话，"导航说能过、玩家真过不去"那类偏差就会跨图复现。
    nm.cell_size = 0.125
    nm.cell_height = 0.125
    nm.agent_radius = 0.375
    nm.agent_height = 1.75
    nm.agent_max_climb = 0.5
    nm.agent_max_slope = 50.0
    nav.navigation_mesh = nm
    root.add_child(nav)
    root.set_meta("nav_region", nav)
    var map := root.get_world_3d().navigation_map
    NavigationServer3D.map_set_cell_size(map, 0.125)
    NavigationServer3D.map_set_cell_height(map, 0.125)

    _ground(nav)
    _block_1f(nav)
    _block_2f(nav)
    _colonnade(nav)
    _stairs(nav)
    _annex(nav)
    _shed(nav)
    _fence(nav)
    _panes(nav)

    var furn := Node3D.new()
    furn.name = "Furniture"
    nav.add_child(furn)
    _rooms_furniture(furn)
    _annex_furniture(furn)
    var props := Node3D.new()
    props.name = "Props"
    nav.add_child(props)
    _yard(props)
    _signs(nav, props)
    _doors(root)
    _lights(root)
    _cover_points(root)

    var budget := LB.LightBudget.new()
    budget.name = "LightBudget"
    budget.add_to_group("light_budget")
    root.add_child(budget)


static func bake_nav(root: Node3D) -> void:
    LB.bake_nav(root)


# ============================================================
#  几何小工具
# ============================================================

static func room_cx(i: int) -> float:
    return MB_X0 + ROOM_W * (float(i) + 0.5)


## 每间房的门开在自己山墙的东侧：门与窗一左一右，3.5m 的立面排得下 1.05 的门和 1.4 的窗
static func door_x(i: int) -> float:
    return room_cx(i) + 0.9


static func win_x(i: int) -> float:
    return room_cx(i) - 0.85


## 墙洞的写法：门洞与窗洞都给"世界中心 + 宽 + 上下沿"，由 LB.wall 自己挖并补上过梁/窗下墙
static func _door_hole(cx: float, z: float, y0: float) -> Dictionary:
    return {"center": Vector3(cx, 0, z), "width": DOOR_W, "y0": y0, "y1": y0 + DOOR_H}


static func _win_hole(cx: float, z: float, y0: float, w: float = WIN_W) -> Dictionary:
    return {"center": Vector3(cx, 0, z), "width": w, "y0": y0 + WIN_SILL, "y1": y0 + WIN_SILL + 1.2}


# ============================================================
#  地面：整块场院按 z 分带铺，**只共边、不重叠**
# ============================================================
## 三块院子地面是给这张图的第二条命题：`SoundBus.STEP_LOUD` 里
##   grass 0.60 / wood 1.00 / concrete 1.15 / metal 1.45 —— 差 2.4 倍。
## 院里从东门外直达附楼那两扇门，最短的一条是**铁皮台**（1.45，全院最响）；
## 安静的那条要绕西草坪 + 西侧草地走，多走十几米。
## 北仓/别墅里这条表只是过场地上的音色差异，在这儿它是路线选择。
static func _ground(nav: Node3D) -> void:
    # 1) 主楼房间带 z[-16,-11.4]：木地板（房内脚步是基准值）
    LB._slab(nav, LB.M_GRASS, -24.0, MB_X0, MB_ZN, MB_ZS, 0.0, "grass")
    LB._slab(nav, LB.M_WOOD, MB_X0, MB_X1, MB_ZN, MB_ZS, 0.0, "wood")
    LB._slab(nav, LB.M_GRASS, MB_X1, 19.0, MB_ZN, MB_ZS, 0.0, "grass")
    # 2) 前廊带 z[-11.4,-9.6]：水泥，头顶是二层外廊的楼板
    LB._slab(nav, LB.M_GRASS, -24.0, MB_X0, MB_ZS, COL_Z, 0.0, "grass")
    LB._slab(nav, LB.M_CONC, MB_X0, MB_X1, MB_ZS, COL_Z, 0.0, "concrete")
    LB._slab(nav, LB.M_GRASS, MB_X1, 19.0, MB_ZS, COL_Z, 0.0, "grass")
    # 3) 车位与行车带 z[-9.6,-5.4]
    LB._slab(nav, LB.M_GRASS, -24.0, MB_X0, COL_Z, -5.4, 0.0, "grass")
    LB._slab(nav, LB.M_CONC, MB_X0, 10.0, COL_Z, -5.4, 0.0, "concrete")
    LB._slab(nav, LB.M_GRASS, 10.0, 19.0, COL_Z, -5.4, 0.0, "grass")
    # 4) 中央草坪 / 东端水泥 z[-5.4,0.6]
    LB._slab(nav, LB.M_GRASS, -24.0, 3.0, -5.4, 0.6, 0.0, "grass")
    LB._slab(nav, LB.M_CONC, 3.0, 10.0, -5.4, 0.6, 0.0, "concrete")
    LB._slab(nav, LB.M_GRASS, 10.0, 19.0, -5.4, 0.6, 0.0, "grass")
    # 5) 附楼前：西草地（安静绕行的下半段）/ 铁台（最短最响）/ 东水泥 / 最东草地 z[0.6,4]
    LB._slab(nav, LB.M_GRASS, -24.0, ANX_X0, 0.6, 4.0, 0.0, "grass")
    LB._slab(nav, METAL_DECK, ANX_X0, ANX_X1, 0.6, 4.0, 0.0, "metal")
    LB._slab(nav, LB.M_CONC, ANX_X1, 3.0, 0.6, 4.0, 0.0, "concrete")
    LB._slab(nav, LB.M_GRASS, 3.0, 19.0, 0.6, 4.0, 0.0, "grass")
    # 6) 附楼地面 z[4,9.6]：瓷砖（脚感按水泥记，表里没有"瓷砖"这一档）
    LB._slab(nav, LB.M_GRASS, -24.0, ANX_X0, 4.0, 9.6, 0.0, "grass")
    LB._slab(nav, LB.M_TILE, ANX_X0, ANX_X1, 4.0, 9.6, 0.0, "concrete")
    LB._slab(nav, LB.M_GRASS, ANX_X1, 19.0, 4.0, 9.6, 0.0, "grass")
    # 7) 人行道与街对面 z[9.6,14.5]
    LB._slab(nav, LB.M_CONC, -24.0, 19.0, 9.6, 12.0, 0.0, "concrete")
    LB._slab(nav, LB.M_GRASS, -24.0, 19.0, 12.0, 14.5, 0.0, "grass")
    # 8) 后巷 z[-19.4,-16]：主楼北墙那 6 扇一层窗的破窗入口区（整条不被任何建筑掐断）
    LB._slab(nav, LB.M_CONC, -24.0, 19.0, -19.4, MB_ZN, 0.0, "concrete")
    LB._slab(nav, LB.M_GRASS, -24.0, 19.0, -22.0, -19.4, 0.0, "grass")
    # 9) 场外两侧
    LB._slab(nav, LB.M_GRASS, -24.0, -19.4, -22.0, 14.5, 0.0, "grass")
    LB._slab(nav, LB.M_GRASS, 12.0, 19.0, -22.0, 14.5, 0.0, "grass")
    # 2026-10-13 边界封口：地块 x[-24,19] z[-22,14.5]，沿草沿一圈闭合围墙。
    var bm := Effects.mat(LB.M_FENCE)
    LB._box_body(nav, bm, Vector3(43.3, 2.3, 0.3), Vector3(-2.5, 1.15, -21.85))
    LB._box_body(nav, bm, Vector3(43.3, 2.3, 0.3), Vector3(-2.5, 1.15, 14.35))
    LB._box_body(nav, bm, Vector3(0.3, 2.3, 36.6), Vector3(-23.85, 1.15, -3.75))
    LB._box_body(nav, bm, Vector3(0.3, 2.3, 36.6), Vector3(18.85, 1.15, -3.75))


# ============================================================
#  主楼：一层 / 二层 / 前廊 / 外楼梯
# ============================================================

static func _block_1f(nav: Node3D) -> void:
    # 南立面（朝院）：一樘门一扇窗，6 组 —— 从院子里数得清哪间开着灯
    var holes: Array = []
    for i in ROOMS:
        holes.append(_door_hole(door_x(i), MB_ZS, Y1))
        holes.append(_win_hole(win_x(i), MB_ZS, Y1))
    LB.wall(nav, WALL_EXT, Vector3(MB_X0, 0, MB_ZS), Vector3(MB_X1, 0, MB_ZS), Y1, CEIL1, EXT_T, holes)
    # 北立面（朝后巷）：6 扇窗，窗台 0.95 < 玩家 MANTLE_UP 1.45 → 翻窗是真路线
    var nh: Array = []
    for i in ROOMS:
        nh.append(_win_hole(room_cx(i), MB_ZN, Y1))
    LB.wall(nav, WALL_EXT, Vector3(MB_X0, 0, MB_ZN), Vector3(MB_X1, 0, MB_ZN), Y1, CEIL1, EXT_T, nh)
    # 山墙两头不开洞：两端各成一间死角房，绕到后巷只能靠窗
    LB.wall(nav, WALL_EXT, Vector3(MB_X0, 0, MB_ZN), Vector3(MB_X0, 0, MB_ZS), Y1, CEIL2, EXT_T)
    LB.wall(nav, WALL_EXT, Vector3(MB_X1, 0, MB_ZN), Vector3(MB_X1, 0, MB_ZS), Y1, CEIL2, EXT_T)
    # 石膏板隔墙（5 面）：房间互不相通，这是这张图的命题
    for i in range(1, ROOMS):
        var px := MB_X0 + ROOM_W * float(i)
        LB.wall(nav, LB.M_INT, Vector3(px, 0, MB_ZN), Vector3(px, 0, MB_ZS), Y1, CEIL1, DRY_T)


static func _block_2f(nav: Node3D) -> void:
    # 二层楼板：顶面 3.2，底面 3.0 —— 正好坐在 1F 墙顶；与房间地面共边不重叠
    LB._slab(nav, LB.M_WOOD, MB_X0, MB_X1, MB_ZN, MB_ZS, Y2, "wood")
    # 外廊楼板：1.8m 宽，顶面同为 3.2（与房间楼板共边 z=-11.4）
    LB._slab(nav, LB.M_CONC, MB_X0, MB_X1, MB_ZS, COL_Z, Y2, "concrete")

    var holes: Array = []
    for i in ROOMS:
        holes.append(_door_hole(door_x(i), MB_ZS, Y2))
    LB.wall(nav, WALL_EXT, Vector3(MB_X0, 0, MB_ZS), Vector3(MB_X1, 0, MB_ZS), Y2, CEIL2, EXT_T, holes)
    var nh: Array = []
    for i in ROOMS:
        nh.append(_win_hole(room_cx(i), MB_ZN, Y2))
    LB.wall(nav, WALL_EXT, Vector3(MB_X0, 0, MB_ZN), Vector3(MB_X1, 0, MB_ZN), Y2, CEIL2, EXT_T, nh)
    for i in range(1, ROOMS):
        var px := MB_X0 + ROOM_W * float(i)
        LB.wall(nav, LB.M_INT, Vector3(px, 0, MB_ZN), Vector3(px, 0, MB_ZS), Y2, CEIL2, DRY_T)

    # 屋顶出一挑檐盖住外廊：雨夜站在廊下，至少不会被雨声完全盖住脚步
    LB._slab(nav, LB.M_ROOF, MB_X0 - 0.3, MB_X1 + 0.3, MB_ZN - 0.3, COL_Z + 0.4, ROOF2)

    # 外廊护栏：沿南缘三段（两处缺口是外楼梯的口）+ 两端
    # 高 0.95、厚 0.18 —— 厚度刻意 >SOLID_MIN_EDGE 0.14，护栏不该被步枪当纸墙穿过去
    var rm := Effects.mat(RAIL)
    _rail_x(nav, rm, MB_X0, STAIR_WX - STAIR_W * 0.5)
    _rail_x(nav, rm, STAIR_WX + STAIR_W * 0.5, STAIR_EX - STAIR_W * 0.5)
    _rail_x(nav, rm, STAIR_EX + STAIR_W * 0.5, MB_X1)
    LB._box_body(nav, rm, Vector3(RAIL_T, 0.95, 1.8), Vector3(MB_X0 + RAIL_T * 0.5, Y2 + 0.475, (MB_ZS + COL_Z) * 0.5))
    LB._box_body(nav, rm, Vector3(RAIL_T, 0.95, 1.8), Vector3(MB_X1 - RAIL_T * 0.5, Y2 + 0.475, (MB_ZS + COL_Z) * 0.5))


static func _rail_x(nav: Node3D, rm: Material, x0: float, x1: float) -> void:
    if x1 - x0 < 0.05:
        return
    LB._box_body(nav, rm, Vector3(x1 - x0, 0.95, RAIL_T), Vector3((x0 + x1) * 0.5, Y2 + 0.475, COL_Z - RAIL_T * 0.5))


## 前廊立柱：3 根，避开 6 扇房门正前方（门在每间房的东侧，柱子落在窗洞那一侧）。
## 站在外廊南缘往里 0.35m：柱子必须在这张图的地面带上，不能压到行车带的车。
static func _colonnade(nav: Node3D) -> void:
    var cm := Effects.mat(LB.M_STONE)
    for i in [1, 3, 5]:
        LB._box_body(nav, cm, Vector3(0.3, 3.0, 0.3), Vector3(win_x(i), 1.5, COL_Z - 0.35))


## 外楼梯：从院子地面（z=-5.5）上到外廊（z=-9.6、y=3.2）。
## 跑 4.1m 升 3.2m ＝ 38.0°，与别墅主楼梯同一个坡度：AI 的 floor_max_angle 是 45°、
## 玩家这侧的 agent 是 50°，38° 两边都成立（V3.2「动线角度必须按被测者选」那条纪律）。
## 梯口按 lip 公式压回与外廊地面齐平：旋转盒端头的最高点比盒子中线高出「半长×sin＋半厚×cos」，
## 不压就长出 12cm、50° 的坎 —— 超过 AI 的 45° 会被当墙，上到二层的人在梯口顶到自救上限。
static func _stairs(nav: Node3D) -> void:
    _ext_stair(nav, STAIR_WX)
    _ext_stair(nav, STAIR_EX)


static func _ext_stair(nav: Node3D, cx: float) -> void:
    var wood := Effects.mat(LB.M_WOOD_D)
    var ramp_t := 0.24
    var run := STAIR_Z_BOT - STAIR_Z_TOP
    var angle := atan2(STAIR_RISE, run)
    var slope_len := sqrt(run * run + STAIR_RISE * STAIR_RISE)
    var lip := (slope_len + 0.3) * 0.5 * sin(angle) + ramp_t * 0.5 * cos(angle)
    var ramp := LB._box_body(nav, wood, Vector3(STAIR_W, ramp_t, slope_len + 0.3),
            Vector3(cx, STAIR_RISE - lip, (STAIR_Z_TOP + STAIR_Z_BOT) * 0.5), 0.0, "wood")
    ramp.rotation.x = angle          # 朝 -Z 上行：与别墅主楼梯同一符号
    var steps := 14
    for i in steps:
        var t := (i + 0.5) / float(steps)
        LB._box_visual(nav, wood, Vector3(STAIR_W, 0.09, run / float(steps) * 0.9),
                Vector3(cx, STAIR_RISE * t - 0.06, STAIR_Z_BOT - run * t))
    # 靠建筑那侧一道扶手（纯视觉：带碰撞的下端会悬在梯脚堵住上梯的口，别墅那边为此撤过一侧）
    var rail := Effects.mat(RAIL)
    var hand := LB._box_visual(nav, rail, Vector3(0.08, 0.08, slope_len),
            Vector3(cx + STAIR_W * 0.5 - 0.04, STAIR_RISE * 0.5 + 0.92, (STAIR_Z_TOP + STAIR_Z_BOT) * 0.5))
    hand.rotation.x = angle


# ============================================================
#  附楼（管理区四间）与院内储物棚
# ============================================================
##
## 附楼是这张图的"任务房"：登记簿、通联记录都在那儿，所以锁最多也在那儿。
## 临街正门（锁着）开在人行道那侧 —— 它是第三条接近路线的入口，不是死路。
static func _annex(nav: Node3D) -> void:
    var holes_n: Array = [
        _door_hole(-11.5, ANX_Z0, Y1),      # 院 → 办公室
        _door_hole(-3.6, ANX_Z0, Y1),       # 院 → 设备间（门前就是铁皮台）
    ]
    LB.wall(nav, WALL_ANX, Vector3(ANX_X0, 0, ANX_Z0), Vector3(ANX_X1, 0, ANX_Z0), Y1, ROOF_A, EXT_T, holes_n)
    var holes_s: Array = [
        _door_hole(-12.5, ANX_Z1, Y1),                                  # 临街正门（锁着）
        {"center": Vector3(-7.25, 0, ANX_Z1), "width": 1.0, "y0": 1.3, "y1": 2.3},
    ]
    LB.wall(nav, WALL_ANX, Vector3(ANX_X0, 0, ANX_Z1), Vector3(ANX_X1, 0, ANX_Z1), Y1, ROOF_A, EXT_T, holes_s)
    var holes_w: Array = [
        {"center": Vector3(ANX_X0, 0, 6.5), "width": 1.0, "y0": 1.3, "y1": 2.3},
    ]
    LB.wall(nav, WALL_ANX, Vector3(ANX_X0, 0, ANX_Z0), Vector3(ANX_X0, 0, ANX_Z1), Y1, ROOF_A, EXT_T, holes_w)
    var holes_e: Array = [
        {"center": Vector3(ANX_X1, 0, 6.5), "width": 1.0, "y0": 1.3, "y1": 2.3},
    ]
    LB.wall(nav, WALL_ANX, Vector3(ANX_X1, 0, ANX_Z0), Vector3(ANX_X1, 0, ANX_Z1), Y1, ROOF_A, EXT_T, holes_e)
    # 两道内隔墙：办公室|布草间（通）、布草间|设备间（锁）
    LB.wall(nav, LB.M_INT, Vector3(ANX_PX[0], 0, ANX_Z0), Vector3(ANX_PX[0], 0, ANX_Z1),
            Y1, ROOF_A, DRY_T, [_door_hole(ANX_PX[0], 6.5, Y1)])
    LB.wall(nav, LB.M_INT, Vector3(ANX_PX[1], 0, ANX_Z0), Vector3(ANX_PX[1], 0, ANX_Z1),
            Y1, ROOF_A, DRY_T, [_door_hole(ANX_PX[1], 6.5, Y1)])
    LB._slab(nav, LB.M_ROOF, ANX_X0 - 0.2, ANX_X1 + 0.2, ANX_Z0 - 0.2, ANX_Z1 + 0.2, ROOF_A)
    # 附楼朝院两扇门头的一道雨棚：棚（视觉件）在 _yard 里走 props 容器，
    # 这两根柱子是结构件挂 nav —— 遮挡剔除只允许动 Furniture/Props 里的网格，
    # 所以结构盒绝不能塞进那两个容器（V4.0 那条"隐藏一堵墙等于在房子上开洞"）。
    var pm := Effects.mat(LB.M_WOOD_D)
    LB._box_body(nav, pm, Vector3(0.2, 2.6, 0.2), Vector3(-13.0, 1.3, 1.9))
    LB._box_body(nav, pm, Vector3(0.2, 2.6, 0.2), Vector3(-7.0, 1.3, 1.9))


## 储物棚：坐在院子的西南角（x[-17,-13.8]，z[-3.4,-1.4]），门开在**东墙**、朝草坪。
## 它的第一版在后巷里紧贴主楼北墙，两件事同时错了，都是探针跑出来的不是想出来的：
## - 把 4 号房的北窗**砌死在棚的南墙体里**（窗洞的 ±0.18 测点落在棚墙内 → 判错位）；
## - 顺带把后巷掐断：棚与院墙之间只剩 0.7m < agent_radius 0.375×2，导航过不去，
##   棚里那个哨位与那件物证会变成"走不到的目标"。
## 挪进草坪之后它成了另一样东西：从西南角摸向前廊那条线被它堵住，同时是一格硬掩体。
static func _shed(nav: Node3D) -> void:
    var sx0 := -17.0
    var sx1 := -13.8
    var sz0 := -3.4
    var sz1 := -1.4
    LB.wall(nav, WALL_ANX, Vector3(sx0, 0, sz0), Vector3(sx1, 0, sz0), Y1, 2.4, 0.2)
    LB.wall(nav, WALL_ANX, Vector3(sx0, 0, sz1), Vector3(sx1, 0, sz1), Y1, 2.4, 0.2)
    LB.wall(nav, WALL_ANX, Vector3(sx0, 0, sz0), Vector3(sx0, 0, sz1), Y1, 2.4, 0.2)
    LB.wall(nav, WALL_ANX, Vector3(sx1, 0, sz0), Vector3(sx1, 0, sz1), Y1, 2.4, 0.2,
            [_door_hole(sx1, -2.4, Y1)])
    LB._slab(nav, LB.M_ROOF, sx0 - 0.15, sx1 + 0.15, sz0 - 0.15, sz1 + 0.15, 2.5)


## 院墙：三面围合 + 东端一个 4m 门洞（玩家从这儿进）+ 西侧一段矮墙。
## 厚 0.3：>SOLID_MIN_EDGE，不会被误标成能穿的薄墙（北仓的铁网同一条写法）。
static func _fence(nav: Node3D) -> void:
    var fm := Effects.mat(LB.M_FENCE)
    LB._box_body(nav, fm, Vector3(0.3, 2.3, 29.0), Vector3(-19.4, 1.15, -4.9))
    LB._box_body(nav, fm, Vector3(31.4, 2.3, 0.3), Vector3(-3.7, 1.15, -19.4))
    # 东墙：门洞 z[-2,2]
    LB._box_body(nav, fm, Vector3(0.3, 2.3, 17.4), Vector3(12.0, 1.15, -10.7))
    LB._box_body(nav, fm, Vector3(0.3, 2.3, 7.6), Vector3(12.0, 1.15, 5.8))
    # 南墙：临街那一段留给附楼正门（x[-14,-2] 无墙，出去就是人行道）
    LB._box_body(nav, fm, Vector3(5.4, 2.3, 0.3), Vector3(-16.7, 1.15, 9.6))
    LB._box_body(nav, fm, Vector3(14.0, 2.3, 0.3), Vector3(5.0, 1.15, 9.6))


## 招牌：院门内侧一根立柱大招牌 + 办公室窗里一块 NO VACANCY。
## 招牌给一盏灯：夜里进院子第一眼就有个方向基准（别墅的门前路灯同一个用途）。
static func _signs(nav: Node3D, p: Node3D) -> void:
    LB._box_body(nav, Effects.mat(LB.M_WOOD_D), Vector3(0.2, 3.4, 0.2), Vector3(10.6, 1.7, -0.6))
    LB._kit_at(p, "shopfront_sign", Vector3(10.6, 3.4, -0.6))
    LB._kit_at(p, "neon_strip", Vector3(10.6, 2.9, -0.6))
    LB._kit_at(p, "closed_sign", Vector3(-13.72, 1.8, 6.5), -PI * 0.5)


## 窗玻璃：纯视觉半透明片，**没有碰撞** —— 子弹照旧穿洞而过、视线也穿过，
## 与别墅那 19 扇窗同一套口径（`LB._window` 会往 Rooms.windows 里登记，
## 那张表是别墅的房间图专用，这张图不进遮挡系统，所以自己画、不动那份状态）。
static var _glass: StandardMaterial3D = null


static func _panes(nav: Node3D) -> void:
    if _glass == null:
        _glass = StandardMaterial3D.new()
        _glass.albedo_color = Color(0.45, 0.62, 0.8, 0.22)
        _glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        _glass.roughness = 0.15
        _glass.metallic = 0.4
        _glass.emission_enabled = true
        _glass.emission = Color(0.10, 0.16, 0.26)
        _glass.emission_energy_multiplier = 0.5
    # 主楼南立面：只有 1F 那 6 扇有玻璃（2F 是门，门板自己有碰撞）
    for i in ROOMS:
        _pane(nav, Vector3(win_x(i), 1.55, MB_ZS), WIN_W, true)
        _pane(nav, Vector3(room_cx(i), 1.55, MB_ZN), WIN_W, true)
        _pane(nav, Vector3(room_cx(i), Y2 + 1.55, MB_ZN), WIN_W, true)
    # 附楼四扇小窗
    _pane(nav, Vector3(-7.25, 1.8, ANX_Z1), 1.0, true)
    _pane(nav, Vector3(ANX_X0, 1.8, 6.5), 1.0, false)
    _pane(nav, Vector3(ANX_X1, 1.8, 6.5), 1.0, false)


static func _pane(nav: Node3D, c: Vector3, w: float, facing_z: bool) -> void:
    var size := Vector3(w, 1.2, 0.03) if facing_z else Vector3(0.03, 1.2, w)
    LB._box_visual(nav, _glass, size, c)


# ============================================================
#  门（挂 root 下，不参与 navmesh —— AI 走到门前自己开）
# ============================================================
##
## 18 扇 / 7 把锁。对照：别墅 13/2、北仓 10/1。
## 锁的位置是有意排的：4 扇客房门 + 临街正门 + 布草间→设备间 + 储物棚 ——
## 三种破法（踹到第六脚必开 / 霰弹打 ±0.45m 的门锁 / 开缝后从缝里丢闪光）在每张脸上都有用场。
static func _doors(root: Node3D) -> void:
    var dp := Node3D.new()
    dp.name = "Doors"
    root.add_child(dp)
    # ---- 主楼一层：6 扇朝院房门 ----
    LB._door_at(dp, Vector3(door_x(0), 0, MB_ZS), DOOR_W, "x", Y1, 1.0)
    LB._door_at(dp, Vector3(door_x(1), 0, MB_ZS), DOOR_W, "x", Y1, 1.0)
    LB._door_at(dp, Vector3(door_x(2), 0, MB_ZS), DOOR_W, "x", Y1, 1.0, true)   # 旅客锁门睡觉：一脚下去全院都听见
    LB._door_at(dp, Vector3(door_x(3), 0, MB_ZS), DOOR_W, "x", Y1, 1.0)
    LB._door_at(dp, Vector3(door_x(4), 0, MB_ZS), DOOR_W, "x", Y1, 1.0)
    LB._door_at(dp, Vector3(door_x(5), 0, MB_ZS), DOOR_W, "x", Y1, 1.0, true)   # 嫌犯据房，物证在内
    # ---- 主楼二层：6 扇朝外廊房门 ----
    LB._door_at(dp, Vector3(door_x(0), 0, MB_ZS), DOOR_W, "x", Y2, 1.0)
    LB._door_at(dp, Vector3(door_x(1), 0, MB_ZS), DOOR_W, "x", Y2, 1.0, true)   # 里面是人质
    LB._door_at(dp, Vector3(door_x(2), 0, MB_ZS), DOOR_W, "x", Y2, 1.0)
    LB._door_at(dp, Vector3(door_x(3), 0, MB_ZS), DOOR_W, "x", Y2, 1.0)
    LB._door_at(dp, Vector3(door_x(4), 0, MB_ZS), DOOR_W, "x", Y2, 1.0, true)   # 里面是掩体战
    LB._door_at(dp, Vector3(door_x(5), 0, MB_ZS), DOOR_W, "x", Y2, 1.0)
    # ---- 附楼 ----
    LB._door_at(dp, Vector3(-11.5, 0, ANX_Z0), DOOR_W, "x", Y1, 1.0)             # 院 → 办公室
    LB._door_at(dp, Vector3(-3.6, 0, ANX_Z0), DOOR_W, "x", Y1, 1.0)              # 院 → 设备间
    LB._door_at(dp, Vector3(-12.5, 0, ANX_Z1), DOOR_W, "x", Y1, 1.0, true)       # 临街正门（锁）
    LB._door_at(dp, Vector3(ANX_PX[0], 0, 6.5), DOOR_W, "z", Y1, 1.0)            # 办公室 → 布草间
    LB._door_at(dp, Vector3(ANX_PX[1], 0, 6.5), DOOR_W, "z", Y1, 1.0, true)      # 布草间 → 设备间（锁）
    # ---- 储物棚（门开在东墙、朝草坪）----
    LB._door_at(dp, Vector3(-13.8, 0, -2.4), DOOR_W, "z", Y1, 1.0, true)         # 西南角那扇锁门


# ============================================================
#  家具：全部走套件表（规格名 + 坐标）
# ============================================================

## 三种摆法轮换（(i + 楼层) % 3 决定），免得 12 间房像复制粘贴。
## 每张摆法都留出**同一条东侧走道**：x = 房间中心 +0.55、z 从 -13.2 到 -12.6，
## 四周家具的面到这条线都 ≥0.5m —— NavMesh 的 agent_radius 是 0.375，
## 哨位与巡逻点全部落在这条线上，否则"点在不在网上"就得逐间试。
## 台面顶高由规格自己算：床 0.35／床头柜 0.50／梳妆台 0.90／书桌 0.75／电视柜 0.50。
##
## 【门口净空这条硬规矩，2026-10-10 体检实测之后补上】
## 门开在南墙东侧（door_x = cx+0.9，洞宽 1.05 → x[cx+0.375, cx+1.425]），墙内表面 z=-11.55。
## 玩家胶囊半径 0.34 ⇒ 洞口加上内外各 1.2m 这一块 x[cx+0.035, cx+1.69] × z[-12.75, -10.35]
## 一件带碰撞的家具都不能占。原来 variant 1 的 tv_stand（2.4m 长，中心 z=-11.775）横着
## 把这个框全盖住、variant 2 的 desk（中心 z=-11.725）压住洞口西半 —— 12 扇客房门里
## 8 扇玩家压根进不去（体检：洞内可站位带宽 0.00m）。现在两件都挪到门洞西侧贴墙立着，
## 长边改沿 z，2.4m 正好塞进进深 4.45m 的南段。
static func _rooms_furniture(f: Node3D) -> void:
    for i in ROOMS:
        var cx := room_cx(i)
        for fy in [Y1, Y2]:
            var floor_y: float = fy
            _room_set(f, cx, floor_y, (i + int(floor_y * 10.0)) % 3)


static func _room_set(f: Node3D, cx: float, fy: float, variant: int) -> void:
    if variant == 0:
        # 大床朝北墙、衣柜西南、电视柜东墙：东侧那条走道全程 ≥0.5m
        # 电视柜往北挪 0.25（南端 z=-12.75＝门口净空框的北边界），床头柜跟着让开电视柜
        LB._kit_rows(f, [
            ["bed_double", Vector3(cx - 0.5, fy + 0.175, MB_ZN + 1.1)],
            ["mattress_double", Vector3(cx - 0.5, fy + 0.46, MB_ZN + 1.1)],
            ["nightstand", Vector3(cx + 1.15, fy + 0.25, MB_ZN + 0.55)],
            ["wardrobe", Vector3(cx - 1.4, fy + 1.1, MB_ZS - 1.2), PI * 0.5],
            ["tv_stand", Vector3(cx + 1.4, fy + 0.25, MB_ZN + 2.05), PI * 0.5],
            ["tv_screen", Vector3(cx + 1.58, fy + 1.05, MB_ZN + 2.05), PI * 0.5],
        ])
    elif variant == 1:
        # 电视柜改立在南墙**西侧**（rot 90° 后占地 0.45×2.4，长边沿 z），
        # 与门洞净空框西边线 cx+0.035 之间还留 0.45m；箱子和茶几挪到房间中段，
        # 免得跟立着的电视柜（z[-13.95,-11.55]）叠在一起。
        LB._kit_rows(f, [
            ["bed_queen", Vector3(cx - 0.6, fy + 0.175, MB_ZN + 1.05)],
            ["mattress_queen", Vector3(cx - 0.6, fy + 0.375, MB_ZN + 1.05)],
            ["dresser", Vector3(cx + 1.45, fy + 0.45, MB_ZN + 1.45), PI * 0.5],
            ["chest", Vector3(cx - 0.6, fy + 0.30, MB_ZS - 0.75)],   # 南墙中段偏西：床南侧要留出一条 0.35m 的贴床掩体位（掩体点 (-8.6,-13.8) 就靠它），
            # 而西南角已被立起来的电视柜占住（x[cx-1.665,cx-1.215] 一路到 z=-11.55）
            # 这一版的茶几删了：3.38×4.3m 的客房里放了床+柜+梳妆台之后，任何一张桌都只能落在床侧那条
        # 0.55m 缝里，而那条缝正是哨位巡逻与掩体位要用的道（实测顶住 3.12s）。套件计数断言是 >=50，不缺这一件。
            ["tv_stand", Vector3(cx - 1.44, fy + 0.25, MB_ZS - 1.35), PI * 0.5],
            ["tv_screen", Vector3(cx - 1.15, fy + 1.05, MB_ZS - 1.35), PI * 0.5],
        ])
    else:
        # 书桌改到南墙西侧（不旋转，长边沿 x，东端 x=cx-0.28 距门洞净空框 0.32m），
        # 梳妆台从床侧（原与床身叠 0.35m）挪到北墙东段。
        LB._kit_rows(f, [
            ["bed_single", Vector3(cx - 1.1, fy + 0.16, MB_ZN + 2.6)],
            ["mattress_single", Vector3(cx - 1.1, fy + 0.34, MB_ZN + 2.6)],
            ["desk", Vector3(cx - 0.98, fy + 0.375, MB_ZS - 0.475)],
            ["chair_cafe", Vector3(cx - 0.45, fy + 0.425, MB_ZS - 1.0)],
            ["wardrobe", Vector3(cx + 1.35, fy + 1.1, MB_ZN + 1.1), PI * 0.5],
            ["nightstand", Vector3(cx - 0.35, fy + 0.25, MB_ZN + 0.7)],
            ["dresser", Vector3(cx - 1.13, fy + 0.45, MB_ZN + 0.5)],  # 北墙西段（不旋转 1.1×0.4）。原先立在东段时，房间里的两个哨位 (-15.4,-15.57) 与 (-4.28,-15.06) 的胶囊与柜身重叠，体检报「不在导航面上」
        ])


static func _annex_furniture(f: Node3D) -> void:
    # 办公室（x[-14,-9]）：前台柜台 + 柜台上的收银机 + 班表桌 + 西墙书架 + 一只矮箱
    LB._kit_rows(f, [
        ["service_counter", Vector3(-11.5, 0.475, 6.0)],
        ["cash_register", Vector3(-11.0, 1.425, 6.0)],
        ["desk", Vector3(-12.9, 0.375, 7.15)],        # 原在 z=8.2：正压在办公室那道门（洞跨 x[-13.03,-11.98]，z=9）的进门带上，体检报「里 0.5/1.0m 站不下」
        ["chair_cafe", Vector3(-12.9, 0.425, 6.45)],  # 跟着桌子一起北移（纯视觉件）
        ["bookshelf", Vector3(-13.68, 0.9, 5.3), PI * 0.5],
        ["box_low", Vector3(-9.6, 0.275, 8.3)],
    ])
    # 布草间（x[-9,-5.5]）：两只木箱 + 一只货箱 + 一节宽架（全部贴墙，中间留出人质站位）
    LB._kit_rows(f, [
        ["chest", Vector3(-8.3, 0.3, 5.0)],
        ["crate_m", Vector3(-6.1, 0.5, 5.0)],
        ["crate_wood_s", Vector3(-8.3, 0.3, 7.9)],    # 原来卡在布草间那道门（洞 z[6.03,7.08]）外侧 0.5/1.0m 上，体检报「站不下」
        ["rack_wide", Vector3(-6.4, 0.9, 7.9), PI * 0.5],
    ])
    # 设备间（x[-5.5,-2]）：锅炉（surf=metal，本身也是 cover）+ 工作台 + 一只中箱
    LB._kit_rows(f, [
        ["boiler", Vector3(-3.6, 0.85, 7.8)],
        ["workbench", Vector3(-2.4, 0.425, 5.6), PI * 0.5],   # 贴设备间东墙立着。两版都被实测打回：横在 z=4.9 时堵住 (−3.6,4) 那道门的内外 0.5/1.0m；
        # 平放到 z=6.6 时又把 SPAWNS[27] (-2.8,7.2) 与掩体点 (-3.6,6.6) 埋进台身（回归两条一起红）。
        ["box_mid", Vector3(-4.9, 0.35, 5.2)],        # 原在 z=6.4：卡在设备间西墙门（洞跨 z[5.98,7.08]）的洞内，带宽实测 0.00m
    ])


## 院子：三辆车 + 灌木 + 草垛箱 + 冰柜 + 油桶垃圾桶 + 棚前货箱
static func _yard(p: Node3D) -> void:
    _car(p, -13.5, -7.9)
    _car(p, -6.5, -7.9)
    _car(p, 0.5, -7.9)
    LB._kit_rows(p, [
        ["hedge", Vector3(-8.0, 0.575, -2.4)],            # 横在草坪中间：唯一的低姿掩体，也挡住一条直视线
        ["planter", Vector3(6.0, 0.25, -4.6)],
        ["planter", Vector3(8.6, 0.25, -4.6)],
        ["arcade_cabinet", Vector3(4.6, 0.85, -4.6)],     # 冰柜/自助机：会发光的高掩体
        ["crate_s", Vector3(7.4, 0.5, 1.6)],
        ["crate_m", Vector3(8.6, 0.5, 2.4)],
        ["drum", Vector3(-16.6, 0.45, 2.6)],              # 西侧草地尽头的两个垃圾桶
        ["drum", Vector3(-16.6, 0.45, 3.3)],
        ["pallet_stack", Vector3(-12.0, 0.425, -4.4)],
        ["crate_wood_s", Vector3(-16.3, 0.3, -2.0)],   # 储物棚里那口：物证的候选台面
        ["mailbox", Vector3(11.0, 0.5, -2.8)],
        ["post", Vector3(11.2, 0.5, 3.0)],
        ["canopy", Vector3(-10.0, 2.6, 2.8)],           # 附楼朝院门前的雨棚（视觉件，撑柱在 _annex 里）
    ])


static func _car(p: Node3D, cx: float, cz: float) -> void:
    LB._kit_at(p, "car_body", Vector3(cx, 0.605, cz))
    LB._kit_at(p, "car_top", Vector3(cx, 1.2, cz))
    # 四轮都收在车壳的水平投影内（±1.55 < 壳的半长 2.2）：探到壳外的轮胎会把
    # 车与车之间那 2.6m 的缝啃掉一截，导航与人的走位都跟着变窄。
    for sx in [-1.55, 1.55]:
        for sz in [-0.75, 0.75]:
            LB._kit_at(p, "tire", Vector3(cx + sx, 0.33, cz + sz))


# ============================================================
#  灯（组名沿用 villa_lights：三张图共用一个灯预算开关）
# ============================================================
##
## 21 盏 —— 比别墅的 18 盏多，`LightBudget.BUDGET` 只有 6，所以这张图是那条"逐物理帧
## 最多同时亮 6 盏"的账第一次真的被压到的地方（灯预算出厂默认关，F3 读数表上开/关才有对比）。
## 三层光：房内（哪间亮着＝哪间有人）／外廊壁灯／院子路灯 + 招牌。
## 注意：`_omni` 关着影子，所以"亮着的房间"从院里看并不能可靠地读出来 —— 这是既有实现的事实，
## 不是这张图的新问题；真要靠光判断房间，得先给房间灯开投影。待制作人窗口判。
static func _lights(root: Node3D) -> void:
    var warm := Color(1.0, 0.82, 0.56)
    var cold := Color(0.82, 0.88, 1.0)
    # 一层 4 间亮、2 间暗
    for i in [0, 2, 3, 5]:
        LB._omni(root, Vector3(room_cx(i), Y1 + 2.4, (MB_ZN + MB_ZS) * 0.5), warm, 0.55, 4.6)
    # 二层 5 间亮、1 间暗
    for i in [0, 1, 2, 4, 5]:
        LB._omni(root, Vector3(room_cx(i), Y2 + 2.4, (MB_ZN + MB_ZS) * 0.5), warm, 0.5, 4.6)
    # 外廊 3 盏壁灯
    for x in [-13.0, -6.0, 1.0]:
        LB._omni(root, Vector3(x, Y2 + 2.2, MB_ZS + 0.5), cold, 0.5, 5.0)
    # 前廊 2 盏
    LB._omni(root, Vector3(-15.0, 2.5, COL_Z + 0.5), warm, 0.45, 4.5)
    LB._omni(root, Vector3(-1.0, 2.5, COL_Z + 0.5), warm, 0.45, 4.5)
    # 院子 4 盏路灯（夜里进院子的四个方向各有基准）
    LB._omni(root, Vector3(-14.0, 3.4, -6.6), Color(1.0, 0.78, 0.5), 1.1, 10.0)
    LB._omni(root, Vector3(-6.0, 3.4, -6.6), Color(1.0, 0.78, 0.5), 1.1, 10.0)
    LB._omni(root, Vector3(2.0, 3.4, -3.0), Color(1.0, 0.78, 0.5), 1.0, 9.0)
    LB._omni(root, Vector3(-8.0, 3.4, 2.2), Color(1.0, 0.75, 0.48), 0.9, 9.0)
    # 附楼内 3 盏 + 招牌 1 盏
    LB._omni(root, Vector3(-11.5, 2.4, 6.5), cold, 0.75, 6.0)
    LB._omni(root, Vector3(-7.2, 2.4, 6.5), Color(0.9, 0.9, 0.85), 0.45, 4.5)
    LB._omni(root, Vector3(-3.6, 2.4, 6.5), Color(1.0, 0.7, 0.4), 0.6, 5.0)
    LB._omni(root, Vector3(10.4, 3.4, -0.6), Color(1.0, 0.85, 0.3), 0.8, 7.0)


# ============================================================
#  掩体点：normal 指向那件挡得住的家具（`_find_cover()` 按 normal·指向玩家 打分）
# ============================================================

static func _cover_points(root: Node3D) -> void:
    var holder := Node3D.new()
    holder.name = "CoverPoints"
    root.add_child(holder)
    # 每一格都由"旁边那件 cover 家具 + 它的朝向"倒推出来：距离 ≤2.0、同层（y 差 ≤0.5）。
    # 车壳的底在 0.33（它坐在轮胎上）， COVER_FLOOR 0.5 之内，所以院里的格子与地面层同账。
    var defs := [
        # ---- 车位带（三辆车，一车两格：南边那格挡来自院门/东侧的枪线，北边那格挡来自前廊的）----
        [Vector3(-13.5, Y1, -6.4), Vector3(0, 0, -1)],
        [Vector3(-13.5, Y1, -9.4), Vector3(0, 0, 1)],
        [Vector3(-6.5, Y1, -6.4), Vector3(0, 0, -1)],
        [Vector3(-6.5, Y1, -9.4), Vector3(0, 0, 1)],
        [Vector3(0.5, Y1, -6.4), Vector3(0, 0, -1)],
        [Vector3(0.5, Y1, -9.4), Vector3(0, 0, 1)],
        # ---- 草坪与东端 ----
        [Vector3(-8.0, Y1, -1.4), Vector3(0, 0, -1)],      # 灌木的南面（灌木在北）
        [Vector3(-8.0, Y1, -3.4), Vector3(0, 0, 1)],       # 灌木的北面
        [Vector3(6.0, Y1, -6.0), Vector3(0, 0, 1)],        # 花坛
        [Vector3(4.6, Y1, -6.0), Vector3(0, 0, 1)],        # 自助机
        [Vector3(7.4, Y1, 0.4), Vector3(0, 0, 1)],         # 货箱阵
        [Vector3(8.6, Y1, 0.9), Vector3(0, 0, 1)],
        [Vector3(-12.0, Y1, -3.4), Vector3(0, 0, -1)],     # 栈板（棚与灌木之间那一块）
        # ---- 客房：五种摆法都有一条"床侧面"，掩体点只贴床（三种变体里床唯一都是 cover）----
        [Vector3(-16.25, Y1, -13.9), Vector3(0, 0, -1)],   # 1F 房1（v0 大床）
        [Vector3(-5.75, Y1, -13.9), Vector3(0, 0, -1)],    # 1F 房4（v0）
        [Vector3(-9.0, Y1, -13.4), Vector3(-1, 0, 0)],     # 1F 房3（v2 单人床：床在格子的西侧）
        [Vector3(-12.75, Y2, -13.9), Vector3(0, 0, -1)],   # 2F 房2（v0）
        [Vector3(-2.25, Y2, -13.9), Vector3(0, 0, -1)],    # 2F 房5（v0）
        [Vector3(-8.6, Y2, -13.8), Vector3(0, 0, -1)],     # 2F 房3（v1 皇后床南侧 0.35m；原来写 -14.0 时床尾与布草箱两头都贴到，r=0.16 的球判为掩埋）
        # ---- 附楼 ----
        [Vector3(-11.5, Y1, 5.2), Vector3(0, 0, 1)],       # 服务台
        [Vector3(-12.9, Y1, 7.9), Vector3(0, 0, 1)],       # 班表桌（桌子从 z=8.2 挪到 7.15 让开门洞，这一格跟着挪到桌子南面）
        [Vector3(-6.1, Y1, 5.9), Vector3(0, 0, -1)],       # 布草间货箱
        [Vector3(-3.9, Y1, 5.7), Vector3(0, 0, -1)],       # 设备间工作台
        [Vector3(-3.6, Y1, 6.6), Vector3(0, 0, 1)],        # 锅炉
    ]
    for d in defs:
        var cp := Node3D.new()
        cp.add_to_group("cover_points")
        holder.add_child(cp)
        cp.position = d[0]
        cp.set_meta("normal", d[1])


# ============================================================
#  布点：与两张老图同一套流程（过滤着陆圈 → 洗牌 → 摊类型 → 抖动站位 + 小队编号）
# ============================================================
##
## 哨位池 28 个：12 间客房各一（门外就是院子，被堵在房里的味道和别墅的"退回卧室"完全不同）
## + 前廊 2 + 外廊 2 + 院子 5 + 后巷 2 + 附楼 3 + 储物棚 1。每个点距 PLAYER_ENTRY > 9m，
## 站位还要被回归逐个问一遍烘焙好的 NavMesh。
##
## 巡逻腿的长度不是随手写的：`Enemy._tick_patrol` 里「离目标 <1.0m 就算到站」，到站后只有
## 30% 的概率对下一个点重新发起导航 —— 腿短过 1.8m 就等于钉着不走。第一版 12 间客房全写成
## 0.6m（就是那条东侧走道标注的净段），真局动线账量出来 15 秒里只有 2 人挪过窝，才发现的。
## 现在每间的腿按探针实测的「走道连续可行跨度」来定（probe_motel 的「巡逻腿」段与
## 走道跨度表），跨度不够的四间改成固定哨 —— 固定哨是明写的取舍，不是没走完的活：
## v0 摆法（床在北墙、电视柜压着走道北头）一层只剩 0.9~1.0m，硬拉长就是让嫌犯穿家具。
const SPAWNS := [
    # ---- 一层客房（x = 房间中心 +0.55 那条东侧走道，见 _room_set 上方的注释）----
    # 房 0（v0，实测连续跨度 z[-12.6,-11.7]）／房 3（v0，[-12.7,-11.7]）：够不着 1.8m → 固定哨
    {"pos": Vector3(-15.20, 0.1, -12.15), "patrol": []},
    {"pos": Vector3(-11.70, 0.1, -15.3), "patrol": [Vector3(-11.70, 0.1, -15.3), Vector3(-11.70, 0.1, -12.3)]},
    {"pos": Vector3(-8.20, 0.1, -15.3), "patrol": [Vector3(-8.20, 0.1, -15.3), Vector3(-8.20, 0.1, -12.5)]},
    {"pos": Vector3(-4.70, 0.1, -12.15), "patrol": []},
    {"pos": Vector3(-1.20, 0.1, -15.3), "patrol": [Vector3(-1.20, 0.1, -15.3), Vector3(-1.20, 0.1, -12.3)]},
    {"pos": Vector3(2.30, 0.1, -15.3), "patrol": [Vector3(2.30, 0.1, -15.3), Vector3(2.30, 0.1, -12.6)], "behavior": "hold"},
    # ---- 二层客房（y=3.3，与别墅二楼同一标高；显式 hold，免得"楼上全是 hold"那条账跟抽签走）----
    # 房 0／房 3 是 v2（床在西墙、走道只剩北头 2.2m）；房 1／房 4 是 v0（[-13.5,-11.7] 只有 1.8m，
    # 走到头就撞门后那条线，且房 1 里绑着人质 —— 让哨兵天天从人质跟前走过不是我要的场面）→ 固定哨
    {"pos": Vector3(-15.20, 3.3, -15.4), "patrol": [Vector3(-15.20, 3.3, -15.4), Vector3(-15.20, 3.3, -13.4)], "behavior": "hold"},
    {"pos": Vector3(-11.70, 3.3, -13.2), "patrol": [], "behavior": "hold"},
    {"pos": Vector3(-8.20, 3.3, -15.3), "patrol": [Vector3(-8.20, 3.3, -15.3), Vector3(-8.20, 3.3, -12.3)], "behavior": "hold"},
    {"pos": Vector3(-4.70, 3.3, -15.4), "patrol": [Vector3(-4.70, 3.3, -15.4), Vector3(-4.70, 3.3, -13.4)], "behavior": "hold"},
    {"pos": Vector3(-1.20, 3.3, -13.2), "patrol": [], "behavior": "hold"},
    {"pos": Vector3(2.30, 3.3, -15.3), "patrol": [Vector3(2.30, 3.3, -15.3), Vector3(2.30, 3.3, -12.3)], "behavior": "hold"},
    # ---- 前廊与外廊（1.8m 宽：净空 1.8-0.75=1.05m，站位取中线）----
    {"pos": Vector3(-12.0, 0.1, -10.3), "patrol": [Vector3(-12.0, 0.1, -10.3), Vector3(-8.0, 0.1, -10.3)]},
    {"pos": Vector3(-3.0, 0.1, -10.3), "patrol": [Vector3(-3.0, 0.1, -10.3), Vector3(0.6, 0.1, -10.3)]},
    {"pos": Vector3(-10.0, 3.3, -10.3), "patrol": [Vector3(-10.0, 3.3, -10.3), Vector3(-5.0, 3.3, -10.3)], "behavior": "hold"},
    {"pos": Vector3(0.0, 3.3, -10.3), "patrol": [Vector3(0.0, 3.3, -10.3), Vector3(-4.5, 3.3, -10.3)], "behavior": "hold"},
    # ---- 院子：行车道两头 + 草坪两处 + 东端水泥 ----
    {"pos": Vector3(-9.5, 0.1, -6.2), "patrol": [Vector3(-9.5, 0.1, -6.2), Vector3(-6.0, 0.1, -6.2)]},
    {"pos": Vector3(3.0, 0.1, -6.2), "patrol": [Vector3(3.0, 0.1, -6.2), Vector3(0.0, 0.1, -6.0)]},
    {"pos": Vector3(-8.0, 0.1, -1.2), "patrol": [Vector3(-8.0, 0.1, -1.2), Vector3(-12.0, 0.1, -0.8)]},
    {"pos": Vector3(-1.0, 0.1, 0.0), "patrol": [Vector3(-1.0, 0.1, 0.0), Vector3(-5.0, 0.1, 0.2)]},
    # 东端水泥台这一格是本图唯一的反应小组：离玩家出生点 (13.6,0.15,0.2) 最近的一块 1F 空地。
    {"pos": Vector3(4.0, 0.1, -1.0), "patrol": [Vector3(4.0, 0.1, -1.0), Vector3(2.0, 0.1, -0.4)], "behavior": "rush"},
    {"pos": Vector3(-14.0, 0.1, 0.2), "patrol": [Vector3(-14.0, 0.1, 0.2), Vector3(-11.0, 0.1, 0.6)]},
    # ---- 后巷（破窗那条路线的守方；6 扇一层北窗现在全都能翻）----
    {"pos": Vector3(-10.0, 0.1, -18.0), "patrol": [Vector3(-10.0, 0.1, -18.0), Vector3(-14.0, 0.1, -18.0)], "behavior": "hold"},
    {"pos": Vector3(4.0, 0.1, -18.0), "patrol": [Vector3(4.0, 0.1, -18.0), Vector3(0.0, 0.1, -18.0)], "behavior": "hold"},
    # ---- 储物棚里那一格（在锁门后面，洞口是导航图上的开口所以仍走得到）----
    # 固定哨，实测定的：棚内净 3.2×2.0m，那口 crate_wood_s 在 (-16.3,-2.0) 占掉西半间，
    # 再让开 agent_radius 0.375，连续可走段只剩 1.3m —— 够不着「走得出 0.8m」的 1.8m 门槛。
    {"pos": Vector3(-15.8, 0.1, -2.8), "patrol": [], "behavior": "hold"},
    # ---- 附楼三间 ----
    {"pos": Vector3(-10.2, 0.1, 7.6), "patrol": [Vector3(-10.2, 0.1, 7.6), Vector3(-10.2, 0.1, 4.6)], "behavior": "hold"},
    {"pos": Vector3(-8.7, 0.1, 6.2), "patrol": [Vector3(-8.7, 0.1, 6.2), Vector3(-6.0, 0.1, 6.2)], "behavior": "hold"},
    {"pos": Vector3(-2.8, 0.1, 7.2), "patrol": [Vector3(-2.8, 0.1, 7.2), Vector3(-2.8, 0.1, 5.2)], "behavior": "hold"},
]


static func enemy_pick(sd: int) -> Array[int]:
    var indices: Array[int] = []
    for i in SPAWNS.size():
        if (SPAWNS[i]["pos"] as Vector3).distance_to(PLAYER_ENTRY) > LB.LANDING_SAFE:
            indices.append(i)
    var rng := RandomNumberGenerator.new()
    rng.seed = sd
    for i in range(indices.size() - 1, 0, -1):
        var j := rng.randi_range(0, i)
        var tmp := indices[i]
        indices[i] = indices[j]
        indices[j] = tmp
    return indices


## 狙击手不给"高的地方"，给"看得远的那头"：二层（外廊与房里）能压住院子与行车带，
## 后巷那两名能沿墙根打 20m 以上的直線；冲锋兵留在 1F 与前廊 —— 门堆叠那侧的近身压力。
static func assign_kinds(picked: Array, plan: Dictionary) -> Dictionary:
    var long_shot: Array[int] = []
    for idx in picked:
        var p: Vector3 = SPAWNS[idx]["pos"]
        if p.y >= 3.0 or p.z < -16.0:
            long_shot.append(idx)
    var kinds := {}
    for i in mini(int(plan.get("marksmen", 2)), long_shot.size()):
        kinds[long_shot[i]] = Enemy.Kind.MARKSMAN
    # 反应小组 = 表里明写 behavior=="rush" 的那一格。以前按"1F 且 z>=-9"撒 3 个 RUSH 兵种，
    # 落点大半是据守岗；兵种跟着坐标、姿态跟着另一套坐标，两边会打架。
    var rush_left := int(plan.get("rush", 3))
    for idx in picked:
        if rush_left <= 0:
            break
        if kinds.has(idx):
            continue
        if _behavior_for(SPAWNS[idx]["pos"] as Vector3) != "rush":
            continue
        kinds[idx] = Enemy.Kind.RUSH
        rush_left -= 1
    return kinds


## 行为姿态按哨位坐标自动决定（SPAWN 里显式写 "behavior" 的覆盖这张表）：
##   二层（y ≥ 3.0）        → hold  守住楼上，等玩家上来
##   后巷（z < -16）          → hold  守破窗那 6 扇一层北窗
##   附楼（z > 4）            → hold  守任务房与人质
##   前廊 / 车位 / 草坪（1F 且 z ∈ [-11.4, 4]）→ rush  alerted 就往院子里冲
##   一层客房（z ∈ [-16,-11.4]）→ ""（spawn 时退回 behavior_of_kind）
## 储物棚那一格与二层、附楼一样显式写死 hold：它不在任何一条坐标区里（在院子的西南角）。
static func _behavior_at(pos: Vector3) -> String:
    # 2026-10-11 据守改造。原来最后那条「前廊 / 车位 / 草坪（1F 且 z∈[-11.4,4]）→ rush」
    # 一开局往院子里放 8 个主动出击的人（28 格里抽 12），加上"一层客房 → 兜底 patrol"，
    # 等于全场一半会自己找上门 —— 与审查稿 2.2 的「70~80% 据守、每图 0~2 个反应小组」直接冲突。
    # 现在：只有**院子**（车位带 + 草坪那 6 格）算外围巡逻 ≈ 18%，
    # 前廊、二层、后巷、附楼、客房一律据守；反应小组只有表里明写 behavior="rush" 的那 1 格。
    if pos.y < 1.0 and pos.z >= -7.0 and pos.z <= 4.0:
        return "patrol"
    return ""


## 表里明写 > 坐标推算。assign_kinds 与 spawn_enemies 都问这一个函数。
static func _behavior_for(pos: Vector3) -> String:
    for def in SPAWNS:
        if (def["pos"] as Vector3) == pos and String(def.get("behavior", "")) != "":
            return String(def["behavior"])
    return _behavior_at(pos)


## 小队编号按这张图自己的分区：院 0 / 一层前廊与客房 1 / 二层 2 / 附楼 3 / 后巷 4
static func _squad_of(pos: Vector3) -> int:
    if pos.y >= 3.0:
        return 2
    if pos.z < -16.0:
        return 4
    if pos.z > 4.0:
        return 3
    if pos.z >= -11.4:
        return 0
    return 1


static var _used: Array[Vector3] = []


static func spawn_enemies(root: Node3D, sd: int, plan: Dictionary = {}) -> int:
    var use_plan: Dictionary = plan if not plan.is_empty() else PLAN_STD
    seed(sd)
    _used.clear()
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
        e.position = pos + Vector3(randf_range(-0.5, 0.5), 0.0, randf_range(-0.5, 0.5))
        for p in def["patrol"]:
            e.patrol_points.append(p)
        e.squad_id = _squad_of(pos)
        var desired: String = String(def.get("behavior", ""))
        if desired == "":
            desired = _behavior_at(pos)
        if desired == "":
            desired = Enemy.behavior_of_kind(e.kind)
        e.behavior = desired
        _used.append(e.position)
        count += 1
    return count


## 人质候选：4 组各 3 格，抽 2 组上场（口径仍是 2 名 —— 为了让 S 线不漂移）。
## 每组三格分处不同房间：抽到的那间正好站着嫌犯就换下一间（与两张老图同一句理由）。
## 1F 东侧那一格（2.30）在**锁着的 6 号房**里：踹门冲法最容易先打死他。
const HOSTAGE_SPOTS := [
    [Vector3(-15.20, 0.1, -12.6), Vector3(-4.70, 0.1, -12.6), Vector3(2.30, 0.1, -12.6)],
    [Vector3(-11.70, 3.3, -12.6), Vector3(-1.20, 3.3, -12.6), Vector3(-8.20, 3.3, -12.6)],
    [Vector3(2.30, 3.3, -12.6), Vector3(-15.20, 3.3, -12.6), Vector3(-12.0, 0.1, -10.3)],
    [Vector3(-11.5, 0.1, 7.2), Vector3(-7.2, 0.1, 5.9), Vector3(-3.6, 0.1, 6.6)],
]
const HOSTAGE_CLEAR := 3.0


## 物证台面：y = 台面顶 + 0.15（证据盒高 0.30 的一半）。顶高由规格自己算：
## service_counter 0.95 / 收银机坐在柜台上＝1.90 / desk 0.75 / chest 0.60 / crate_m 1.00 /
## workbench 0.85 / nightstand 0.50 / car_body 0.88 / arcade_cabinet 1.70 / crate_wood_s 0.60
## 房里那两格的坐标按 `_room_set` 的摆法算出来（床头柜在哪面墙，取决于该间是 v0 还是 v2）。
const EVIDENCE_SPOTS := [
    {"label": "住客登记簿与现金单", "spots": [
        Vector3(-11.5, 1.10, 6.0),        # 前台柜台面
        Vector3(-12.9, 0.90, 8.2),        # 班表桌
        Vector3(-11.0, 2.05, 6.0),        # 柜台上的收银机顶
        Vector3(-8.3, 0.75, 5.0),         # 布草间那口木箱
    ]},
    {"label": "通联记录与钥匙牌", "spots": [
        Vector3(-0.60, 3.85, -15.2),      # 二层 5 号房床头柜（v0：柜在床的东侧）
        Vector3(-9.10, 0.65, -15.3),      # 一层 3 号房床头柜（v2：柜在床的东侧偏西）
        Vector3(-6.1, 1.15, 5.0),         # 布草间货箱
        Vector3(-3.9, 1.00, 4.9),         # 设备间工作台
    ]},
    {"label": "后备箱里的包裹单", "spots": [
        Vector3(-15.05, 1.03, -7.9),      # 头车的车头（顶棚只在车身中段，车头才放得住东西）
        Vector3(-1.30, 1.03, -7.9),       # 第三辆车的车头
        Vector3(4.6, 1.85, -4.6),         # 自助机顶
        Vector3(-16.3, 0.75, -2.0),       # 储物棚里那口木箱（西南角，门朝草坪）
    ]},
]


static func spawn_hostages(root: Node3D, sd: int) -> int:
    seed(sd + 7717)
    var holder := Node3D.new()
    holder.name = "Hostages"
    root.add_child(holder)
    var rng := RandomNumberGenerator.new()
    rng.seed = sd + 5271
    # 从 4 组候选里抽 2 组（组与组的位置互不重叠，抽到谁家的房间就归谁）
    var order: Array[int] = [0, 1, 2, 3]
    for i in range(order.size() - 1, 0, -1):
        var j := rng.randi_range(0, i)
        var t := order[i]
        order[i] = order[j]
        order[j] = t
    var count := 0
    for gi in range(2):
        var spots: Array = HOSTAGE_SPOTS[order[gi]]
        var base: Vector3 = _farthest_spot(spots)
        for cand in spots:
            if not _too_close(cand, HOSTAGE_CLEAR):
                base = cand
                break
        var h := Hostage.new()
        holder.add_child(h)
        h.position = base + Vector3(randf_range(-0.3, 0.3), 0.0, randf_range(-0.3, 0.3))
        count += 1
    return count


static func spawn_evidence(root: Node3D, sd: int) -> int:
    var holder := Node3D.new()
    holder.name = "Evidence"
    root.add_child(holder)
    var layout := evidence_layout(sd)
    for i in layout.size():
        var ev := Evidence.new()
        holder.add_child(ev)
        ev.setup(String(EVIDENCE_SPOTS[i]["label"]), layout[i])
    return layout.size()


static func evidence_layout(sd: int) -> Array[Vector3]:
    var rng := RandomNumberGenerator.new()
    rng.seed = sd + 33711
    var out: Array[Vector3] = []
    for group in EVIDENCE_SPOTS:
        var spots: Array = group["spots"]
        var pick: Vector3 = spots[rng.randi_range(0, spots.size() - 1)]
        for cand in spots:
            if _far_from(cand, out, 2.5) and not _too_close(cand, 2.0):
                pick = cand
                break
        out.append(pick)
    return out


static func _far_from(pos: Vector3, list: Array, dist: float) -> bool:
    for p in list:
        if pos.distance_to(p as Vector3) < dist:
            return false
    return true


static func _too_close(pos: Vector3, dist: float) -> bool:
    for p in _used:
        if p.distance_to(pos) < dist:
            return true
    return false


static func _farthest_spot(spots: Array) -> Vector3:
    var best: Vector3 = spots[0]
    var far := -1.0
    for p in spots:
        var d := 1e9
        for u in _used:
            d = minf(d, p.distance_to(u))
        if d > far:
            far = d
            best = p
    return best
