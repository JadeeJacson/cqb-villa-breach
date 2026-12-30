extends RefCounted
## 商场 · 全面重建设计稿的施工版（2026-10-13）
##
## 结构（设计稿 docs/mall-redesign-2026-10-13.md，已瘦身入 git 历史）：
##   B1 地下停车场 y=-3.2 ｜ 1F 卖场 y=0 ｜ 2F 商铺 y=4.2 ｜ 3F 办公交易层 y=8.4
##   中庭 x[-7,7] z[-9,9] 从 B1 采光井一路贯通到 3F 玻璃天花（y=11.6，可击碎）。
##   竖向：主楼梯 A/B 只到 2F（上 3F 必须走消防梯①/②+货梯）；车辆坡道从南侧街道
##   穿过 1F 东南角下到 B1（10° 坡，人可走）。
##   入口三选一（按种子抽）：北正门 / 南月台门 / B1 坡道。
##
## 施工约定沿用旧版：几何一律挂 NavRegion 下；内墙 0.25 / 外墙 0.4；门挂关卡 root；
## 家具只写"哪件摆哪儿"（套件表在 furniture_kit.gd）；掩体点贴 cover 家具。
## 旧版（1F+2F+屋顶三局结构）备份在 _scratch/review/mall_builder_old_backup.gd。

const LB = preload("res://scripts/world/level_builder.gd")
const GetawayTruck = preload("res://scripts/world/getaway_truck.gd")
const Kit = preload("res://scripts/world/furniture_kit.gd")
const GlassPane = preload("res://scripts/props/prop_glass.gd")
const GlassFx = preload("res://scripts/props/prop_glass_fx.gd")

# ------------------------------------------------------------
#  入口 / 出生点
# ------------------------------------------------------------
const ENTRY_FRONT := Vector3(0.0, 0.15, -21.0)      # ① 北正门（门洞内 1m）
const ENTRY_DOCK := Vector3(0.0, 0.15, 21.0)        # ② 南月台门（进货门内 1m）
const ENTRY_RAMP := Vector3(22.0, 0.15, 25.5)       # ③ 街面坡道口（南院，进槽下 B1）
const BUDDY_OFFSET := Vector3(1.4, 0.0, 1.0)
## 卡车与司机：月台在南侧（z=+24 那道门），卡车沿 +Z 逃逸（getaway_truck.gd 的
## DRIVING 目标已配套改成 +Z，见该文件 _physics_process）。
const TRUCK_POS := Vector3(-15.0, 0.5, 19.0)
const TRUCK_CREW_POS := Vector3(-11.0, 0.1, 19.0)   # 车北侧空地，离两入口 ≥11m
const ESCAPE_MARKER := Vector3(-15.0, 1.5, 28.0)

## 入口抽签结果（static var：main.gd 持 GDScript 资源，只能读 static）。
static var _entry_mode := 0        # 0=正门 1=月台 2=坡道

static func get_player_entry() -> Vector3:
	if _entry_mode == 1:
		return ENTRY_DOCK
	if _entry_mode == 2:
		return ENTRY_RAMP
	return ENTRY_FRONT

static func get_buddy_entry() -> Vector3:
	return get_player_entry() + BUDDY_OFFSET

# ------------------------------------------------------------
#  几何常量（设计稿的坐标，改动先改设计稿）
# ------------------------------------------------------------
const X0 := -28.0
const X1 := 28.0
const Z0 := -24.0
const Z1 := 24.0
const AX0 := -7.0                # 中庭
const AX1 := 7.0
const AZ0 := -9.0
const AZ1 := 9.0
const Y_B1 := -3.2
const Y_1F := 0.0
const Y_2F := 4.2
const Y_3F := 8.4
const Y_ROOF := 11.6
const T_IN := 0.25               # 内墙厚
const T_OUT := 0.4               # 外墙厚
# 环廊四角的核心筒 [x0, z0, x1, z1]
const CORE_NW := [-14.0, -16.0, -9.0, -11.0]   # 主楼梯A（仅 1F↔2F）
const CORE_NE := [9.0, -16.0, 14.0, -11.0]     # 主楼梯B（仅 1F↔2F）
const CORE_SW := [-14.0, 11.0, -9.0, 16.0]     # 消防梯①+货梯（B1↔3F）
const CORE_SE := [9.0, 11.0, 14.0, 16.0]       # 消防梯②（B1↔3F）

# ------------------------------------------------------------
#  颜色
# ------------------------------------------------------------
const M_INT := Color(0.83, 0.80, 0.74)
const M_FLOOR := Color(0.78, 0.76, 0.70)
const M_TILE := Color(0.62, 0.64, 0.68)
const M_CONC := Color(0.40, 0.40, 0.42)
const M_WOOD := Color(0.45, 0.33, 0.22)
const M_RUST := Color(0.55, 0.32, 0.20)
const M_CARPET := Color(0.36, 0.27, 0.22)
const M_GLASS := Color(0.45, 0.62, 0.8, 0.22)
const M_NEON := Color(1.0, 0.85, 0.25)
const M_SIGN_RED := Color(0.85, 0.18, 0.18)
const M_SIGN_BLUE := Color(0.20, 0.40, 0.85)
const M_SIGN_GREEN := Color(0.18, 0.65, 0.32)
const M_PLANT := Color(0.18, 0.34, 0.18)
const M_GRASS := Color(0.12, 0.17, 0.10)
const M_CAR := Color(0.20, 0.24, 0.30)
const M_ATRIUM_DARK := Color(0.16, 0.16, 0.18)
const M_STAIR := Color(0.55, 0.55, 0.60)

# ------------------------------------------------------------
#  SPAWNS（据守规格：hold 默认，反应组/巡逻明写）
# ------------------------------------------------------------
const SPAWNS: Array = [
	# ---- B1 停车场（4）----
	{"pos": Vector3(22.0, Y_B1 + 0.1, 13.0), "patrol": [Vector3(22.0, Y_B1 + 0.1, 13.0), Vector3(22.0, Y_B1 + 0.1, 18.0)], "behavior": "hold"},      # 坡道槽底守卫
	{"pos": Vector3(-8.0, Y_B1 + 0.1, -21.5), "patrol": [Vector3(-8.0, Y_B1 + 0.1, -21.5), Vector3(-5.0, Y_B1 + 0.1, -21.5)], "behavior": "hold"},   # 管理室
	{"pos": Vector3(-4.5, Y_B1 + 0.1, -21.5), "patrol": [Vector3(-4.5, Y_B1 + 0.1, -21.5), Vector3(-8.0, Y_B1 + 0.1, -21.5)], "behavior": "hold"},   # 管理室
	{"pos": Vector3(0.0, Y_B1 + 0.1, 10.0), "patrol": [Vector3(0.0, Y_B1 + 0.1, 10.0), Vector3(0.0, Y_B1 + 0.1, -2.0), Vector3(0.0, Y_B1 + 0.1, 10.0)], "behavior": "patrol"},
	# ---- 1F 卖场（13 hold + 1 rush + 1 patrol）----
	{"pos": Vector3(-20.0, 0.1, -20.0), "patrol": [Vector3(-20.0, 0.1, -20.0), Vector3(-14.0, 0.1, -20.0)], "behavior": "hold"},   # 超市
	{"pos": Vector3(-14.0, 0.1, -20.0), "patrol": [Vector3(-14.0, 0.1, -20.0), Vector3(-20.0, 0.1, -20.0)], "behavior": "hold"},
	{"pos": Vector3(-23.0, 0.1, -18.0), "patrol": [Vector3(-23.0, 0.1, -18.0), Vector3(-17.0, 0.1, -18.0)], "behavior": "hold"},
	{"pos": Vector3(-2.0, 0.1, -20.0), "patrol": [Vector3(-2.0, 0.1, -20.0), Vector3(2.0, 0.1, -20.0)], "behavior": "hold"},        # 珠宝店
	{"pos": Vector3(10.0, 0.1, -20.0), "patrol": [Vector3(10.0, 0.1, -20.0), Vector3(14.0, 0.1, -20.0)], "behavior": "hold"},       # 药店
	{"pos": Vector3(21.0, 0.1, -20.0), "patrol": [Vector3(21.0, 0.1, -20.0), Vector3(17.0, 0.1, -20.0)], "behavior": "hold"},       # 员工区
	{"pos": Vector3(-20.0, 0.1, -6.0), "patrol": [Vector3(-20.0, 0.1, -6.0), Vector3(-20.0, 0.1, 0.0)], "behavior": "hold"},        # 影城大厅
	{"pos": Vector3(-20.0, 0.1, 9.0), "patrol": [Vector3(-20.0, 0.1, 9.0), Vector3(-20.0, 0.1, 13.0)], "behavior": "hold"},
	{"pos": Vector3(-20.0, 0.1, 13.0), "patrol": [Vector3(-20.0, 0.1, 13.0), Vector3(-20.0, 0.1, 9.0)], "behavior": "hold"},        # 街机厅
	{"pos": Vector3(20.0, 0.1, -6.0), "patrol": [Vector3(20.0, 0.1, -6.0), Vector3(20.0, 0.1, 0.0)], "behavior": "hold"},           # 家具城
	{"pos": Vector3(20.0, 0.1, 9.0), "patrol": [Vector3(20.0, 0.1, 9.0), Vector3(20.0, 0.1, 13.0)], "behavior": "hold"},            # 运动城
	{"pos": Vector3(4.0, 0.1, 20.0), "patrol": [Vector3(4.0, 0.1, 20.0), Vector3(8.0, 0.1, 20.0)], "behavior": "hold"},             # 餐饮档口
	{"pos": Vector3(-15.0, 0.1, 20.0), "patrol": [Vector3(-15.0, 0.1, 20.0), Vector3(-20.0, 0.1, 20.0)], "behavior": "hold"},       # 后仓
	{"pos": Vector3(0.0, 0.1, -12.0), "patrol": [Vector3(0.0, 0.1, -12.0), Vector3(0.0, 0.1, -6.0)], "behavior": "rush"},            # 反应组·北环廊
	{"pos": Vector3(-8.5, 0.1, -13.0), "patrol": [Vector3(-8.5, 0.1, -13.0), Vector3(-4.0, 0.1, -13.0), Vector3(-8.5, 0.1, -13.0)], "behavior": "patrol"},
	# ---- 2F 商铺层（8 hold）----
	{"pos": Vector3(-20.0, 4.3, -19.0), "patrol": [Vector3(-20.0, 4.3, -19.0), Vector3(-14.0, 4.3, -19.0)], "behavior": "hold"},   # 家居馆
	{"pos": Vector3(-2.0, 4.3, -19.0), "patrol": [Vector3(-2.0, 4.3, -19.0), Vector3(2.0, 4.3, -19.0)], "behavior": "hold"},        # 空置铺面
	{"pos": Vector3(10.0, 4.3, -19.0), "patrol": [Vector3(10.0, 4.3, -19.0), Vector3(14.0, 4.3, -19.0)], "behavior": "hold"},       # 鞋城
	{"pos": Vector3(-20.0, 4.3, -6.0), "patrol": [Vector3(-20.0, 4.3, -6.0), Vector3(-20.0, 4.3, 0.0)], "behavior": "hold"},        # 服装A
	{"pos": Vector3(-20.0, 4.3, 9.0), "patrol": [Vector3(-20.0, 4.3, 9.0), Vector3(-20.0, 4.3, 13.0)], "behavior": "hold"},         # 服装B
	{"pos": Vector3(20.0, 4.3, -6.0), "patrol": [Vector3(20.0, 4.3, -6.0), Vector3(20.0, 4.3, 0.0)], "behavior": "hold"},           # 家电
	{"pos": Vector3(10.0, 4.3, 19.0), "patrol": [Vector3(10.0, 4.3, 19.0), Vector3(14.0, 4.3, 19.0)], "behavior": "hold"},          # 儿童乐园
	{"pos": Vector3(-20.0, 4.3, 19.0), "patrol": [Vector3(-20.0, 4.3, 19.0), Vector3(-14.0, 4.3, 19.0)], "behavior": "hold"},       # 美容美发
	# ---- 3F 办公交易层（7 hold + 2 rush）----
	{"pos": Vector3(-17.0, 8.5, -18.0), "patrol": [Vector3(-17.0, 8.5, -18.0), Vector3(-12.0, 8.5, -18.0)], "behavior": "hold"},    # 会议室
	{"pos": Vector3(-12.0, 8.5, -14.0), "patrol": [Vector3(-12.0, 8.5, -14.0), Vector3(-17.0, 8.5, -14.0)], "behavior": "hold"},
	{"pos": Vector3(-2.0, 8.5, -18.0), "patrol": [Vector3(-2.0, 8.5, -18.0), Vector3(2.0, 8.5, -18.0)], "behavior": "hold"},        # 财务室
	{"pos": Vector3(10.0, 8.5, -18.0), "patrol": [Vector3(10.0, 8.5, -18.0), Vector3(14.0, 8.5, -18.0)], "behavior": "hold"},       # 主办公室
	{"pos": Vector3(-20.0, 8.5, -2.0), "patrol": [Vector3(-20.0, 8.5, -2.0), Vector3(-20.0, 8.5, 4.0)], "behavior": "hold"},        # 仓储区
	{"pos": Vector3(20.0, 8.5, -4.0), "patrol": [Vector3(20.0, 8.5, -4.0), Vector3(20.0, 8.5, 0.0)], "behavior": "hold"},           # 机房
	{"pos": Vector3(-15.0, 8.5, 18.0), "patrol": [Vector3(-15.0, 8.5, 18.0), Vector3(-20.0, 8.5, 18.0)], "behavior": "hold"},       # 档案室
	{"pos": Vector3(-11.0, 8.5, 13.0), "patrol": [Vector3(-11.0, 8.5, 13.0), Vector3(-6.0, 8.5, 13.0)], "behavior": "rush"},        # 反应组·SW 梯口
	{"pos": Vector3(11.0, 8.5, 13.0), "patrol": [Vector3(11.0, 8.5, 13.0), Vector3(6.0, 8.5, 13.0)], "behavior": "rush"},           # 反应组·SE 梯口
]

## 人质候选（每组 3 个候选点，spawn 时按种子选最远的一处）
const HOSTAGE_SPOTS: Array = [
	[Vector3(8.0, Y_B1 + 0.1, -21.5), Vector3(9.5, Y_B1 + 0.1, -21.0), Vector3(7.0, Y_B1 + 0.1, -22.0)],   # B1 储物间·夜班保安
	[Vector3(10.0, 0.1, -20.0), Vector3(12.0, 0.1, -20.0), Vector3(11.0, 0.1, -18.5)],                     # 1F 药店·店员
	[Vector3(20.0, 4.3, 12.0), Vector3(22.0, 4.3, 12.0), Vector3(21.0, 4.3, 10.0)],                        # 2F 玩具城·店员
	[Vector3(4.0, 8.5, 18.0), Vector3(6.0, 8.5, 18.0), Vector3(5.0, 8.5, 16.0)],                           # 3F 档案室·中间人
]
const HOSTAGE_CLEAR := 3.0

## 物证（终章拼图：1F 买家名单 → 2F 交易账本 → 3F 买家名单正本 + B1 改装枪械）
const EVIDENCE_SPOTS: Array = [
	{"label": "买家名单", "spots": [
		Vector3(-1.0, 0.95, -13.0), Vector3(1.0, 0.95, -13.0), Vector3(0.0, 0.95, -11.5), Vector3(-2.0, 0.95, -11.5),
	]},
	{"label": "交易账本", "spots": [
		Vector3(-4.0, 4.35, -22.8), Vector3(0.0, 4.35, -22.8), Vector3(4.0, 4.35, -22.8), Vector3(-2.0, 4.35, -22.8),
	]},
	{"label": "买家名单正本", "spots": [
		Vector3(10.0, 8.55, -18.0), Vector3(12.0, 8.55, -18.0), Vector3(11.0, 8.55, -16.5), Vector3(9.0, 8.55, -16.5),
	]},
	{"label": "改装枪械", "spots": [
		Vector3(8.0, Y_B1 + 0.75, -21.5), Vector3(10.0, Y_B1 + 0.75, -21.0), Vector3(7.0, Y_B1 + 0.75, -22.0), Vector3(9.0, Y_B1 + 0.75, -22.5),
	]},
	{"label": "货运单", "spots": [
		Vector3(-13.5, 0.95, 21.5), Vector3(-18.0, 0.95, 20.0), Vector3(-16.0, 0.95, 18.5), Vector3(-19.0, 0.95, 18.5),
	]},
	{"label": "监控硬盘", "spots": [
		Vector3(21.0, 0.95, -20.0), Vector3(23.0, 0.95, -20.0), Vector3(22.0, 0.95, -18.5), Vector3(19.0, 0.95, -18.5),
	]},
]

# ------------------------------------------------------------
#  行为姿态：只有表里明写的 patrol/rush 会动，其余一律据守
# ------------------------------------------------------------
static func _behavior_at(_pos: Vector3) -> String:
	return ""

# ------------------------------------------------------------
#  Main 接口
# ------------------------------------------------------------

static func build(root: Node3D) -> void:
	Effects.level_root = root
	_roll_entry()
	LB._environment(root)

	var nav := NavigationRegion3D.new()
	# Configure before the initial empty iteration can race the geometry bake.
	NavigationServer3D.region_set_use_async_iterations(nav.get_rid(), false)
	nav.name = "NavRegion"
	var nm := NavigationMesh.new()
	nm.set("source_geometry_mode", NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN)
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.cell_size = 0.125
	nm.cell_height = 0.125
	nm.agent_radius = 0.375
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 50.0
	nav.navigation_mesh = nm
	root.add_child(nav)
	root.set_meta("nav_region", nav)
	var map_rid := root.get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map_rid, 0.125)
	NavigationServer3D.map_set_cell_height(map_rid, 0.125)

	_ground(nav)        # 四层楼板 + 中庭/采光井 + 玻璃天花
	_shell(nav)         # 外墙（三门洞）
	_walls(nav)         # 各层房间隔墙（带门洞）
	_railings(nav)      # 中庭各层护栏 + B1 采光井护栏
	_stairs(nav)        # 主楼梯 A/B、消防梯①②、坡道踏步
	_doors(root)        # 全部门（与墙洞对齐）

	var furn := Node3D.new()
	furn.name = "Furniture"
	nav.add_child(furn)
	_furniture(furn)

	# 注意：不能叫 "Props" —— verify 的套件审计扫 Furniture/Props 两个容器，
	# 自制静态件（柱/车/招牌/电梯轿厢）没有 kit 键会被记成"未登记家具"。
	var props := Node3D.new()
	props.name = "Fixtures"
	nav.add_child(props)
	_props(props)

	_lights(root)
	_spawn_truck(root)
	_cover_points(root)

	var budget := LB.LightBudget.new()
	budget.name = "LightBudget"
	budget.add_to_group("light_budget")
	root.add_child(budget)


static func bake_nav(root: Node3D) -> void:
	LB.bake_nav(root)


static func _roll_entry() -> void:
	seed(GameState.pending_seed)
	var s := randf()          # 只抽一次：省掉/多抽都会挪动共享随机流（布点全变）
	_entry_mode = 0 if s < 0.34 else (1 if s < 0.67 else 2)

# ------------------------------------------------------------
#  层板：B1 / 1F / 2F / 3F / 屋顶 + 中庭贯通 + 玻璃天花
# ------------------------------------------------------------
static func _ground(parent: Node3D) -> void:
	# ---- B1（y=-3.2）：整片挖掉中庭采光井 ----
	LB._slab(parent, M_CONC, X0, AX0, Z0, Z1, Y_B1, "concrete")
	LB._slab(parent, M_CONC, AX1, X1, Z0, Z1, Y_B1, "concrete")
	LB._slab(parent, M_CONC, AX0, AX1, Z0, AZ0, Y_B1, "concrete")
	LB._slab(parent, M_CONC, AX0, AX1, AZ1, Z1, Y_B1, "concrete")
	# 采光井底（接住失足：-6.6，摔 3.4m 不是掉出世界）
	LB._slab(parent, M_CONC, AX0, AX1, AZ0, AZ1, -6.6, "concrete")
	# 井底四周矮墙（2026-10-13）：井底自身边缘再往外就是虚空（体检 3 个"掉出世界"
	# 点在井底边沿），0.8m 矮墙围一圈，人在井底不会二次坠落。
	var wb := Effects.mat(M_CONC)
	LB._box_body(parent, wb, Vector3(AX1 - AX0 + 0.4, 0.8, 0.3), Vector3(0, -6.2, AZ0 - 0.05))
	LB._box_body(parent, wb, Vector3(AX1 - AX0 + 0.4, 0.8, 0.3), Vector3(0, -6.2, AZ1 + 0.05))
	LB._box_body(parent, wb, Vector3(0.3, 0.8, AZ1 - AZ0 + 0.4), Vector3(AX0 - 0.05, -6.2, 0))
	LB._box_body(parent, wb, Vector3(0.3, 0.8, AZ1 - AZ0 + 0.4), Vector3(AX1 + 0.05, -6.2, 0))

	# ---- 南院街面（y=0）：坡道入口 ENTRY_RAMP 在南墙外，得有落脚地面 ----
	LB._slab(parent, M_CONC, 16.0, 28.0, Z1, Z1 + 6.0, 0.0, "concrete")
	# ---- 地块边界围墙（2026-10-13）：最外圈地坪 x[-42,42] z[-38,38]，沿边一圈闭合，
	#      堵住"走出地坪掉出世界"（体检 edges=64 的主来源）。
	var bm := Effects.mat(M_CONC)
	LB._box_body(parent, bm, Vector3(84.3, 2.3, 0.5), Vector3(0, 1.15, -37.75))
	LB._box_body(parent, bm, Vector3(84.3, 2.3, 0.5), Vector3(0, 1.15, 37.75))
	LB._box_body(parent, bm, Vector3(0.5, 2.3, 76.0), Vector3(-41.75, 1.15, 0))
	LB._box_body(parent, bm, Vector3(0.5, 2.3, 76.0), Vector3(41.75, 1.15, 0))

	# ---- 1F / 2F / 3F：四块绕中庭；南带在坡道口（x[18,26] z[22.9,24]）不铺，
	#      让坡道从街道穿进 1F 板面（见 _stairs 的坡道段）----
	for y in [Y_1F, Y_2F, Y_3F]:
		# 北带：2F 挖主楼梯 A/B 的井洞。**洞必须盖到净空线以外**：navmesh 要 1.75m
		# 净空，斜板上半截被 2F 楼板压着（板底 4.0 减梯面 ≥1.75 才有网，算出来 z ≤ -12.4），
		# 洞只开到 -11.2 时梯子中段以上烤不出导航 —— 别墅梯井洞大所以通，这儿吃过亏。
		var n_holes: Array = []
		if absf(y - Y_2F) < 0.01:
			n_holes = [[-12.5, -10.5, -14.4, -9.9], [10.5, 12.5, -14.4, -9.9]]
		_slab_cut(parent, M_FLOOR, y, X0, X1, Z0, AZ0, n_holes)
		# 南带：消防梯井洞（同样盖过净空线：x 超过 ±14.45 以外没网，洞开到 ±14.8）。
		# 1F 另有坡道明槽 x[18,26] z[16,24]（2F/3F 楼板在此完好，坡道从槽里走下 B1）。
		# 洞沿（x=∓11.1）要放在梯面高过楼板的地方：梯面在洞沿必须比上层楼板高 ≤0.5m
		# 的爬升差 —— 洞沿在 11.4 时梯面 7.86、楼板 8.4，落差 0.54m 超过 agent_max_climb，
		# 导航在洞口断（3F 上不去的根因）；挪到 11.1 梯面 8.48，反超楼板 0.08m，阶差可过。
		# B1 层高只有 3.2m（上层是 4.2m）；沿用 14.8 会被 1F 板底压断中段净空。
		# 只将 1F 两侧井洞外沿延至 15.8，留足现有 agent_height，不改烘焙容差。
		var shaft_outer := 15.8 if absf(y - Y_1F) < 0.01 else 14.8
		var s_holes: Array = [[-shaft_outer, -11.1, 11.8, 13.2], [11.1, shaft_outer, 11.8, 13.2]]
		_slab_cut(parent, M_FLOOR, y, X0, 18.0, AZ1, Z1, s_holes)
		# 南带东段：坡道明槽只存在于 1F（x[18,26]×z[16,24]），2F/3F 此处铺满。
		# 别用 continue：第一版在 1F 直接跳过后面全部，连西/东带的楼板一起丢了
		# —— 影城/街机/家具/运动四间房的 z[-9,9] 段脚下没板，z=-6 的门全悬空。
		if absf(y - Y_1F) < 0.01:
			LB._slab(parent, M_FLOOR, 18.0, 26.0, AZ1, 16.0, y, "tile")
		else:
			LB._slab(parent, M_FLOOR, 18.0, 26.0, AZ1, Z1, y, "tile")
		LB._slab(parent, M_FLOOR, 26.0, X1, AZ1, Z1, y, "tile")
		# 西/东带（无楼梯穿过）
		LB._slab(parent, M_FLOOR, X0, AX0, AZ0, AZ1, y, "tile")
		LB._slab(parent, M_FLOOR, AX1, X1, AZ0, AZ1, y, "tile")
	# 1F 坡道槽两沿的护栏（槽北沿 z=16、东沿 x=26；西沿是安保室东墙）
	LB._box_body(parent, Effects.mat(M_RUST), Vector3(8.0, 1.1, 0.16),
			Vector3(22.0, Y_1F + 0.55, 16.0))
	LB._box_body(parent, Effects.mat(M_RUST), Vector3(0.16, 1.1, 8.0),
			Vector3(26.0, Y_1F + 0.55, 20.0))

	# ---- 屋顶（y=11.6）：全覆盖除中庭；中庭上盖玻璃天花 ----
	LB._slab(parent, M_ATRIUM_DARK, X0, X1, Z0, AZ0, Y_ROOF, "tile")
	LB._slab(parent, M_ATRIUM_DARK, X0, X1, AZ1, Z1, Y_ROOF, "tile")
	LB._slab(parent, M_ATRIUM_DARK, X0, AX0, AZ0, AZ1, Y_ROOF, "tile")
	LB._slab(parent, M_ATRIUM_DARK, AX1, X1, AZ0, AZ1, Y_ROOF, "tile")
	_glass_ceiling(parent)

	# ---- 院落地砖 + 草地（图外兜底）----
	LB._slab(parent, M_CONC, X0 - 6.0, X1 + 6.0, Z0 - 6.0, Z0, Y_1F, "concrete")
	LB._slab(parent, M_CONC, X0 - 6.0, X1 + 6.0, Z1, Z1 + 6.0, Y_1F, "concrete")
	LB._slab(parent, M_CONC, X0 - 6.0, X0, Z0 - 6.0, Z1 + 6.0, Y_1F, "concrete")
	LB._slab(parent, M_CONC, X1, X1 + 6.0, Z0 - 6.0, Z1 + 6.0, Y_1F, "concrete")
	LB._slab(parent, M_GRASS, X0 - 14.0, X1 + 14.0, Z0 - 14.0, Z0 - 6.0, Y_1F, "grass")
	LB._slab(parent, M_GRASS, X0 - 14.0, X1 + 14.0, Z1 + 6.0, Z1 + 14.0, Y_1F, "grass")
	LB._slab(parent, M_GRASS, X0 - 14.0, X0 - 6.0, Z0 - 14.0, Z1 + 14.0, Y_1F, "grass")
	LB._slab(parent, M_GRASS, X1 + 6.0, X1 + 14.0, Z0 - 14.0, Z1 + 14.0, Y_1F, "grass")


## 楼板挖洞：base 矩形减掉若干洞矩形 [x0, x1, z0, z1]（洞之间 x 不重叠）。
## 按 x 切列、列内按 z 切段 —— 楼梯井穿楼板的位置必须留洞，不然梯顶撞进上层楼板，
## 导航在板面处整段断（体检「断点 … 被 地面[tile] 切断」说的就是它）。
static func _slab_cut(parent: Node3D, color: Color, y: float,
		x0: float, x1: float, z0: float, z1: float, holes: Array) -> void:
	var xs := [x0, x1]
	for h in holes:
		xs.append(float(h[0]))
		xs.append(float(h[1]))
	xs.sort()
	for i in xs.size() - 1:
		var a := float(xs[i])
		var b := float(xs[i + 1])
		if b - a < 0.05:
			continue
		var zs := [z0, z1]
		for h in holes:
			if float(h[0]) >= a - 0.01 and float(h[1]) <= b + 0.01:
				zs.append(float(h[2]))
				zs.append(float(h[3]))
		zs.sort()
		for j in zs.size() - 1:
			var c := float(zs[j])
			var d := float(zs[j + 1])
			if d - c < 0.05:
				continue
			# 落在洞里的段不能铺（第一版的 bug：把洞本身也当实心段铺了出去，
			# 楼板洞等于没切 —— 楼梯全断、坡道全断都是它）
			var in_hole := false
			for h in holes:
				if float(h[0]) >= a - 0.01 and float(h[1]) <= b + 0.01:
					if c >= float(h[2]) - 0.01 and d <= float(h[3]) + 0.01:
						in_hole = true
			if in_hole:
				continue
			LB._slab(parent, color, a, b, c, d, y, "tile")


## 3F 中庭上方的玻璃天花：一整块带碰撞的玻璃体（meta glass_fx 供 weapon.gd 命中时
## 调 shatter；shatter 关掉碰撞层 = 洞口打开）+ 视觉面板。
static func _glass_ceiling(parent: Node3D) -> void:
	var g := Node3D.new()
	g.name = "GlassCeiling"
	parent.add_child(g)
	var cx := (AX0 + AX1) * 0.5
	var cz := (AZ0 + AZ1) * 0.5
	var w := AX1 - AX0
	var d := AZ1 - AZ0
	var body := StaticBody3D.new()
	body.name = "GlassPaneBody"
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(w, 0.08, d)
	cs.shape = box
	body.add_child(cs)
	body.position = Vector3(cx, Y_ROOF, cz)
	g.add_child(body)
	for i in 2:
		var pane_root: Node3D = GlassPane.glass_pane({"w": w * 0.5, "h": d * 0.5, "seed": 411 + i})
		pane_root.position = Vector3(cx + (-w * 0.25 + w * 0.5 * i), Y_ROOF - 0.06, cz)
		pane_root.rotation.y = PI * 0.5
		g.add_child(pane_root)
	var fx := GlassFx.new()
	fx.name = "GlassFx"
	fx.pane_body = body
	fx.width = w
	fx.height = d
	fx.break_gain = 1.6
	g.add_child(fx)


# ------------------------------------------------------------
#  外墙：B1 底 (-3.4) 到屋顶 (11.6)，三道门洞
# ------------------------------------------------------------
static func _shell(parent: Node3D) -> void:
	# 北墙：临街正门 7m 双开门洞
	LB.wall(parent, M_INT, Vector3(X0, 0, Z0), Vector3(X1, 0, Z0), -3.4, Y_ROOF, T_OUT, [
		{"center": Vector3(0.0, 0, Z0), "width": 7.0, "y0": 0.0, "y1": 2.1},
	])
	# 南墙：月台出货门（宽 8m）+ 坡道穿墙洞（宽 8m，从板面往下）
	LB.wall(parent, M_INT, Vector3(X0, 0, Z1), Vector3(X1, 0, Z1), -3.4, Y_ROOF, T_OUT, [
		{"center": Vector3(-15.0, 0, Z1), "width": 8.0, "y0": 0.0, "y1": 2.6},
		{"center": Vector3(22.0, 0, Z1), "width": 8.0, "y0": -0.6, "y1": 2.6},
	])
	# 西 / 东墙：实心
	LB.wall(parent, M_INT, Vector3(X0, 0, Z0), Vector3(X0, 0, Z1), -3.4, Y_ROOF, T_OUT)
	LB.wall(parent, M_INT, Vector3(X1, 0, Z0), Vector3(X1, 0, Z1), -3.4, Y_ROOF, T_OUT)

# ------------------------------------------------------------
#  各层房间隔墙（内墙 0.25；门洞与 _doors 的门一一对应）
# ------------------------------------------------------------
static func _walls(parent: Node3D) -> void:
	# ===== B1（y[-3.4, 0]）=====
	# 南带四间房 z[-24,-19]：配电间 / 泵房 / 管理室 / 储物间（门开在北墙 z=-19）
	for dx in [-18.0, -12.0, -4.0, 4.0, 12.0]:
		LB.wall(parent, M_INT, Vector3(dx, 0, -24.0), Vector3(dx, 0, -19.0), -3.4, 0.0, T_IN)
	LB.wall(parent, M_INT, Vector3(-26.0, 0, -19.0), Vector3(12.0, 0, -19.0), -3.4, 0.0, T_IN, [
		{"center": Vector3(-22.0, 0, -19.0), "width": 1.2, "y0": -3.2, "y1": -1.1},
		{"center": Vector3(-15.0, 0, -19.0), "width": 1.2, "y0": -3.2, "y1": -1.1},
		{"center": Vector3(-8.0, 0, -19.0), "width": 1.2, "y0": -3.2, "y1": -1.1},
		{"center": Vector3(8.0, 0, -19.0), "width": 1.2, "y0": -3.2, "y1": -1.1},
	])

	# ===== 1F（y[0, 4.2]）=====
	# 北带 z[-24,-16]：超市 / 珠宝店 / 药店 / 员工区（门开在南墙 z=-16）
	for dx in [-8.0, 4.0, 16.0]:
		LB.wall(parent, M_INT, Vector3(dx, 0, -24.0), Vector3(dx, 0, -16.0), 0.0, Y_2F, T_IN)
	_wall_with_cores(parent, -16.0, 0.0, Y_2F, [
		{"center": Vector3(-17.0, 0, -16.0), "width": 1.2, "y0": 0.0, "y1": 2.1},
		{"center": Vector3(-2.0, 0, -16.0), "width": 1.2, "y0": 0.0, "y1": 2.1},
		{"center": Vector3(10.0, 0, -16.0), "width": 1.2, "y0": 0.0, "y1": 2.1},
		{"center": Vector3(21.0, 0, -16.0), "width": 1.2, "y0": 0.0, "y1": 2.1},
	])
	# 西带 x[-26,-14]：影城大厅 z[-15,3] / 街机厅 z[3,15]（门开在东墙 x=-14）
	LB.wall(parent, M_INT, Vector3(-26.0, 0, 3.0), Vector3(-14.0, 0, 3.0), 0.0, Y_2F, T_IN)
	# 同东带：给消防梯①的井道开洞（见东带注释）
	LB.wall(parent, M_INT, Vector3(-14.0, 0, -15.0), Vector3(-14.0, 0, 15.0), 0.0, Y_2F, T_IN, [
		{"center": Vector3(-14.0, 0, -6.0), "width": 1.2, "y0": 0.0, "y1": 2.1},
		{"center": Vector3(-14.0, 0, 9.0), "width": 1.2, "y0": 0.0, "y1": 2.1},
		{"center": Vector3(-14.0, 0, 12.5), "width": 3.0, "y0": 0.0, "y1": Y_2F},
	])
	# 东带 x[14,26]：家具城 z[-15,3] / 运动城 z[3,15]（门开在西墙 x=14）
	LB.wall(parent, M_INT, Vector3(14.0, 0, 3.0), Vector3(26.0, 0, 3.0), 0.0, Y_2F, T_IN)
	# x=14 这道墙从消防梯井（z[11.8,13.2] 的梯段在 x 17.5→11.2 斜穿 x=14）中间穿过，
	# 不开洞的话三条梯段全在 x=14 被墙切断 —— 消防梯整井不通的根因（东西两道都是）。
	LB.wall(parent, M_INT, Vector3(14.0, 0, -15.0), Vector3(14.0, 0, 15.0), 0.0, Y_2F, T_IN, [
		{"center": Vector3(14.0, 0, -6.0), "width": 1.2, "y0": 0.0, "y1": 2.1},
		{"center": Vector3(14.0, 0, 9.0), "width": 1.2, "y0": 0.0, "y1": 2.1},
		{"center": Vector3(14.0, 0, 12.5), "width": 3.0, "y0": 0.0, "y1": Y_2F},
	])
	# 南带 z[16,24]：后仓月台 / 餐饮 / 安保室 / 坡道厅（门开在北墙 z=16）
	for dx in [-4.0, 12.0, 18.0]:
		LB.wall(parent, M_INT, Vector3(dx, 0, 16.0), Vector3(dx, 0, 24.0), 0.0, Y_2F, T_IN)
	# 南带北墙只到 x=18：x[18,26] 是坡道明槽（1F），不砌墙
	var s_spans := [[X0, -14.0], [-9.0, 9.0], [14.0, 18.0]]
	for sp in s_spans:
		var hs: Array = []
		for cxw in [-15.0, 4.0, 15.0]:
			if cxw >= float(sp[0]) - 0.01 and cxw <= float(sp[1]) + 0.01:
				var ww := 1.6 if absf(cxw + 15.0) < 0.01 else 1.2
				hs.append({"center": Vector3(cxw, 0, 16.0), "width": ww,
						"y0": 0.0, "y1": 2.4 if absf(cxw + 15.0) < 0.01 else 2.1})
		LB.wall(parent, M_INT, Vector3(float(sp[0]), 0, 16.0), Vector3(float(sp[1]), 0, 16.0),
				0.0, Y_2F, T_IN, hs)

	# ===== 2F（y[4.2, 8.4]）=====
	# 后走廊沿外墙 2.4m；房间前门朝中庭环廊、后门朝后走廊（双环）
	# 北带：后墙 z=-21.6（后门）+ 隔墙 + 前墙 z=-16（前门）
	LB.wall(parent, M_INT, Vector3(-26.0, 0, -21.6), Vector3(26.0, 0, -21.6), Y_2F, Y_3F, T_IN, [
		{"center": Vector3(-17.0, 0, -21.6), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
		{"center": Vector3(-2.0, 0, -21.6), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
		{"center": Vector3(10.0, 0, -21.6), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
		{"center": Vector3(21.0, 0, -21.6), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
	])
	for dx in [-8.0, 4.0, 16.0]:
		LB.wall(parent, M_INT, Vector3(dx, 0, -21.6), Vector3(dx, 0, -16.0), Y_2F, Y_3F, T_IN)
	_wall_with_cores(parent, -16.0, Y_2F, Y_3F, [
		{"center": Vector3(-17.0, 0, -16.0), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
		{"center": Vector3(-2.0, 0, -16.0), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
		{"center": Vector3(10.0, 0, -16.0), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
		{"center": Vector3(21.0, 0, -16.0), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
	])
	# 西带：后墙 x=-25.6 + 隔墙 z=3 + 前墙 x=-14
	LB.wall(parent, M_INT, Vector3(-25.6, 0, -15.0), Vector3(-25.6, 0, 15.0), Y_2F, Y_3F, T_IN, [
		{"center": Vector3(-25.6, 0, -6.0), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
		{"center": Vector3(-25.6, 0, 9.0), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
	])
	LB.wall(parent, M_INT, Vector3(-25.6, 0, 3.0), Vector3(-14.0, 0, 3.0), Y_2F, Y_3F, T_IN)
	# 前墙给消防梯①井道开全高洞（见 1F 东带注释）
	LB.wall(parent, M_INT, Vector3(-14.0, 0, -15.0), Vector3(-14.0, 0, 15.0), Y_2F, Y_3F, T_IN, [
		{"center": Vector3(-14.0, 0, -6.0), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
		{"center": Vector3(-14.0, 0, 9.0), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
		{"center": Vector3(-14.0, 0, 12.5), "width": 3.0, "y0": Y_2F, "y1": Y_3F},
	])
	# 东带：后墙 x=25.6 + 隔墙 z=3 + 前墙 x=14（前墙给消防梯②井道开全高洞，见 1F 东带注释）
	LB.wall(parent, M_INT, Vector3(25.6, 0, -15.0), Vector3(25.6, 0, 15.0), Y_2F, Y_3F, T_IN, [
		{"center": Vector3(25.6, 0, -6.0), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
		{"center": Vector3(25.6, 0, 9.0), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
	])
	LB.wall(parent, M_INT, Vector3(14.0, 0, 3.0), Vector3(25.6, 0, 3.0), Y_2F, Y_3F, T_IN)
	LB.wall(parent, M_INT, Vector3(14.0, 0, -15.0), Vector3(14.0, 0, 15.0), Y_2F, Y_3F, T_IN, [
		{"center": Vector3(14.0, 0, -6.0), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
		{"center": Vector3(14.0, 0, 9.0), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
		{"center": Vector3(14.0, 0, 12.5), "width": 3.0, "y0": Y_2F, "y1": Y_3F},
	])
	# 南带：后墙 z=21.6 + 隔墙 + 前墙 z=16
	LB.wall(parent, M_INT, Vector3(-26.0, 0, 21.6), Vector3(26.0, 0, 21.6), Y_2F, Y_3F, T_IN, [
		{"center": Vector3(-17.0, 0, 21.6), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
		{"center": Vector3(-2.0, 0, 21.6), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
		{"center": Vector3(10.0, 0, 21.6), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
		{"center": Vector3(21.0, 0, 21.6), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
	])
	for dx in [-8.0, 4.0, 16.0]:
		LB.wall(parent, M_INT, Vector3(dx, 0, 16.0), Vector3(dx, 0, 21.6), Y_2F, Y_3F, T_IN)
	_wall_with_cores(parent, 16.0, Y_2F, Y_3F, [
		{"center": Vector3(-17.0, 0, 16.0), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
		{"center": Vector3(-2.0, 0, 16.0), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
		{"center": Vector3(10.0, 0, 16.0), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
		{"center": Vector3(21.0, 0, 16.0), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
	])
	# 经理室（北后走廊里 x[-6,6] z[-24,-21.6]，门开在东墙 x=6）
	LB.wall(parent, M_INT, Vector3(6.0, 0, -24.0), Vector3(6.0, 0, -21.6), Y_2F, Y_3F, T_IN, [
		{"center": Vector3(6.0, 0, -22.8), "width": 1.2, "y0": Y_2F, "y1": Y_2F + 2.1},
	])

	# ===== 3F（y[8.4, 11.6]）=====
	# 北带 z[-24,-12]：会议室 / 财务室 / 主办公室 / 茶水间（门开在南墙 z=-12）
	for dx in [-8.0, 4.0, 16.0]:
		LB.wall(parent, M_INT, Vector3(dx, 0, -24.0), Vector3(dx, 0, -12.0), Y_3F, Y_ROOF, T_IN)
	_wall_with_cores(parent, -12.0, Y_3F, Y_ROOF, [
		{"center": Vector3(-17.0, 0, -12.0), "width": 1.4, "y0": Y_3F, "y1": Y_3F + 2.1},
		{"center": Vector3(-2.0, 0, -12.0), "width": 1.2, "y0": Y_3F, "y1": Y_3F + 2.1},
		{"center": Vector3(10.0, 0, -12.0), "width": 1.2, "y0": Y_3F, "y1": Y_3F + 2.1},
		{"center": Vector3(21.0, 0, -12.0), "width": 1.2, "y0": Y_3F, "y1": Y_3F + 2.1},
	])
	# 西带 x[-26,-14] z[-12,9]：仓储区（门开在东墙 x=-14）
	LB.wall(parent, M_INT, Vector3(-26.0, 0, 9.0), Vector3(-14.0, 0, 9.0), Y_3F, Y_ROOF, T_IN)
	LB.wall(parent, M_INT, Vector3(-14.0, 0, -12.0), Vector3(-14.0, 0, 9.0), Y_3F, Y_ROOF, T_IN, [
		{"center": Vector3(-14.0, 0, -2.0), "width": 1.4, "y0": Y_3F, "y1": Y_3F + 2.1},
	])
	# 东带 x[14,26]：机房 z[-12,4] / 安保室 z[4,12]（门开在西墙 x=14）。
	# 墙尾从 z=12 收到 11.6：梯井口在 z[11.8,13.2]，原来探进井口 0.2m 压着落梯平台。
	LB.wall(parent, M_INT, Vector3(14.0, 0, 4.0), Vector3(26.0, 0, 4.0), Y_3F, Y_ROOF, T_IN)
	LB.wall(parent, M_INT, Vector3(14.0, 0, -12.0), Vector3(14.0, 0, 11.6), Y_3F, Y_ROOF, T_IN, [
		{"center": Vector3(14.0, 0, -4.0), "width": 1.2, "y0": Y_3F, "y1": Y_3F + 2.1},
		{"center": Vector3(14.0, 0, 8.0), "width": 1.2, "y0": Y_3F, "y1": Y_3F + 2.1},
	])
	# 南带 z[12,24]：员工休息室 / 档案室 / 设备间（门开在北墙 z=12）
	for dx in [-4.0, 12.0]:
		# 东侧分隔墙不能从梯井中间起砌：墙底虽在 3F，仍会挡住爬梯者头顶。
		var partition_z0 := 14.0 if dx == 12.0 else 12.0
		LB.wall(parent, M_INT, Vector3(dx, 0, partition_z0), Vector3(dx, 0, 24.0), Y_3F, Y_ROOF, T_IN)
	_wall_with_cores(parent, 12.0, Y_3F, Y_ROOF, [
		{"center": Vector3(-15.0, 0, 12.0), "width": 1.2, "y0": Y_3F, "y1": Y_3F + 2.1},
		{"center": Vector3(4.0, 0, 12.0), "width": 1.2, "y0": Y_3F, "y1": Y_3F + 2.1},
		{"center": Vector3(19.0, 0, 12.0), "width": 1.2, "y0": Y_3F, "y1": Y_3F + 2.1},
	])


## 沿 X 的环廊墙：按四个核心筒（楼梯井）切成三段，核心筒处不砌墙（只留护栏）。
static func _wall_with_cores(parent: Node3D, z: float, y0: float, y1: float,
		holes: Array) -> void:
	var spans := [[X0, CORE_NW[0]], [CORE_NW[2], CORE_NE[0]], [CORE_NE[2], X1]]
	for sp in spans:
		var hs: Array = []
		for h in holes:
			var c: Vector3 = h["center"]
			if c.x >= float(sp[0]) - 0.01 and c.x <= float(sp[1]) + 0.01:
				hs.append(h)
		LB.wall(parent, M_INT, Vector3(float(sp[0]), 0, z), Vector3(float(sp[1]), 0, z),
				y0, y1, T_IN, hs)


# ------------------------------------------------------------
#  护栏：中庭各层沿边 + B1 采光井
# ------------------------------------------------------------
static func _railings(parent: Node3D) -> void:
	var rm := Effects.mat(M_RUST)
	var RY := 1.1
	# 楼梯在环廊（x=±11.5）不在中庭沿，所以护栏就是中庭矩形一整圈，没有缺口
	for y in [Y_1F, Y_2F, Y_3F]:
		var base: float = float(y) + 0.55
		LB._box_body(parent, rm, Vector3(14.0, RY, 0.16), Vector3(0.0, base, AZ0))
		LB._box_body(parent, rm, Vector3(14.0, RY, 0.16), Vector3(0.0, base, AZ1))
		LB._box_body(parent, rm, Vector3(0.16, RY, 18.0), Vector3(AX0, base, 0.0))
		LB._box_body(parent, rm, Vector3(0.16, RY, 18.0), Vector3(AX1, base, 0.0))
	# B1 采光井护栏
	var b := Y_B1 + 0.55
	LB._box_body(parent, rm, Vector3(14.0, RY, 0.16), Vector3(0.0, b, AZ0))
	LB._box_body(parent, rm, Vector3(14.0, RY, 0.16), Vector3(0.0, b, AZ1))
	LB._box_body(parent, rm, Vector3(0.16, RY, 18.0), Vector3(AX0, b, 0.0))
	LB._box_body(parent, rm, Vector3(0.16, RY, 18.0), Vector3(AX1, b, 0.0))


# ------------------------------------------------------------
#  楼梯与坡道（全部用踏步盒，nav 按 0.2m 步高烘焙）
# ------------------------------------------------------------
static func _stairs(parent: Node3D) -> void:
	var sm := Effects.mat(M_STAIR)
	var rm := Effects.mat(M_RUST)
	# ---- 主楼梯 A/B（1F→2F，北环廊沿 Z 跑，x=±11.5，z -15.5→-9.7）----
	# 顶端必须伸到 2F 楼板沿（洞内沿 z=-9.9）**之外**：差一点就是洞里的空隙，
	# navmesh 跨不过去（体检「末点差 4m」就是这么来的）。
	for sx in [-11.5, 11.5]:
		_stair_run(parent, sm, sx, -15.5, Y_1F, -9.7, Y_2F, 1.4)
	# ---- 消防梯①/②（B1→3F，南环廊**沿 X 跑**：环廊深只有 7m，沿 Z 跑坡度顶 45° 上限；
	# 沿 X 有整条环廊的长度，36° 舒服。顶落在 x=∓11.8，对应南带楼板洞）----
	# 梯顶要伸到楼板沿（洞内沿 x=∓11.4）**之外**：差一点就是洞里那 0.4m 空隙，
	# navmesh 跨不过去（主楼梯那边同样吃过一次，见 _stair_run 注释）
	for sxx in [-17.5, 17.5]:
		var top_x := -11.2 if sxx < 0.0 else 11.2
		_stair_run_x(parent, sm, sxx, Y_B1, top_x, Y_1F, 12.5, 1.4)   # B1→1F
		_stair_run_x(parent, sm, sxx, Y_1F, top_x, Y_2F, 12.5, 1.4)   # 1F→2F
		_stair_run_x(parent, sm, sxx, Y_2F, top_x, Y_3F, 12.5, 1.4)   # 2F→3F
	# 电梯井（SE，视觉）：四柱 + 轿厢（不走 nav；避开梯段 z=12.5）
	var em := Effects.mat(Color(0.5, 0.5, 0.55))
	for ex in [13.5, 15.5]:
		for ez in [13.9, 15.5]:
			LB._box_body(parent, em, Vector3(0.2, 3.2, 0.2), Vector3(ex, -1.6, ez))
	LB._box_body(parent, em, Vector3(1.8, 2.2, 1.4), Vector3(14.5, -1.5, 14.7))
	# ---- 车辆坡道（街面→B1）：走 1F 楼板上的明槽 x[18,26] z[16,24]，
	#      从 (z=24, y=0) 下到 (z=16, y=-3.2)，21.8°，人可走。
	#      明槽上方无楼板（2F/3F 板在 y=4.0/8.2，净空 ≥4m），导航整段烤得出来。
	_stair_run(parent, Effects.mat(M_CONC), 22.0, 24.0, Y_1F, 16.0, Y_B1, 7.0)


## 一段直跑梯/坡：从 (x, z0, y0) 到 (x, z1, y1)，宽 w。两个方向都支持
## （z1 < z0 往北，z1 > z0 往南）—— 主楼梯 A/B 就是从北环廊南端爬上的。
## **必须是整块斜板（旋转盒）**：逐级踏步盒烘焙出来互不相连（旧商场扶梯"两端没接上"
## 的真相就是这个 —— 别墅能用的主楼梯/地下室楼梯全是斜板，踏步只是视觉）。
## 端头齐平用别墅同一把尺子：lip = 半长×sin(angle) + 半厚×cos(angle)，中心压回去。
## 旋转符号：往北上升 = +angle，往南上升 = -angle（与别墅主楼梯/地下室楼梯对齐）。
static func _stair_run(parent: Node3D, mat: Material, x: float, z0: float, y0: float,
		z1: float, y1: float, w: float) -> void:
	var rise := y1 - y0
	var run := absf(z1 - z0)
	var north := z1 < z0
	var angle := atan2(absf(rise), run)
	var slope_len := sqrt(run * run + rise * rise)
	var t := 0.24
	var lip := (slope_len + 0.3) * 0.5 * sin(angle) + t * 0.5 * cos(angle)
	var mid_z := (z0 + z1) * 0.5
	var cy := (y1 - lip) if rise > 0.0 else (y0 - lip)
	var ramp := LB._box_body(parent, mat, Vector3(w, t, slope_len + 0.3),
			Vector3(x, cy, mid_z), 0.0, "wood")
	ramp.rotation.x = angle if ((rise > 0.0) == north) else -angle
	# 视觉踏步（不长碰撞）
	var steps := 12
	for i in steps:
		var tt := (float(i) + 0.5) / float(steps)
		LB._box_visual(parent, mat, Vector3(w, 0.05, run / float(steps) * 0.9),
				Vector3(x, lerpf(y0, y1, tt) + 0.13, lerpf(z0, z1, tt)))
	# 两侧栏杆（帖着坡面高度走，不占步行宽度）
	var rail_h := 0.95
	LB._box_visual(parent, Effects.mat(M_RUST), Vector3(0.06, rail_h, run),
			Vector3(x - w * 0.5 + 0.03, (y0 + y1) * 0.5 + rail_h * 0.5, mid_z))
	LB._box_visual(parent, Effects.mat(M_RUST), Vector3(0.06, rail_h, run),
			Vector3(x + w * 0.5 - 0.03, (y0 + y1) * 0.5 + rail_h * 0.5, mid_z))


## 沿 X 的直跑梯/坡：从 (x0, y0) 到 (x1, y1)，固定在 z，宽 w。
## 盒子长边直接做成 X 向（size 前两维对调），倾斜绕 Z 轴：往东上升 = +angle。
static func _stair_run_x(parent: Node3D, mat: Material, x0: float, y0: float,
		x1: float, y1: float, z: float, w: float) -> void:
	var rise := y1 - y0
	var run := absf(x1 - x0)
	var east := x1 > x0
	var angle := atan2(absf(rise), run)
	var slope_len := sqrt(run * run + rise * rise)
	var t := 0.24
	var lip := (slope_len + 0.3) * 0.5 * sin(angle) + t * 0.5 * cos(angle)
	var mid_x := (x0 + x1) * 0.5
	var cy := (y1 - lip) if rise > 0.0 else (y0 - lip)
	var ramp := LB._box_body(parent, mat, Vector3(slope_len + 0.3, t, w),
			Vector3(mid_x, cy, z), 0.0, "wood")
	ramp.rotation.z = angle if ((rise > 0.0) == east) else -angle
	var steps := 12
	for i in steps:
		var tt := (float(i) + 0.5) / float(steps)
		LB._box_visual(parent, mat, Vector3(run / float(steps) * 0.9, 0.05, w),
				Vector3(lerpf(x0, x1, tt), lerpf(y0, y1, tt) + 0.13, z))
	var rail_h := 0.95
	LB._box_visual(parent, Effects.mat(M_RUST), Vector3(run, rail_h, 0.06),
			Vector3(mid_x, (y0 + y1) * 0.5 + rail_h * 0.5, z - w * 0.5 + 0.03))
	LB._box_visual(parent, Effects.mat(M_RUST), Vector3(run, rail_h, 0.06),
			Vector3(mid_x, (y0 + y1) * 0.5 + rail_h * 0.5, z + w * 0.5 - 0.03))


# ------------------------------------------------------------
#  门（与墙洞一一对应；hinge 在洞心 - width/2）
# ------------------------------------------------------------
static var _door_list: Array = []

static func _doors(root: Node3D) -> void:
	_door_list.clear()
	# 北外墙：临街正门双开（7m 洞里两扇 2.5m）
	_door_list.append(Door.create(root, Vector3(-3.25, 0.0, Z0), 2.5, 0.0, 1.0, false))
	_door_list.append(Door.create(root, Vector3(0.75, 0.0, Z0), 2.5, 0.0, -1.0, false))
	# 南外墙：月台出货双开（8m 洞里两扇 4m）；坡道洞不装门（常通）
	_door_list.append(Door.create(root, Vector3(-19.0, 0.0, Z1), 4.0, 0.0, 1.0, false))
	_door_list.append(Door.create(root, Vector3(-15.0, 0.0, Z1), 4.0, 0.0, -1.0, false))
	# B1 四间房门（z=-19 墙）
	for cx in [-22.0, -15.0, -8.0, 8.0]:
		_door_list.append(Door.create(root, Vector3(cx - 0.6, Y_B1, -19.0), 1.2, 0.0, 1.0, false))
	# 1F 北带四门（z=-16）
	for cx in [-17.0, -2.0, 10.0, 21.0]:
		_door_list.append(Door.create(root, Vector3(cx - 0.6, Y_1F, -16.0), 1.2, 0.0, 1.0, false))
	# 1F 西/东带各两门（x=∓14）。rot=+90° 时门扇朝 -Z 展开 → 铰链在 cz+0.6；
	# rot=-90° 时朝 +Z → 铰链在 cz-0.6（体检的 mid=hinge+u*w/2 要落在洞心）
	for cz in [-6.0, 9.0]:
		_door_list.append(Door.create(root, Vector3(-14.0, Y_1F, cz + 0.6), 1.2, PI * 0.5, 1.0, false))
		_door_list.append(Door.create(root, Vector3(14.0, Y_1F, cz - 0.6), 1.2, -PI * 0.5, 1.0, false))
	# 1F 南带三门（z=16；月台门宽 1.6；坡道厅已改为明槽，无门）
	for cx in [-15.0, 4.0, 15.0]:
		var w1 := 1.6 if absf(cx + 15.0) < 0.01 else 1.2
		_door_list.append(Door.create(root, Vector3(cx - w1 * 0.5, Y_1F, 16.0), w1, 0.0, 1.0, false))
	# 2F 每间前后两门（24）+ 经理室 1
	for cx in [-17.0, -2.0, 10.0, 21.0]:
		_door_list.append(Door.create(root, Vector3(cx - 0.6, Y_2F, -21.6), 1.2, 0.0, 1.0, false))
		_door_list.append(Door.create(root, Vector3(cx - 0.6, Y_2F, -16.0), 1.2, 0.0, 1.0, false))
		_door_list.append(Door.create(root, Vector3(cx - 0.6, Y_2F, 16.0), 1.2, 0.0, -1.0, false))
		_door_list.append(Door.create(root, Vector3(cx - 0.6, Y_2F, 21.6), 1.2, 0.0, -1.0, false))
	for cz in [-6.0, 9.0]:
		_door_list.append(Door.create(root, Vector3(-25.6, Y_2F, cz + 0.6), 1.2, PI * 0.5, 1.0, false))
		_door_list.append(Door.create(root, Vector3(-14.0, Y_2F, cz + 0.6), 1.2, PI * 0.5, 1.0, false))
		_door_list.append(Door.create(root, Vector3(14.0, Y_2F, cz - 0.6), 1.2, -PI * 0.5, 1.0, false))
		_door_list.append(Door.create(root, Vector3(25.6, Y_2F, cz - 0.6), 1.2, -PI * 0.5, 1.0, false))
	_door_list.append(Door.create(root, Vector3(6.0, Y_2F, -22.2), 1.2, PI * 0.5, 1.0, false))
	# 3F 十门
	for cx in [-17.0, -2.0, 10.0, 21.0]:
		var w3 := 1.4 if absf(cx + 17.0) < 0.01 else 1.2
		_door_list.append(Door.create(root, Vector3(cx - w3 * 0.5, Y_3F, -12.0), w3, 0.0, 1.0, false))
	_door_list.append(Door.create(root, Vector3(-14.0, Y_3F, -1.3), 1.4, PI * 0.5, 1.0, false))
	for cz in [-4.0, 8.0]:
		_door_list.append(Door.create(root, Vector3(14.0, Y_3F, cz - 0.6), 1.2, -PI * 0.5, 1.0, false))
	for cx in [-15.0, 4.0, 19.0]:
		_door_list.append(Door.create(root, Vector3(cx - 0.6, Y_3F, 12.0), 1.2, 0.0, 1.0, false))

# ------------------------------------------------------------
#  家具（只写"哪件摆哪儿"；规格在 furniture_kit.gd）
# ------------------------------------------------------------
static func _furniture(furn: Node3D) -> void:
	# ---- B1 ----
	LB._kit_rows(furn, [
		["box_low", Vector3(-24.5, Y_B1, -22.5)], ["box_hi", Vector3(-24.5, Y_B1, -21.0)],
		["box_low", Vector3(-19.5, Y_B1, -22.5)], ["box_low", Vector3(-14.5, Y_B1, -22.5)],
		["desk", Vector3(-10.5, Y_B1, -22.0), 0.0], ["stool", Vector3(-10.5, Y_B1, -20.8)],
		["box_low", Vector3(-6.0, Y_B1, -22.0)],
		["rack_mid", Vector3(6.0, Y_B1, -22.5)], ["rack_mid", Vector3(10.0, Y_B1, -22.5)],
		["box_low", Vector3(8.0, Y_B1 + 0.55, -21.5)],   # 物证台面（改装枪械）
		# 停车区散件
		["rack_low", Vector3(-16.0, Y_B1, 12.0)], ["box_low", Vector3(-12.0, Y_B1, 14.0)],
		["crate_wood", Vector3(-22.0, Y_B1, 4.0)], ["crate_wood", Vector3(12.0, Y_B1, 2.2)],
	])
	# ---- 1F 附加：珠宝/药店/员工区/街机/餐饮/安保（内容丰富度）----
	LB._kit_rows(furn, [
		["display_case", Vector3(-6.0, 0.0, -21.0)], ["display_case", Vector3(-2.0, 0.0, -21.0)],
		["counter", Vector3(-4.0, 0.0, -18.2)],
		["shelf_short", Vector3(8.0, 0.0, -21.0)], ["shelf_short", Vector3(12.0, 0.0, -21.0)],
		["counter", Vector3(10.0, 0.0, -18.2)],
		["desk", Vector3(19.0, 0.0, -22.0)], ["desk", Vector3(22.0, 0.0, -22.0)],
		["rack_low", Vector3(24.0, 0.0, -19.5)],
		["console", Vector3(-24.0, 0.0, 6.0)], ["console", Vector3(-20.0, 0.0, 6.0)],
		["stool", Vector3(-24.0, 0.0, 7.2)], ["stool", Vector3(-20.0, 0.0, 7.2)],
		["table_dining", Vector3(6.0, 0.0, 19.5)],
		["desk", Vector3(14.5, 0.0, 22.0)], ["box_low", Vector3(16.5, 0.0, 22.5)],
	])
	# ---- 1F ----
	LB._kit_rows(furn, [
		# 超市：四道货架列（切视线）+ 收银
		["shelf_long", Vector3(-24.0, 0.0, -22.0), 0.0], ["shelf_long", Vector3(-18.0, 0.0, -22.0), 0.0],
		["shelf_long", Vector3(-12.0, 0.0, -22.0), 0.0], ["shelf_long", Vector3(-21.0, 0.0, -19.0), 0.0],
		["shelf_long", Vector3(-15.0, 0.0, -19.0), 0.0],
		["cash_register", Vector3(-6.0, 0.0, -17.0), 0.0], ["cash_register", Vector3(-4.0, 0.0, -17.0), 0.0],
		["pallet_stack", Vector3(-24.0, 0.0, -17.0), 0.0],
		# 珠宝店 / 药店 / 员工区
		["display_case", Vector3(-5.0, 0.0, -21.0), 0.0], ["display_case", Vector3(-3.0, 0.0, -21.0), 0.0],
		["counter", Vector3(-1.0, 0.0, -18.0), 0.0],
		["shelf_short", Vector3(8.0, 0.0, -21.0), 0.0], ["shelf_short", Vector3(12.0, 0.0, -21.0), 0.0],
		["counter", Vector3(13.0, 0.0, -18.0), 0.0],
		["desk", Vector3(23.0, 0.0, -21.0), 0.0], ["rack_tall", Vector3(19.0, 0.0, -21.0), 0.0],
		["fridge", Vector3(17.0, 0.0, -21.0), 0.0], ["box_low", Vector3(21.0, 0.0, -19.0)],
		# 影城大厅 / 街机厅
		["sofa_l", Vector3(-22.0, 0.0, -10.0), 0.0], ["table_coffee", Vector3(-22.0, 0.0, -8.0), 0.0],
		["rug", Vector3(-20.0, 0.02, -6.0), 0.0],
		["rack_tall", Vector3(-22.0, 0.0, 6.0), 0.0], ["rack_tall", Vector3(-22.0, 0.0, 9.0), 0.0],
		["sofa_s", Vector3(-22.0, 0.0, 12.0), 0.0],
		# 家具城 / 运动城
		["sofa_l", Vector3(22.0, 0.0, -10.0), 0.0], ["bed_double", Vector3(22.0, 0.0, -6.0), 0.0],
		["wardrobe", Vector3(18.0, 0.0, -10.0), 0.0], ["wardrobe", Vector3(18.0, 0.0, -7.0), 0.0],
		["rack_mid", Vector3(22.0, 0.0, 6.0), 0.0], ["shelf_short", Vector3(18.0, 0.0, 9.0), 0.0],
		["rack_mid", Vector3(22.0, 0.0, 12.0), 0.0],
		# 后仓月台 / 餐饮 / 安保室 / 坡道厅
		["pallet_stack", Vector3(-22.0, 0.0, 18.0), 0.0], ["pallet_stack", Vector3(-18.0, 0.0, 18.0), 0.0],
		["pallet_stack", Vector3(-24.0, 0.0, 21.0), 0.0], ["rack_mid", Vector3(-20.0, 0.0, 22.0), 0.0],
		["box_low", Vector3(-13.5, 0.95, 21.5)],   # 物证台面（货运单，避开月台门摆动）
		["table_dining", Vector3(0.0, 0.0, 19.0), 0.0], ["stool", Vector3(0.0, 0.0, 20.2)],
		["table_dining", Vector3(4.0, 0.0, 21.5), 0.0], ["stool", Vector3(4.0, 0.0, 22.6)],
		["counter", Vector3(8.0, 0.0, 18.0), 0.0],
		["desk", Vector3(15.0, 0.0, 21.0), 0.0], ["rack_low", Vector3(16.5, 0.0, 18.5), 0.0],
		# 服务台（正门内）
		["service_counter", Vector3(-1.5, 0.0, -13.5), 0.0], ["service_counter", Vector3(1.5, 0.0, -13.5), 0.0],
		["box_low", Vector3(-1.0, 0.95, -13.5)],   # 物证台面（买家名单）
	])
	# ---- 2F（前后两排，前门后门都有掩体）----
	LB._kit_rows(furn, [
		["bed_queen", Vector3(-22.0, 4.2, -19.5), 0.0], ["wardrobe", Vector3(-17.0, 4.2, -19.5), 0.0],
		["dresser", Vector3(-22.0, 4.2, -17.0), 0.0],
		["rack_low", Vector3(-4.0, 4.2, -19.0), 0.0], ["box_low", Vector3(0.0, 4.2, -19.5)],
		["rack_low", Vector3(2.0, 4.2, -19.0), 0.0], ["box_hi", Vector3(-1.0, 4.2, -20.5)],
		["shoe_cabinet", Vector3(8.0, 4.2, -19.5), 0.0], ["shoe_cabinet", Vector3(13.0, 4.2, -19.5), 0.0],
		["bookshelf", Vector3(20.0, 4.2, -19.5), 0.0], ["bookshelf", Vector3(23.0, 4.2, -19.5), 0.0],
		["rack_clothes", Vector3(-22.0, 4.2, -8.0), 0.0], ["rack_clothes", Vector3(-22.0, 4.2, -4.0), 0.0],
		["rack_clothes", Vector3(-22.0, 4.2, 7.0), 0.0], ["rack_clothes", Vector3(-22.0, 4.2, 11.0), 0.0],
		["fridge", Vector3(22.0, 4.2, -8.0), 0.0], ["tv_stand", Vector3(22.0, 4.2, -4.0), 0.0],
		["tv_screen", Vector3(22.0, 4.2, -3.2), 0.0],
		["rack_low", Vector3(22.0, 4.2, 7.0), 0.0], ["box_low", Vector3(22.0, 4.2, 11.0)],
		["vanity", Vector3(-22.0, 4.2, 18.5), 0.0], ["console", Vector3(-17.0, 4.2, 18.5), 0.0],
		["display_case", Vector3(-2.0, 4.2, 18.5), 0.0], ["display_case", Vector3(2.0, 4.2, 18.5), 0.0],
		["sofa_s", Vector3(8.0, 4.2, 19.0), 0.0], ["rug", Vector3(12.0, 4.22, 19.0), 0.0],
		["rack_low", Vector3(16.0, 4.2, 18.5), 0.0], ["box_low", Vector3(21.0, 4.2, 19.0)],
		["rack_tall", Vector3(22.0, 4.2, 20.5), 0.0],
		# 经理室
		["desk", Vector3(-4.0, 4.2, -23.0), 0.0], ["bookshelf", Vector3(-1.0, 4.2, -23.0), 0.0],
		["box_low", Vector3(-4.0, 4.95, -22.8)],   # 物证台面（交易账本）
	])
	# ---- 3F ----
	LB._kit_rows(furn, [
		# 会议室：交易桌 + 一圈凳
		["counter", Vector3(-17.0, 8.4, -18.0), 0.0], ["stool", Vector3(-17.0, 8.4, -19.0)],
		["stool", Vector3(-14.0, 8.4, -19.0)], ["stool", Vector3(-20.0, 8.4, -19.0)],
		["counter", Vector3(-17.0, 8.4, -15.0), 0.0],
		# 财务室 / 主办公室 / 茶水间
		["desk", Vector3(-2.0, 8.4, -18.0), 0.0], ["cabinet_wall", Vector3(1.0, 8.4, -18.0), 0.0],
		["desk", Vector3(10.0, 8.4, -18.0), 0.0], ["bookshelf", Vector3(14.0, 8.4, -18.0), 0.0],
		["sofa_l", Vector3(12.0, 8.4, -14.0), 0.0], ["box_low", Vector3(10.0, 8.95, -18.0)],  # 物证（买家名单正本）
		["counter", Vector3(21.0, 8.4, -18.0), 0.0], ["fridge", Vector3(24.0, 8.4, -18.0), 0.0],
		["stool", Vector3(21.0, 8.4, -19.5)],
		# 仓储区 / 机房 / 安保室
		["rack_tall", Vector3(-22.0, 8.4, -8.0), 0.0], ["rack_tall", Vector3(-22.0, 8.4, -4.0), 0.0],
		["rack_tall", Vector3(-18.0, 8.4, -8.0), 0.0], ["pallet_stack", Vector3(-18.0, 8.4, 4.0), 0.0],
		["rack_tall", Vector3(22.0, 8.4, -8.0), 0.0], ["rack_tall", Vector3(22.0, 8.4, -4.0), 0.0],
		["box_hi", Vector3(18.0, 8.4, -8.0)], ["box_hi", Vector3(18.0, 8.4, -4.0)],
		["desk", Vector3(22.0, 8.4, 8.0), 0.0], ["rack_low", Vector3(18.0, 8.4, 8.0), 0.0],
		# 员工休息室 / 档案室 / 设备间
		["sofa_l", Vector3(-22.0, 8.4, 18.0), 0.0], ["table_coffee", Vector3(-17.0, 8.4, 18.0), 0.0],
		["tv_stand", Vector3(-22.0, 8.4, 21.0), 0.0], ["tv_screen", Vector3(-22.0, 8.4, 21.8), 0.0],
		["bookshelf", Vector3(-2.0, 8.4, 18.0), 0.0], ["bookshelf", Vector3(2.0, 8.4, 18.0), 0.0],
		["box_low", Vector3(4.0, 8.95, 18.0)],   # 物证台面（中间人）
		["rack_tall", Vector3(22.0, 8.4, 18.0), 0.0], ["box_hi", Vector3(18.0, 8.4, 21.0)],
	])
	# 2F 附加：四间北铺各补一道矮架（内容丰富度）
	LB._kit_rows(furn, [
		["rack_low", Vector3(-24.0, Y_2F, -20.5)], ["rack_low", Vector3(-5.0, Y_2F, -20.5)],
		["rack_low", Vector3(7.0, Y_2F, -20.5)], ["rack_low", Vector3(19.0, Y_2F, -20.5)],
	])
	# 3F 附加：仓储/机房/茶水间（内容丰富度）
	LB._kit_rows(furn, [
		["rack_mid", Vector3(-24.0, Y_3F, -8.0)], ["rack_mid", Vector3(-24.0, Y_3F, -4.0)],
		["box_low", Vector3(-20.0, Y_3F, 0.0)],
		["box_hi", Vector3(18.0, Y_3F, -9.0)], ["box_hi", Vector3(22.0, Y_3F, -9.0)],
		["counter", Vector3(8.0, Y_3F, -22.0)], ["stool", Vector3(10.5, Y_3F, -21.0)],
	])


# ------------------------------------------------------------
#  道具：柱网 / 车辆 / 招牌霓虹 / 机电箱
# ------------------------------------------------------------
static func _props(props: Node3D) -> void:
	var pm := Effects.mat(M_CONC)
	# B1 柱网 6×5（跳过房间/坡道/采光井/楼梯位）
	for px in [-20.0, -12.0, -4.0, 4.0, 12.0, 20.0]:
		for pz in [-16.0, -8.0, 0.0, 8.0, 16.0]:
			if pz < -18.0 or (px > 17.0 and pz > 4.0) or (absf(px) < 8.0 and absf(pz) < 10.0):
				continue
			if absf(px - 11.5) < 2.5 and pz > 8.0:
				continue
			LB._box_body(props, pm, Vector3(0.5, 3.2, 0.5), Vector3(px, -1.6, pz))
	# B1 车辆（两排，盖在柱网间）
	var cm := Effects.mat(M_CAR)
	var car_spots := [
		[-20.0, -12.0], [-12.0, -12.0], [-4.0, -12.0], [4.0, -12.0], [12.0, -12.0],
		[-20.0, 12.0], [-12.0, 12.0], [-4.0, 12.0], [4.0, 12.0], [12.0, 12.0],
		[-20.0, 16.0], [-12.0, 16.0], [-4.0, 16.0], [12.0, 16.0], [-20.0, -8.0], [12.0, -8.0],
	]
	for c in car_spots:
		LB._box_body(props, cm, Vector3(2.0, 1.5, 4.4), Vector3(float(c[0]), Y_B1 + 0.75, float(c[1])))
		LB._box_visual(props, Effects.mat(Color(0.1, 0.12, 0.16)), Vector3(1.7, 0.5, 2.2),
				Vector3(float(c[0]), Y_B1 + 1.5, float(c[1])))
	# 招牌（各层临街面）+ 霓虹
	var sign_mats := [Effects.mat(M_SIGN_RED), Effects.mat(M_SIGN_BLUE), Effects.mat(M_SIGN_GREEN)]
	var sign_names := ["MALL", "商  场", "24H", "餐饮", "影城", "服饰"]
	for i in 6:
		var x := -22.0 + float(i) * 8.8
		LB._box_visual(props, sign_mats[i % 3], Vector3(6.0, 1.6, 0.1),
				Vector3(x, 6.4, Z0 - 0.3))
	# 中庭对面的霓虹横额
	LB._box_visual(props, Effects.mat(M_NEON), Vector3(10.0, 0.5, 0.08), Vector3(0.0, 9.8, Z0 + 0.3))
	# 各层机电箱
	for mx in [-16.0, 16.0]:
		LB._box_body(props, Effects.mat(Color(0.5, 0.5, 0.55)), Vector3(0.8, 1.8, 0.5),
				Vector3(mx, 0.9, 23.0))
	# 3F 玻璃天花下方的"交易区"吊灯架（视觉）
	LB._box_visual(props, Effects.mat(Color(0.3, 0.3, 0.34)), Vector3(10.0, 0.15, 0.15),
			Vector3(0.0, Y_3F + 2.6, -4.0))


# ------------------------------------------------------------
#  灯光：夜间为主 —— 大部分关，关键位置几盏 + 中庭"玻璃光"
# ------------------------------------------------------------
static func _lights(root: Node3D) -> void:
	# 中庭光（从玻璃天花下来的月光/街灯）：每层一盏冷光，弱
	for y in [Y_1F + 2.6, Y_2F + 2.6, Y_3F + 2.6]:
		_omni(root, Vector3(0.0, y, 0.0), 0.5, 13.0)
	# 1F 关键位（正门 / 超市收银 / 月台）
	_omni(root, Vector3(0.0, 3.0, -19.0), 0.9, 9.0)
	_omni(root, Vector3(-5.0, 3.0, -17.0), 0.7, 7.0)
	_omni(root, Vector3(-15.0, 3.0, 19.0), 0.8, 8.0)
	# 2F 环廊两盏 + 3F 会议室一盏（交易区是亮的——戏在光里）
	_omni(root, Vector3(-11.0, 6.2, -13.0), 0.6, 7.0)
	_omni(root, Vector3(11.0, 6.2, 13.0), 0.6, 7.0)
	_omni(root, Vector3(-17.0, 10.4, -16.5), 1.1, 9.0)
	# B1 一盏（坡道口）
	_omni(root, Vector3(22.0, Y_B1 + 2.6, 3.0), 0.7, 8.0)
	# 外面街灯两颗
	_omni(root, Vector3(-8.0, 4.0, Z0 - 3.0), 0.8, 10.0)
	_omni(root, Vector3(10.0, 4.0, Z1 + 3.0), 0.8, 10.0)


static func _omni(parent: Node3D, pos: Vector3, energy: float = 1.0, range: float = 8.0) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_energy = energy
	l.omni_range = range
	l.light_color = Color(0.75, 0.82, 0.95)
	parent.add_child(l)
	l.add_to_group("villa_lights")


# ------------------------------------------------------------
#  装卸月台 + 逃跑卡车（南侧，+Z 逃逸）
# ------------------------------------------------------------
static func _spawn_truck(root: Node3D) -> void:
	var truck := GetawayTruck.new()
	truck.name = "GetawayTruck"
	truck.position = TRUCK_POS
	truck.rotation.y = PI          # 车头朝 +Z（南）
	root.add_child(truck)
	# 司机（MARKSMAN），离两入口 ≥11m
	var escort: Enemy = Enemy.new()
	escort.kind = Enemy.Kind.MARKSMAN
	root.add_child(escort)
	escort.position = TRUCK_CREW_POS
	# escape marker（南侧院外）
	var marker := Marker3D.new()
	marker.name = "EscapeMarker"
	marker.position = ESCAPE_MARKER
	root.add_child(marker)
	truck.escape_marker_path = marker.get_path()
	var d := GameState.diff_cfg()
	truck.escape_countdown = float(d.get("truck_escape", 180.0))


# ------------------------------------------------------------
#  掩体点（贴 cover 家具；标高按各层楼板）
# ------------------------------------------------------------
static func _cover_points(root: Node3D) -> void:
	var holder := Node3D.new()
	holder.name = "CoverPoints"
	root.add_child(holder)
	var defs := [
		# B1（停车区：箱子当掩体，见 _furniture 的对应 box_low）
		[Vector3(-16.0, Y_B1, 14.6), Vector3(0, 0, 1)],
		[Vector3(-22.0, Y_B1, 5.4), Vector3(0, 0, 1)],
		[Vector3(12.0, Y_B1, 3.6), Vector3(0, 0, 1)],
		# 1F
		[Vector3(-24.0, 0.0, -17.6), Vector3(0, 0, 1)],
		[Vector3(-6.0, 0.0, -16.4), Vector3(0, 0, 1)],
		[Vector3(-1.0, 0.0, -17.4), Vector3(0, 0, 1)],
		[Vector3(13.0, 0.0, -17.4), Vector3(0, 0, 1)],
		[Vector3(-22.0, 0.0, -8.6), Vector3(0, 0, 1)],
		[Vector3(-22.0, 0.0, 10.6), Vector3(0, 0, 1)],
		[Vector3(-22.0, 0.0, 13.4), Vector3(0, 0, 1)],
		[Vector3(22.0, 0.0, -8.6), Vector3(0, 0, 1)],
		[Vector3(22.0, 0.0, -4.6), Vector3(0, 0, 1)],
		[Vector3(-22.0, 0.0, 19.4), Vector3(0, 0, -1)],
		[Vector3(-18.0, 0.0, 19.4), Vector3(0, 0, -1)],
		[Vector3(0.0, 0.0, 20.2), Vector3(0, 0, -1)],
		[Vector3(4.0, 0.0, 22.6), Vector3(0, 0, -1)],
		[Vector3(8.0, 0.0, 19.2), Vector3(0, 0, -1)],
		[Vector3(16.5, 0.0, 19.7), Vector3(0, 0, -1)],
		[Vector3(-1.5, 0.0, -12.9), Vector3(0, 0, -1)],
		[Vector3(1.5, 0.0, -12.9), Vector3(0, 0, -1)],
		# 2F
		[Vector3(-22.0, 3.7, -18.3), Vector3(0, 0, 1)],
		[Vector3(-4.0, 3.7, -18.2), Vector3(0, 0, 1)],
		[Vector3(2.0, 3.7, -18.2), Vector3(0, 0, 1)],
		[Vector3(8.0, 3.7, -18.3), Vector3(0, 0, 1)],
		[Vector3(-22.0, 3.7, -6.8), Vector3(0, 0, 1)],
		[Vector3(-22.0, 3.7, 8.2), Vector3(0, 0, 1)],
		[Vector3(22.0, 3.7, -6.8), Vector3(0, 0, 1)],
		[Vector3(22.0, 3.7, 8.2), Vector3(0, 0, 1)],
		[Vector3(-17.0, 3.7, 19.7), Vector3(0, 0, -1)],
		[Vector3(8.0, 3.7, 20.2), Vector3(0, 0, -1)],
		[Vector3(16.0, 3.7, 19.7), Vector3(0, 0, -1)],
		[Vector3(22.0, 3.7, 21.7), Vector3(0, 0, -1)],
		[Vector3(-4.0, 3.7, -22.4), Vector3(0, 0, -1)],
		# 3F
		[Vector3(-17.0, 8.3, -19.2), Vector3(0, 0, 1)],
		[Vector3(-14.0, 3.7 + 4.6, -19.2), Vector3(0, 0, 1)],
		[Vector3(-20.0, 8.3, -19.2), Vector3(0, 0, 1)],
		[Vector3(-17.0, 8.3, -14.2), Vector3(0, 0, 1)],
		[Vector3(-2.0, 8.3, -17.2), Vector3(0, 0, 1)],
		[Vector3(10.0, 8.3, -17.2), Vector3(0, 0, 1)],
		[Vector3(12.0, 8.3, -12.8), Vector3(0, 0, 1)],
		[Vector3(21.0, 8.3, -17.2), Vector3(0, 0, 1)],
		[Vector3(22.0, 8.3, 9.2), Vector3(0, 0, 1)],
	]
	for d in defs:
		var cp := Node3D.new()
		cp.add_to_group("cover_points")
		holder.add_child(cp)
		cp.position = d[0]
		cp.set_meta("normal", d[1])


# ------------------------------------------------------------
#  Step 7 — spawn 接口
# ------------------------------------------------------------
static var _used: Array[Vector3] = []

static func enemy_pick(sd: int) -> Array[int]:
	var indices: Array[int] = []
	for i in SPAWNS.size():
		if (SPAWNS[i]["pos"] as Vector3).distance_to(get_player_entry()) > 9.0:
			indices.append(i)
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	for i in range(indices.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := indices[i]
		indices[i] = indices[j]
		indices[j] = tmp
	return indices


## 商场档位表：四层结构 + 约 30 个哨位。2026-10-25 难度重排（删宽松/加噩梦）后按
## 新三档 +1 档噩梦：人数由 mall_plan 按 DIFF_PLAN.enemies + vigilant 路由。
const MALL_PLANS := [
	{"enemies": 20, "marksmen": 3, "rush": 3},
	{"enemies": 26, "marksmen": 4, "rush": 3},
	{"enemies": 32, "marksmen": 5, "rush": 4},
	{"enemies": 38, "marksmen": 6, "rush": 5},
]


static func mall_plan(plan: Dictionary) -> Dictionary:
	if plan.is_empty() or not plan.has("enemies"):
		return MALL_PLANS[1]
	# 噩梦档显式路由：新表标准 12 / 硬核 14 / 噩梦 16，14 与 16 都会落进 n>=14 那条，
	# 不加这道门噩梦就只有硬核的人数 —— vigilant 键在，这里就认。
	if bool(plan.get("vigilant", false)):
		return MALL_PLANS[3]
	var n := int(plan["enemies"])
	if n <= 10:
		return MALL_PLANS[0]
	if n >= 14:
		return MALL_PLANS[2]
	return MALL_PLANS[1]


## 行为：表里明写 > 默认（其余一律据守）
static func _behavior_for(p: Vector3) -> String:
	for def in SPAWNS:
		if (def["pos"] as Vector3) == p and String(def.get("behavior", "")) != "":
			return String(def["behavior"])
	return _behavior_at(p)


static func assign_kinds(picked: Array, plan: Dictionary) -> Dictionary:
	var long_shot: Array[int] = []
	for idx in picked:
		var p: Vector3 = SPAWNS[idx]["pos"]
		# 3F / 2F 环廊岗 = 远视位，优先 marksmen
		if p.y > 7.0 or (p.y > 3.0 and absf(p.x) < 14.0 and absf(p.z) < 16.0):
			long_shot.append(idx)
	var kinds := {}
	for i in mini(int(plan.get("marksmen", 4)), long_shot.size()):
		kinds[long_shot[i]] = Enemy.Kind.MARKSMAN
	var rush_left := int(plan.get("rush", 3))
	for idx in picked:
		if rush_left <= 0:
			break
		var q: Vector3 = SPAWNS[idx]["pos"]
		if kinds.has(idx):
			continue
		if _behavior_for(q) == "rush":
			kinds[idx] = Enemy.Kind.RUSH
			rush_left -= 1
	return kinds


static func spawn_enemies(root: Node3D, sd: int, plan: Dictionary = {}) -> int:
	if SPAWNS.is_empty():
		return 0
	var use_plan := mall_plan(plan)
	seed(sd)
	_used.clear()
	var indices := enemy_pick(sd)
	var n_pick := mini(int(use_plan["enemies"]), indices.size())
	var picked := indices.slice(0, n_pick)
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
		var desired: String = String(def.get("behavior", ""))
		if desired == "":
			desired = _behavior_at(pos)
		e.behavior = desired
		_used.append(e.position)
		count += 1
	return count


static func _squad_of(pos: Vector3) -> int:
	if pos.y < -2.0:
		return 0      # B1
	if pos.y > 7.0:
		return 3      # 3F
	if pos.y > 3.5:
		return 2      # 2F
	return 1          # 1F


static func spawn_hostages(root: Node3D, sd: int) -> int:
	if HOSTAGE_SPOTS.is_empty():
		return 0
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
	if EVIDENCE_SPOTS.is_empty():
		return 0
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
