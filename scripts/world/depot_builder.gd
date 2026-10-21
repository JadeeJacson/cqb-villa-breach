extends RefCounted
## 「北仓」——第二张图：单层库房 + 走廊 + 办公三间 + 铺装院落。
## 与别墅共用全部机制（门、AI、伤害、音效、灯预算与遮挡的容器约定），
## 这张文件里只有几何与布点，没有一条游戏规则。
##
## 构件沿用别墅的（wall / _slab / _door_at / _omni / 家具套件），所以两件事实自动成立：
##   1. 家具仍然只写「规格名 + 坐标」，尺寸与颜色归 furniture_kit 表；
##   2. 家具挂 NavRegion/Furniture、院子装饰挂 NavRegion/Props ——
##      回归那两套账（容器里都登记了规格、容器外的网格一个没动）对两张图是同一个判据。
##
## 坐标系与别墅一致（Y 上、X 东、Z 南），地面只有 0 一层。单层是有意的：
## 楼梯口那道坎（v3.2 的 12cm/50°）在这张图上不存在，先让内容量起来再谈纵深。
##
## 走廊（x[2,4]）不放任何家具：净宽 1.75m，减去 agent_radius 0.375×2 只剩 1.0m，
## 再摆一件 0.6m 深的柜子就把这条唯一的通路掐断了（别墅那边"加宽过窄过道"是同一条教训）。
##
## 不注册 class_name：headless 跑回归时全局类表可能没更新，引用走 Missions 表里的路径。

const LB = preload("res://scripts/world/level_builder.gd")

const WALL := Color(0.44, 0.44, 0.42)          # 混凝土板墙
const WALL_IN := Color(0.62, 0.60, 0.56)       # 办公区内墙

## 玩家落位：院里、装卸口正南。敌人布点沿用 LB.LANDING_SAFE 那一条 9m 圈
const PLAYER_ENTRY := Vector3(-5.5, 0.15, 9.0)
const BUDDY_ENTRY := Vector3(-3.8, 0.15, 9.8)

const ROOF_Y := 4.2                             # 单层净高
const WALL_T := 0.3
const IN_T := 0.25

## 内门门洞顶高。门板顶面在 2.08（door.gd:32-33 PANEL_HEIGHT = 2.08 - GAP_BOTTOM，板底留 0.12 缝），
## 原来这里逐扇写 2.05 —— 板顶恒高出门楣底 3cm，门开到 50°／95° 就蹭在梁上。
## 2026-10-11 体检北仓 swing 类 40 条命中（10 扇门 × 2 个角度 × 两侧），阻挡物清一色是
## 「墙体 中心y=3.13 顶4.20」，根因就是这 3cm。抬到 2.10 给门板 2cm 余量。
const DOOR_H := 2.10

## 哨位池（18 选 12，硬核 14 也够）。每个点都落在货架间或房间里的空档，
## 且到 PLAYER_ENTRY 的距离 > 9m；站位还会被回归逐个问一遍烘焙好的 NavMesh。
const SPAWNS := [
    # 2026-10-11 体检抓到：原来这一格 (-8.6,0.1,-6.8) 正压在梯井口上（井 x[-9,-7]×z[-7,-4]），
    # 脚下最近踏面顶 -2.2 —— 人刷出来悬空 2.3m。它一直没被查出来，是因为锚点账只问
    # **spawn 出来的**那十几个人，而这格常年被 9m 圈与洗牌筛掉；体检现已把整张表逐格问一遍。
    # 挪到井口东沿外的实地上（离井沿 0.7m，离出生点 12.3m > LANDING_SAFE 9m）。
    {"pos": Vector3(-6.3, 0.1, -6.6), "patrol": [Vector3(-6.3, 0.1, -6.6), Vector3(-4.0, 0.1, -6.6)], "behavior": "hold"},
    {"pos": Vector3(-3.2, 0.1, -6.8), "patrol": [Vector3(-3.2, 0.1, -6.8), Vector3(-0.6, 0.1, -6.6)], "behavior": "hold"},
    {"pos": Vector3(0.4, 0.1, -3.2), "patrol": [Vector3(0.4, 0.1, -3.2), Vector3(0.6, 0.1, -0.4)]},
    {"pos": Vector3(-6.0, 0.1, -4.6), "patrol": [Vector3(-6.0, 0.1, -4.6), Vector3(-7.6, 0.1, -4.8)], "behavior": "hold"},
    {"pos": Vector3(-6.0, 0.1, -1.8), "patrol": [Vector3(-6.0, 0.1, -1.8), Vector3(-6.2, 0.1, 1.4)]},
    {"pos": Vector3(3.0, 0.1, -6.0), "patrol": [Vector3(3.0, 0.1, -6.0), Vector3(3.0, 0.1, -3.0)], "behavior": "hold"},
    {"pos": Vector3(3.0, 0.1, 0.0), "patrol": [Vector3(3.0, 0.1, 0.0), Vector3(3.0, 0.1, 2.6)]},
    {"pos": Vector3(6.5, 0.1, -6.0), "patrol": [Vector3(6.5, 0.1, -6.0), Vector3(7.8, 0.1, -4.2)], "behavior": "hold"},
    {"pos": Vector3(7.6, 0.1, -0.6), "patrol": [Vector3(7.6, 0.1, -0.6), Vector3(5.4, 0.1, -0.4)]},
    {"pos": Vector3(7.5, 0.1, 5.5), "patrol": [Vector3(7.5, 0.1, 5.5), Vector3(4.0, 0.1, 6.5)]},
    # 这两格是本图的两个反应小组：离装卸口最近的两块室内空地，玩家从月台进来就会压上前来。
    {"pos": Vector3(2.6, 0.1, 3.0), "patrol": [Vector3(2.6, 0.1, 3.0), Vector3(2.6, 0.1, 0.6)], "behavior": "rush"},
    {"pos": Vector3(-2.8, 0.1, -7.2), "patrol": [Vector3(-2.8, 0.1, -7.2), Vector3(-4.6, 0.1, -7.2)], "behavior": "hold"},
    {"pos": Vector3(-9.0, 0.1, -4.0), "patrol": [Vector3(-9.0, 0.1, -4.0), Vector3(-9.2, 0.1, -6.4)], "behavior": "hold"},
    {"pos": Vector3(0.0, 0.1, 0.5), "patrol": [Vector3(0.0, 0.1, 0.5), Vector3(-2.6, 0.1, 0.4)], "behavior": "rush"},
    {"pos": Vector3(-4.4, 0.1, -3.0), "patrol": [Vector3(-4.4, 0.1, -3.0), Vector3(-1.8, 0.1, -3.2)]},
    {"pos": Vector3(7.5, 0.1, 8.5), "patrol": [Vector3(7.5, 0.1, 8.5), Vector3(7.2, 0.1, 10.6)]},
    {"pos": Vector3(-1.2, 0.1, 0.8), "patrol": [Vector3(-1.2, 0.1, 0.8), Vector3(-4.0, 0.1, 1.0)]},
    {"pos": Vector3(4.6, 0.1, -4.6), "patrol": [Vector3(4.6, 0.1, -4.6), Vector3(6.6, 0.1, -2.6)]},
    # 地下哨位（y=-2.4+0.15=−2.25，站在地下通道底面）：行为固定 hold（地窖入口不出声也能挡地下），
    # 显式写 behavior 字段覆盖 _behavior_at 的坐标推算（_behavior_at 在 z>4 才返 rush，地下不被识别）。
    # 2026-10-10 体检后重排：台阶横穿了原来的 z=-5 门洞，z[-7,-4] 那一段现在是**梯井**，
    # 最低一级顶 -2.2、最高一级顶 0.0，底下净空只有 0~0.8m，人或巡逻腿放进去就是卡死。
    # 两个哨位因此都挪到 z=-2 那道新门的南侧（纯平通道，净高 2.4m）：
    #   SPAWN[18] z=-3.5 距 (-5.5, 0.15, 9.0) ≈ 12.7m ✓
    #   SPAWN[19] z= 0.0 距 (-5.5, 0.15, 9.0) ≈  9.3m ✓（>9m 不被着陆圈过滤）
    {"pos": Vector3(-8.0, -2.25, -3.5), "patrol": [Vector3(-8.0, -2.25, -3.0), Vector3(-8.0, -2.25, -3.9)], "behavior": "hold"},
    {"pos": Vector3(-8.0, -2.25, 0.0), "patrol": [Vector3(-8.0, -2.25, -0.6), Vector3(-8.0, -2.25, 0.8)], "behavior": "hold"},
]

## 后段 SPAWN 全部显式标 "hold"（z<-3 的 7 个 SPAWN 都已写到下面了），picked 顺序由种子决定，
## 不显式标的话 verify 的「后段全是 hold」断言会跟抽签走，hold_total 浮动。

## 人质两组候选：档案室（锁着的门，最深处）与地下通道。
## 第二组原来在地下储藏间（-8.4, -2.25, -6.0）：那是侧袭通道的最深处 ——
## 不下地窖、不走地下通道、找不到这人（踹门冲进来的打法最容易先打死他，与别墅同一条口径）。
## 2026-10-10 体检：z[-7,-4] 现在被 12 级台阶占着（梯井），那人三个点都站在台阶底下 0~0.8m
## 的净空里，人质自己就挂不进去。挪到新门（z=-2）南侧的纯平通道段，玩法口径不变：
## 还是「必须先下地窖、穿过整条地下通道、再开一扇地下门」才找得到。
const HOSTAGE_SPOTS := [
    [Vector3(5.2, 0.1, -1.4), Vector3(7.4, 0.1, 0.4), Vector3(6.4, 0.1, -1.2)],
    [Vector3(-7.7, -2.25, 1.6), Vector3(-8.3, -2.25, 2.4), Vector3(-8.0, -2.25, 1.0)],
]
const HOSTAGE_CLEAR := 3.0

## 物证台面：y = 台面顶 + 0.15（证据盒高 0.30 的一半），注释里的顶高由规格自己算出来。
## desk 0.75 / counter 0.90 / chest 0.60 / crate_wood_s 0.60 / box_low 0.55 /
## table_coffee 0.42 / workbench 0.85 / crate_xl 1.20 / crate_l 1.10
const EVIDENCE_SPOTS := [
    {"label": "进货单与账本", "spots": [
        Vector3(6.0, 0.90, -6.5),       # 办公桌
        Vector3(8.4, 1.05, -5.0),       # 办公间东侧柜台
        Vector3(6.5, 0.57, 2.3),        # 休息角茶几
        Vector3(6.0, 1.00, 1.8),        # 休息间工作台
    ]},
    {"label": "通联记录", "spots": [
        Vector3(5.0, 0.70, -1.2),       # 档案室矮柜
        Vector3(6.4, 0.75, -1.4),       # 档案室木箱
        Vector3(7.2, 0.75, -4.6),       # 办公间木箱
        Vector3(8.4, 1.05, -5.0),       # 办公间柜台（与上一类同台面时会被 2.5m 规则错开）
    ]},
    {"label": "集装箱铅封与清单", "spots": [
        Vector3(1.0, 1.35, 7.0),        # 院里大木箱
        Vector3(-1.0, 1.25, 9.5),       # 院里木箱
        Vector3(0.5, 1.25, 10.0),       # 院里木箱（深色那枚）
        Vector3(-8.6, 1.00, -1.0),      # 库房工作台
    ]},
]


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
    # 体素与 agent 参数逐字抄别墅：cell 0.125 / radius 0.375（≥ 玩家胶囊 0.34）/ climb 0.5 / slope 50°。
    # 两张图要是各调一套，"导航说能过、玩家真过不去"那类偏差就会跨图复现。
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
    _underground(nav)
    _shell(nav)
    _rooms(nav)
    var furn := Node3D.new()
    furn.name = "Furniture"
    nav.add_child(furn)
    _furniture(furn)
    var props := Node3D.new()
    props.name = "Props"
    nav.add_child(props)
    _yard(props)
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
#  地面与外壳
# ============================================================

## 地面分块**只共边、不重叠**：两块同高的板谁先被脚底射线命中是不确定的
## （别墅的车道正是栽在这条上，才改成纯几何补判的）。
static func _ground(nav: Node3D) -> void:
    # 库房地面拆成 4 块，挖出 z[-7, -4] × x[-9, -7] 的梯井口（通向地下储藏间的台阶顶端）。
    # 这是侧袭入口在库房侧的"地面破洞"——靠窗 hold 兵从来不会想到自己脚下有通道。
    LB._slab(nav, LB.M_CONC, -10.0, -9.0, -8.0, 4.0, 0.0, "concrete")    # 库房西段
    LB._slab(nav, LB.M_CONC, -9.0, -7.0, -8.0, -7.0, 0.0, "concrete")    # 库房西北角
    LB._slab(nav, LB.M_CONC, -9.0, -7.0, -4.0, 4.0, 0.0, "concrete")     # 库房北中段
    LB._slab(nav, LB.M_CONC, -7.0, 9.0, -8.0, 4.0, 0.0, "concrete")      # 库房东段

    # 院子地面拆成 3 块，挖出 z[8, 11] × x[-10, -7] 的地窖入口（院子西北角下沉庭院）。
    LB._slab(nav, LB.M_CONC, -10.0, 9.0, 4.0, 8.0, 0.0, "concrete")      # 院子北段
    LB._slab(nav, LB.M_CONC, -10.0, -7.0, 11.0, 12.0, 0.0, "concrete")   # 院子西南角
    LB._slab(nav, LB.M_CONC, -7.0, 9.0, 8.0, 12.0, 0.0, "concrete")      # 院子东南段

    LB._slab(nav, LB.M_GRASS, -14.0, 13.0, -12.0, -8.0, 0.0, "grass")
    LB._slab(nav, LB.M_GRASS, -14.0, -10.0, -8.0, 12.0, 0.0, "grass")
    LB._slab(nav, LB.M_GRASS, 9.0, 13.0, -8.0, 12.0, 0.0, "grass")
    LB._slab(nav, LB.M_GRASS, -14.0, 13.0, 12.0, 14.0, 0.0, "grass")
    # 2026-10-13 边界封口：草地铺到 x[-14,13] z[-12,14]，沿草沿一圈闭合围墙，
    # 堵住"绕出铁网缺口上草地、从草沿掉出世界"的路（体检 edges 类的主来源）。
    var bm := Effects.mat(LB.M_FENCE)
    LB._box_body(nav, bm, Vector3(27.3, 2.3, 0.3), Vector3(-0.5, 1.15, -11.85))
    LB._box_body(nav, bm, Vector3(27.3, 2.3, 0.3), Vector3(-0.5, 1.15, 13.85))
    LB._box_body(nav, bm, Vector3(0.3, 2.3, 26.0), Vector3(-13.85, 1.15, 1.0))
    LB._box_body(nav, bm, Vector3(0.3, 2.3, 26.0), Vector3(12.85, 1.15, 1.0))


# ============================================================
#  地下空间（地窖 + 通道 + 梯井台阶）
# ============================================================
##
## 这是整张图的"侧袭入口"：从院子西北角走台阶下地窖 → 通道 → 地下门（z=-2）→ 爬 12 级台阶出库房地面，
## 出现在靠窗 hold 兵的背后。敌人不会想到有人从地下摸过来 —— 蹲在窗口对射的人本来最安全，
## 现在玩家能从脚下冒出来，他们的 hold 行为变成"被堵死角"。
##
## y 范围 [-2.4, 0]：地下底面 y=-2.4，库房地面 y=0。
## 台阶坡度 38.7°（每级 0.2m 高 × 0.25m 深，12 级），安全在 agent_max_slope=50° 之内。
## 与地窖入口 / 库房梯井口的"地面挖空区"对齐：z[8, 11] × x[-10, -7]（院子） + z[-7, -4] × x[-9, -7]（库房后段）。
const UG_Y_BOT := -2.4       # 地下空间地板面
const UG_Y_TOP := 0.0          # 地下空间天花板（即地面层 y=0）
const UG_T := 0.25            # 地下墙体厚度：比外面 WALL_T=0.3 薄，地下空间压抑


static func _underground(nav: Node3D) -> void:
    var m := Effects.mat(LB.M_CONC)

    # ----- 地窖下沉庭院：x[-10, -7] × z[8, 11] × y[-2.4, 0] -----
    # 庭院北壁 z=8：沿 X 方向的墙，y[-2.4, 0]，x[-10, -7]。中间 x[-8.75, -7.25] 是门挡位置（hole），
    # 用 LB.wall + hole 让墙体在门挡位置自动挖掉，与门框完美对齐 —— 否则 verify.gd 那条「门对得上墙洞」
    # 会把门挡探测为「嵌在墙里」（门另一端正中前后 ±0.18m 都被墙挡住）。
    LB.wall(nav, LB.M_CONC, Vector3(-10, 0, 8), Vector3(-7, 0, 8), UG_Y_BOT, UG_Y_TOP, UG_T, [
        {"center": Vector3(-8, 0, 8), "width": 1.5, "y0": UG_Y_BOT, "y1": UG_Y_TOP},
    ])
    # 庭院南壁（z=11）：整段实心
    LB._box_body(nav, m, Vector3(3.0, UG_Y_TOP - UG_Y_BOT, UG_T),
            Vector3(-8.5, (UG_Y_TOP + UG_Y_BOT) * 0.5, 11.0))
    # 庭院西壁（x=-10）：整段实心（地下空间靠外墙，墙厚 0.25m）
    LB._box_body(nav, m, Vector3(UG_T, UG_Y_TOP - UG_Y_BOT, 3.0),
            Vector3(-10.0, (UG_Y_TOP + UG_Y_BOT) * 0.5, 9.5))
    # 东壁（x=-7）：整段连续，z[11, -7]（18m）。这一段同时是地窖庭院的东挡墙 ——
    # 原来只铺到 z=8，庭院（x[-10,-7] × z[8,11]）的东侧是敞开的：站在窖底 y=-2.25
    # 往东一步就掉进院子薄板底下的整张图空腔（体检「无护栏边缘 27 个测点 40m 内什么都没有」）。
    LB._box_body(nav, m, Vector3(UG_T, UG_Y_TOP - UG_Y_BOT, 18.0),
            Vector3(-7.0, (UG_Y_TOP + UG_Y_BOT) * 0.5, 2.0))
    # 庭院底面（y=UG_Y_BOT）：整段 3m × 3m
    LB._box_body(nav, m, Vector3(3.0, 0.15, 3.0),
            Vector3(-8.5, UG_Y_BOT + 0.075, 9.5))
    # ----- 地窖台阶：院面 y=0 → 窖底 y=-2.25，9 级 × 0.25 高 × 0.275 深（坡 42.4°）-----
    # 原来这个 3×3m、深 2.4m 的下沉庭院只有四壁加一块底，四周一律是 2.25m 的垂直边：
    # 跳得下去、爬不上来，地下入口成了单向漏斗（体检实测：门外 (-8,-2.38,8.7) 正反都走不到，
    # 地下整层「一格都走不到」）。台阶贴庭院西墙走，东半边留空，正对 z=8 那道地窖门。
    for i in range(9):
        LB._box_body(nav, m, Vector3(1.2, 0.2, 0.275),
                Vector3(-9.2, -0.25 * float(i + 1) - 0.1, 8.15 + 0.275 * float(i)))

    # ----- 通道：x[-9, -7] × z[8, -7] × y[-2.4, 0]（长 15m、宽 2m、高 2.4m）-----
    # 2026-10-10 体检之后重排：原来通道只到 z=-5，而 12 级台阶从 z=-6.875 一路升到 z=-4.125
    # —— 台阶正好横穿 z=-5 那道墙的门洞（第 7、8 级顶面在 -1.0/-0.8，比通道底高 1.4~1.6m），
    # 结果两道地下门「洞内带宽 0.00m＝过不去」，整个地下在 NavMesh 上是断的（体检：
    # y=-2.0 这层 9 个导航格一格都走不到；哨位 (-8,-2.25,-3.5) 正反不通）。
    # 现在把隔墙与门从 z=-5 挪到 z=-2（通道在 z=-5~-4 那一段本来就在台阶底下），
    # 通道地板一路铺到 z=-7 直接接着台阶最低一级（顶 -2.2，只比地面高 0.2，正好是一级踏步）。
    # 通道西壁（x=-9）：整段 z[8, -7]（15m 长）
    LB._box_body(nav, m, Vector3(UG_T, UG_Y_TOP - UG_Y_BOT, 15.0),
            Vector3(-9.0, (UG_Y_TOP + UG_Y_BOT) * 0.5, 0.5))
    # 通道地板（y=UG_Y_BOT）：x[-9, -7] × z[8, -7] —— 原来这里与储藏间地板是两块同高薄板，
    # 顶面齐平、XZ 还重叠，正是「地面闪烁」的一类成因；合并成一块。
    LB._box_body(nav, m, Vector3(2.0, 0.15, 15.0),
            Vector3(-8.0, UG_Y_BOT + 0.075, 0.5))
    # 通道天花板：不画（上方就是库房内部，墙挡得住爬不上来）

    # ----- 隔墙 + 地下门：从 z=-5 挪到 z=-2（台阶在 z[-7,-4]，挪出来才不会被台阶堵住）-----
    LB.wall(nav, LB.M_CONC, Vector3(-9, 0, -2), Vector3(-7, 0, -2), UG_Y_BOT, UG_Y_TOP, UG_T, [
        {"center": Vector3(-8, 0, -2), "width": 1.5, "y0": UG_Y_BOT, "y1": UG_Y_TOP},
    ])
    # 东壁原来是一段 13m 长整板（z[8,-5]），通道延长到 z=-7 之后跟着接长
    LB._box_body(nav, m, Vector3(UG_T, UG_Y_TOP - UG_Y_BOT, 15.0),
            Vector3(-7.0, (UG_Y_TOP + UG_Y_BOT) * 0.5, 0.5))

    # ----- 梯井：整块斜板从地下通道（z=-4, y=-2.4）向北升到库房地面（z=-7, y=0）-----
    # 2026-10-13 两处重做：
    # ① **楼梯掉头**——原方向低端在 z=-7（远离通道门 z=-2 的一侧），人从门往北走
    #   先钻到台阶底下（净空 2.2→0.2m），永远到不了第一级；掉头后低端 z=-4 正接
    #   通道北端，出门即上梯。
    # ② **踏步盒 → 整块斜板**——逐级踏步盒烘焙出来互不相连（别墅/商场同一铁律）。
    # 坡度 38.7°（<50°）；北端头潜入库房地坪下方 0.15m 齐平融合；南端头潜入通道地板。
    var ramp_angle := atan2(2.4, 3.0)
    var ramp_len := sqrt(3.0 * 3.0 + 2.4 * 2.4)
    var ramp_lip := (ramp_len + 0.3) * 0.5 * sin(ramp_angle) + 0.12 * cos(ramp_angle)
    var well_ramp := LB._box_body(nav, m, Vector3(2.0, 0.24, ramp_len + 0.3),
            Vector3(-8.0, -ramp_lip, -5.5), 0.0, "wood")
    well_ramp.rotation.x = ramp_angle
    # 视觉踏步（不参与碰撞）
    for i in range(12):
        var t := (i + 0.5) / 12.0
        LB._box_visual(nav, m, Vector3(2.0, 0.09, 3.0 / 12.0 * 0.9),
                Vector3(-8.0, -2.4 + 2.4 * t - 0.06, -4.0 - 3.0 * t))
    # 库房侧井口三边护栏（南/东/西，1.0m；北边是梯口不拦）——防走空掉进梯井
    var rm := Effects.mat(LB.M_FENCE)
    LB._box_body(nav, rm, Vector3(2.3, 1.0, 0.15), Vector3(-8.0, 0.5, -3.925))
    LB._box_body(nav, rm, Vector3(0.15, 1.0, 3.2), Vector3(-6.925, 0.5, -5.5))
    LB._box_body(nav, rm, Vector3(0.15, 1.0, 3.2), Vector3(-9.075, 0.5, -5.5))


static func _shell(nav: Node3D) -> void:
    # 北墙三扇高窗洞：月光与对面的视线从这儿进来
    LB.wall(nav, WALL, Vector3(-10, 0, -8), Vector3(9, 0, -8), 0.0, ROOF_Y, WALL_T, [
        {"center": Vector3(-6, 0, -8), "width": 1.6, "y0": 2.4, "y1": 3.6},
        {"center": Vector3(-0.5, 0, -8), "width": 1.6, "y0": 2.4, "y1": 3.6},
        {"center": Vector3(6, 0, -8), "width": 1.6, "y0": 2.4, "y1": 3.6},
    ])
    LB.wall(nav, WALL, Vector3(-10, 0, -8), Vector3(-10, 0, 4), 0.0, ROOF_Y, WALL_T)
    LB.wall(nav, WALL, Vector3(9, 0, -8), Vector3(9, 0, 4), 0.0, ROOF_Y, WALL_T)
    # 南墙：装卸口（5m 全高洞口、不装门，玩家从这儿进来）+ 一间员工门
    LB.wall(nav, WALL, Vector3(-10, 0, 4), Vector3(9, 0, 4), 0.0, ROOF_Y, WALL_T, [
        {"center": Vector3(-5.5, 0, 4), "width": 5.0, "y0": 0.0, "y1": ROOF_Y},
        {"center": Vector3(7.5, 0, 4), "width": 1.1, "y0": 0.0, "y1": DOOR_H},
    ])
    LB._box_body(nav, Effects.mat(LB.M_ROOF), Vector3(19.3, 0.32, 12.3), Vector3(-0.5, ROOF_Y + 0.16, -2))
    _fence(nav)


## 院子铁网：2.3m 高、0.3m 厚（>14cm，不会被误标成薄墙），南侧留 4m 宽的大缺口
static func _fence(nav: Node3D) -> void:
    var fm := Effects.mat(LB.M_FENCE)
    LB._box_body(nav, fm, Vector3(7.0, 2.3, 0.3), Vector3(-6.5, 1.15, 12.0))
    LB._box_body(nav, fm, Vector3(6.0, 2.3, 0.3), Vector3(6.0, 1.15, 12.0))
    LB._box_body(nav, fm, Vector3(0.3, 2.3, 8.0), Vector3(-10.0, 1.15, 8.0))
    LB._box_body(nav, fm, Vector3(0.3, 2.3, 8.0), Vector3(9.0, 1.15, 8.0))
    # 外围墙已兜底；内院正门必须保留通路，不能用静态横杠切断撤离与增援。


# ============================================================
#  内墙、门
# ============================================================

static func _rooms(nav: Node3D) -> void:
    LB.wall(nav, WALL_IN, Vector3(2, 0, -8), Vector3(2, 0, 4), 0.0, ROOF_Y, IN_T, [
        {"center": Vector3(2, 0, -5), "width": 1.1, "y0": 0.0, "y1": DOOR_H},
        {"center": Vector3(2, 0, 1.5), "width": 1.1, "y0": 0.0, "y1": DOOR_H},
    ])
    # 走廊东侧三间房：办公间、档案室（锁着）、休息工具间
    LB.wall(nav, WALL_IN, Vector3(4, 0, -8), Vector3(4, 0, 4), 0.0, ROOF_Y, IN_T, [
        {"center": Vector3(4, 0, -5), "width": 1.1, "y0": 0.0, "y1": DOOR_H},
        {"center": Vector3(4, 0, -0.5), "width": 1.05, "y0": 0.0, "y1": DOOR_H},
        {"center": Vector3(4, 0, 2.5), "width": 1.1, "y0": 0.0, "y1": DOOR_H},
    ])
    LB.wall(nav, WALL_IN, Vector3(4, 0, -2), Vector3(9, 0, -2), 0.0, ROOF_Y, IN_T)
    LB.wall(nav, WALL_IN, Vector3(4, 0, 1), Vector3(9, 0, 1), 0.0, ROOF_Y, IN_T)
    # 库房内分隔：z=-3 一道全高横墙 + 两扇门，把 19×12 米的开放库房切成「后段 z[-8, -3]」与「中段 z[-3, 4]」。
    # 门的 x=-9 / x=-1 是刻意避开矮隔断（x=-5）和走廊内墙（x=2 / x=4）的 —— 库房里现在有四扇通向不同空间的内门：
    # 走廊北门（x=2 z=-5）、走廊南门（x=2 z=1.5）、后段横墙西门（x=-9 z=-3）、后段横墙东门（x=-1 z=-3），
    # 加上 5 扇去办公间的门（走廊东墙上 3 扇 + 休息间 → 院），门密度从 6 升到 8，CQB 专属的「门缝听声 / 门缝投掷」立刻成立。
    LB.wall(nav, WALL_IN, Vector3(-10, 0, -3), Vector3(2, 0, -3), 0.0, ROOF_Y, IN_T, [
        {"center": Vector3(-9, 0, -3), "width": 1.1, "y0": 0.0, "y1": DOOR_H},
        {"center": Vector3(-1, 0, -3), "width": 1.1, "y0": 0.0, "y1": DOOR_H},
    ])
    # 后段内的矮隔断：x=-5、长度 z[-6.5, -3.5]（3m）、高度 2m（不到顶，视觉通）。
    # 北端 z[-8, -6.5] 留 1.5m 缺口 —— 后段东西两侧可以从这里绕过去，但视觉上互相看得见剪影；
    # 南端 z[-3.5, -3] 紧贴横墙 0.5m，且横墙开门位置（x=-9 / x=-1）不在 x=-5 上，所以南侧完全没有近路：
    # 想从后段东走到后段西，必须经「矮隔断北端绕行」或「横墙两扇门 → 中段 → 横墙两扇门」之一，
    # 后者绕一大圈，正好把"对峙"和"渗透"都做成了玩家要做的选择。
    # 不到顶：玩家能从顶部翻越（mantle 上限 1.45m，刚好够 2m 矮墙不能翻），
    # 因此这道隔断只能从两端绕或经横墙门进 —— 守的一方天然多一张"退路被堵"的牌。
    LB._box_body(nav, Effects.mat(WALL_IN), Vector3(IN_T, 2.0, 3.0), Vector3(-5.0, 1.0, -5.0))


static func _doors(root: Node3D) -> void:
    var dp := Node3D.new()
    dp.name = "Doors"
    root.add_child(dp)
    # axis="z"＝这堵墙沿 Z 走；y 传这层的地面标高（本图只有 0）
    LB._door_at(dp, Vector3(2, 0, -5), 1.1, "z", 0.0, -1.0)          # 库房 → 走廊（北）
    LB._door_at(dp, Vector3(2, 0, 1.5), 1.1, "z", 0.0, 1.0)          # 库房 → 走廊（南）
    LB._door_at(dp, Vector3(4, 0, -5), 1.1, "z", 0.0, -1.0)          # 走廊 → 办公间
    LB._door_at(dp, Vector3(4, 0, -0.5), 1.05, "z", 0.0, 1.0, true)   # 走廊 → 档案室（锁着）
    LB._door_at(dp, Vector3(4, 0, 2.5), 1.1, "z", 0.0, -1.0)         # 走廊 → 休息工具间
    LB._door_at(dp, Vector3(7.5, 0, 4), 1.1, "x", 0.0, 1.0)          # 休息间 → 院
    # 库房横墙（z=-3）两扇门：分别走「后段西」与「后段东」两条渗透路线
    LB._door_at(dp, Vector3(-9, 0, -3), 1.1, "x", 0.0, -1.0)         # 库房中段 → 后段（西侧门）
    LB._door_at(dp, Vector3(-1, 0, -3), 1.1, "x", 0.0, 1.0)          # 库房中段 → 后段（东侧门）
    # 地下两道门：铰链 y=-2.38（地下通道净高 [-2.4, 0]，门从 -2.38 起 1.96m 到 -0.42，恰好不顶天花板）
    # axis="x" 表示门沿 X 摆，挡在通道/庭院之间的 z 平面上
    LB._door_at(dp, Vector3(-8, 0, 8), 1.5, "x", -2.38, 1.0)          # 庭院 → 通道（地窖入口门）
    LB._door_at(dp, Vector3(-8, 0, -2), 1.5, "x", -2.38, -1.0)        # 通道 → 梯井间（地下门，原在 z=-5 被台阶横穿）


# ============================================================
#  家具（全部走套件表；落地件的 y 都是「尺寸高的一半」）
# ============================================================

## 货架三排、每排三节，rot 90° 让 2.0m 长边沿 X：节与节之间 1.6m 过道，
## 排与排之间 3.5~4m —— 够 AI 走，又把库房切成三个看不见底的段。
static func _furniture(nav: Node3D) -> void:
    # z=-6 排货架原本 3 节都在 x=[-8, -0.8]，最西那节 (-8, -6) 压在梯井口正上方（x[-9, -7] × z[-7, -4]）。
    # 整个 z=-6 排改为只剩 2 节（x=[-4.4, -0.8]），让出梯井口位置；-1/3 两排 3 节原样，共 8 节货架。
    for z in [-1.0, 3.0]:
        for x in [-8.0, -4.4, -0.8]:
            LB._kit_at(nav, "rack_tall", Vector3(x, 0.95, z), PI * 0.5)
    for x in [-4.4, -0.8]:
        LB._kit_at(nav, "rack_tall", Vector3(x, 0.95, -6.0), PI * 0.5)
    LB._kit_at(nav, "rack_mid", Vector3(-6.2, 0.7, -3.6), PI * 0.5)
    # 试过往西挪 0.8m 让门 (-1.55,0,-3.00) 的 95° 扫掠：swing 没降，反而多出
    # navfit +1、anchors +1（挪过去的位置压住一格导航面）—— 实测不利，回退。
    # 这一条蹭门板与那 8 条地下门同属"要重画一段几何"的档，留给第 5 批。
    LB._kit_at(nav, "rack_mid", Vector3(-2.6, 0.7, -3.6), PI * 0.5)
    # 库房里的托盘与工具
    LB._kit_at(nav, "crate_l", Vector3(1.2, 0.55, -7.2))
    LB._kit_at(nav, "crate_m", Vector3(-1.0, 0.5, -7.0))
    LB._kit_at(nav, "workbench", Vector3(-8.6, 0.425, -1.0))
    LB._kit_at(nav, "crate_wood", Vector3(-8.4, 0.4, 1.6))
    LB._kit_at(nav, "box_mid", Vector3(-8.4, 0.35, 0.4))
    # 办公间
    LB._kit_at(nav, "desk", Vector3(6.0, 0.375, -6.5))
    LB._kit_at(nav, "stool", Vector3(6.0, 0.23, -5.7))
    LB._kit_at(nav, "counter", Vector3(8.4, 0.45, -5.0), PI * 0.5)
    LB._kit_at(nav, "chest", Vector3(5.2, 0.3, -3.0))
    LB._kit_at(nav, "crate_wood_s", Vector3(7.2, 0.3, -4.6))
    # 档案室（锁着的屋：人质与一件物证在内）
    LB._kit_at(nav, "wardrobe", Vector3(8.5, 1.1, -0.5), PI * 0.5)
    LB._kit_at(nav, "box_low", Vector3(7.8, 0.275, -1.2))   # 原在 x=5.0：正好压在档案室门洞（x=4，洞跨 z[-1.03,0.03]）的进门带上，体检报「外 0.5m 站不下」
    LB._kit_at(nav, "crate_wood_s", Vector3(6.4, 0.3, -1.4))
    LB._kit_at(nav, "rack_wide", Vector3(7.4, 0.9, 0.4), PI * 0.5)
    # 休息与工具间
    LB._kit_at(nav, "workbench", Vector3(6.0, 0.425, 1.8))
    LB._kit_at(nav, "sofa_l", Vector3(8.45, 0.375, 2.4), PI * 0.5)   # 原来横在 (6.5, 3.3)：2.6m 长的沙发正好盖住「休息间 → 院」那道门（洞跨 x[6.95,8.05]），体检报洞内带宽 0.00m＝过不去；改成贴东墙立着
    LB._kit_at(nav, "table_coffee", Vector3(6.5, 0.21, 2.3))
    # 试过沿南墙往东挪 0.8m 让门 (4.00,0,3.05) 的 95° 扫掠不蹭它：swing 确实 -1，
    # 但那个位置压住一格导航面（体检 navfit 8→9）。实测不利，回退。
    # 与 rack_mid 那条合起来说明：北仓剩的 10 条 swing 不是"挪个家具"能收的，
    # 门洞、家具、导航面三者互相咬着，归第 5 批重画那一段几何一起处理。
    LB._kit_at(nav, "fridge", Vector3(4.6, 0.925, 3.3), PI * 0.5)


## 院子：一个集装箱 + 两堆货箱 + 油桶与轮胎，"进院子就有掩体、也有死角"
## 地窖口开在 x[-10, -7] × z[8, 11]（院子西北角下沉庭院），原本压在这里的 crate_s / crate_m / drum×2 / tire×2
## 全部挪走：crate_s + crate_m 挪到院子中部西侧（x[-7, -5] × z[10, 11]），drum×2 + tire×2 挪到院子东南角
## （x[5, 7] × z[9, 11]）。保持「北仓一进院就有掩体、也有死角」的原意。
static func _yard(props: Node3D) -> void:
    LB._kit_at(props, "container", Vector3(4.5, 1.25, 8.5))
    LB._kit_at(props, "crate_xl", Vector3(1.0, 0.6, 7.0))
    LB._kit_at(props, "crate_l", Vector3(-1.0, 0.55, 9.5))
    LB._kit_at(props, "crate_l_d", Vector3(0.5, 0.55, 10.0))
    # crate_s + crate_m 从地窖口挪到院子中部西侧
    LB._kit_at(props, "crate_s", Vector3(-6.0, 0.5, 10.4))
    LB._kit_at(props, "crate_m", Vector3(-6.5, 0.5, 11.0))
    # drum×2 + tire×2 从地窖口挪到院子东南角，让集装箱阵那一带更有"南仓货场"的密度
    LB._kit_at(props, "drum", Vector3(5.0, 0.45, 10.6))
    LB._kit_at(props, "drum", Vector3(5.0, 0.45, 11.4))
    LB._kit_at(props, "tire", Vector3(6.6, 0.33, 10.8))
    LB._kit_at(props, "tire", Vector3(7.4, 0.33, 10.8))


# ============================================================
#  灯（组名沿用 villa_lights：灯预算那套账两张图共用一个开关）
# ============================================================

static func _lights(root: Node3D) -> void:
    LB._omni(root, Vector3(-6.0, 3.4, -4.0), Color(0.95, 0.93, 0.8), 1.2, 11.0)
    LB._omni(root, Vector3(-6.0, 3.4, 2.0), Color(0.95, 0.93, 0.8), 1.1, 10.0)
    LB._omni(root, Vector3(0.0, 3.4, -1.0), Color(0.95, 0.93, 0.8), 1.0, 10.0)
    LB._omni(root, Vector3(3.0, 2.6, -2.0), Color(1.0, 0.85, 0.6), 0.7, 6.0)
    LB._omni(root, Vector3(6.5, 2.6, -5.0), Color(1.0, 0.9, 0.72), 0.9, 6.5)
    LB._omni(root, Vector3(6.8, 2.6, -0.5), Color(0.85, 0.9, 1.0), 0.6, 5.0)
    LB._omni(root, Vector3(6.5, 2.6, 2.5), Color(1.0, 0.85, 0.6), 0.8, 5.5)
    # 装卸口那盏沿用别墅车库的闪法：从洞里穿过去时有点压力
    var dock := LB._omni(root, Vector3(-5.5, 3.2, 3.2), Color(1.0, 0.7, 0.4), 1.3, 9.0)
    var tw := root.create_tween().set_loops()
    tw.tween_property(dock, "light_energy", 0.2, 0.09)
    tw.tween_property(dock, "light_energy", 1.3, 0.06)
    tw.tween_property(dock, "light_energy", 0.5, 0.12)
    tw.tween_property(dock, "light_energy", 1.35, 0.15)
    LB._omni(root, Vector3(-5.5, 3.0, 9.0), Color(1.0, 0.78, 0.5), 1.2, 10.0)
    LB._omni(root, Vector3(5.0, 3.0, 10.5), Color(1.0, 0.78, 0.5), 0.9, 8.0)


# ============================================================
#  掩体点
# ============================================================

## normal 的口径按 `_find_cover()` 的打分写：它给「normal·指向玩家」高分，
## 所以 normal 要指向那件掩体 —— 这样威胁从掩体那侧来时这格才会被选中、也才真挡得住。
static func _cover_points(root: Node3D) -> void:
    var holder := Node3D.new()
    holder.name = "CoverPoints"
    root.add_child(holder)
    var defs := [
        [Vector3(-8.0, 0, -4.2), Vector3(0, 0, -1)],      # 货架北排后（西列）
        [Vector3(-4.4, 0, -4.2), Vector3(0, 0, -1)],      # 货架北排后（中列）
        [Vector3(-0.8, 0, -4.2), Vector3(0, 0, -1)],      # 货架北排后（东列）
        [Vector3(-7.4, 0, 1.2), Vector3(0, 0, 1)],        # 货架南排后（西列，避开木箱）
        [Vector3(-4.4, 0, 1.2), Vector3(0, 0, 1)],        # 货架南排后（中列）
        [Vector3(-6.2, 0, -2.2), Vector3(0, 0, -1)],      # 矮架后
        [Vector3(-2.6, 0, -2.2), Vector3(0, 0, -1)],      # 矮架后（另一节）
        [Vector3(1.2, 0, -6.0), Vector3(0, 0, -1)],       # 托盘箱北
        [Vector3(-8.6, 0, -2.4), Vector3(0, 0, 1)],       # 库房工作台南
        [Vector3(5.2, 0, -3.8), Vector3(0, 0, 1)],        # 办公间矮柜
        [Vector3(7.2, 0, -3.8), Vector3(0, 0, -1)],       # 办公间木箱南（木箱自己占着 -4.6）
        [Vector3(7.4, 0, -0.5), Vector3(1, 0, 0)],        # 档案室衣柜西
        [Vector3(6.5, 0, 2.6), Vector3(0, 0, 1)],         # 休息间沙发前
        [Vector3(4.6, 0, 2.0), Vector3(0, 0, 1)],         # 冰箱与工作台之间
        [Vector3(4.5, 0, 6.6), Vector3(0, 0, 1)],         # 集装箱南
        [Vector3(2.6, 0, 8.5), Vector3(1, 0, 0)],         # 集装箱西
        [Vector3(-2.6, 0, 9.5), Vector3(1, 0, 0)],        # 院货箱阵西
        [Vector3(1.8, 0, 10.0), Vector3(-1, 0, 0)],       # 院货箱阵东
    ]
    for d in defs:
        var cp := Node3D.new()
        cp.add_to_group("cover_points")
        holder.add_child(cp)
        cp.position = d[0]
        cp.set_meta("normal", d[1])


# ============================================================
#  布点：与别墅同一套流程（过滤着陆圈 → 洗牌 → 摊类型 → 抖动站位 + 小队编号）
# ============================================================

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


## 这张图没有二楼，所以狙击手不找"高的地方"，找"看得远的那头"：
## 北墙高窗下的北排（z ≤ -6）与办公块（x ≥ 4）视线最长；
## 冲锋兵留在装卸口与院侧（z ≥ 0），冲起来的路线正对着玩家的进场方向。
static func assign_kinds(picked: Array, plan: Dictionary) -> Dictionary:
    var long_shot: Array[int] = []
    for idx in picked:
        var p: Vector3 = SPAWNS[idx]["pos"]
        if p.z <= -6.0 or p.x >= 4.0:
            long_shot.append(idx)
    var kinds := {}
    for i in mini(int(plan.get("marksmen", 2)), long_shot.size()):
        kinds[long_shot[i]] = Enemy.Kind.MARKSMAN
    # 反应小组 = 表里明写 behavior=="rush" 的那两格。以前按"z>=0 且非狙击手"撒 3 个 RUSH 兵种，
    # 落点大半是据守岗 —— 兵种跟着坐标、姿态跟着另一套坐标，两边会打架。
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


const PLAN_STD := {"enemies": 12, "marksmen": 2, "rush": 3}

## 行为姿态按哨位坐标自动决定（spawn 时按这张表覆盖 kind 推算的默认值）：
##   后段 z<-3              → hold   守掩体对射，不冲出库房（CQB 的「门缝听声 + 守门」节奏）
##   装卸口前 -3<=z<=4 且 x<2 → rush   冲到玩家脸上（玩家从装卸口一进来就被压）
##   院 z>4                → rush   截击玩家进场（同上）
##   其余（走廊 / 中段中部 / 办公块 / 院-办公交界）→ ""（spawn 时退回 Enemy.behavior_of_kind）
## SPAWN 字典里写了 "behavior" 字段可以显式覆盖，比如「院门口站个步枪哨兵守门不冲」。
static func _behavior_at(pos: Vector3) -> String:
    # 2026-10-11 据守改造。原来这三条是按坐标带猜的：后段 z<-3 → hold、
    # 「装卸口前 -3<=z<=4 且 x<2」与「z>4」→ rush，于是本图一开局就有 4~5 个主动出击的人，
    # 与审查稿 2.2 要的「70~80% 据守、每图 0~2 个反应小组」直接冲突。
    # 现在：只有**院子里**那两格算外围巡逻（10%），反应小组由表里明写 behavior="rush" 的行决定（2 个），
    # 库房内一律据守。
    if pos.y > -1.0 and pos.z > 4.0:
        return "patrol"     # 院：(7.5,5.5) 与 (7.5,8.5)
    return ""               # 其余一律据守（兜底 = hold）


## 表里明写 > 坐标推算。assign_kinds 与 spawn_enemies 都问这一个函数，兵种才不会再落到相反的姿态上。
static func _behavior_for(pos: Vector3) -> String:
    for def in SPAWNS:
        if (def["pos"] as Vector3) == pos and String(def.get("behavior", "")) != "":
            return String(def["behavior"])
    return _behavior_at(pos)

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
        e.position = pos + Vector3(randf_range(-0.6, 0.6), 0.0, randf_range(-0.6, 0.6))
        for p in def["patrol"]:
            e.patrol_points.append(p)
        e.squad_id = _squad_of(pos)
        # 行为姿态：SPAWN 字典 > 坐标推算 > kind 推算（默认）
        var desired: String = String(def.get("behavior", ""))
        if desired == "":
            desired = _behavior_at(pos)
        if desired == "":
            desired = Enemy.behavior_of_kind(e.kind)
        e.behavior = desired
        _used.append(e.position)
        count += 1
    return count


## 小队编号按这张图自己的分区：院 0 / 库房北 1 / 库房南 2 / 走廊 3 / 办公块 4。
## 别墅那条 _squad_of 分的是别墅的区，这张图要有自己的分法。
static func _squad_of(pos: Vector3) -> int:
    if pos.z > 4.0:
        return 0
    if pos.x > 4.0:
        return 4
    if pos.x > 2.0:
        return 3
    return 1 if pos.z < -2.0 else 2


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


## 每类抽一张台面：这一局的嫌犯恰好守在这张台面上就换下一张（与别墅同一句理由）
static func evidence_layout(sd: int) -> Array[Vector3]:
    var rng := RandomNumberGenerator.new()
    rng.seed = sd + 311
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
