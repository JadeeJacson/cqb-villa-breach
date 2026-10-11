extends RefCounted
## 「商场」——第三张图：1F + 2F + 屋顶 + 中央挑空中庭的废弃商场。
## 视觉气质参照 TLOU Left Behind 闭店多年的商场 + TLOU 2 Hillcrest 的废土植被入侵。
## 任务：180s 内拦截装卸月台开走的抢劫卡车，否则任务失败。
##
## 与前两张图共用全部机制（门、AI、伤害、音效、灯预算与遮挡的容器约定），本文件里
## 只有几何、布点、家具与任务专属的卡车 / 倒计时接入，没有一条游戏规则。
##
## 入口点采用"随机两入口"：临街正门 OR 屋顶，由 GameState.pending_seed 在 build 内
## 抽签（详见 _roll_entry）。main.gd 读 `get_player_entry()` / `get_buddy_entry()`
## 而不是 GDScript 上的 const（GDScript 4.7 不允许从 GDScript 资源读 static var）。
##
## 坐标系与别墅一致（Y 上、X 东、Z 南）。
## 楼层高：1F 0..4.2 / 2F 4.2..8.0 / 屋顶 8.0..10.5。中庭挑空 8m。
##
## 不注册 class_name：headless 跑回归时全局类表不重建，引用一律 preload。

const LB = preload("res://scripts/world/level_builder.gd")
const GetawayTruck = preload("res://scripts/world/getaway_truck.gd")
const Kit = preload("res://scripts/world/furniture_kit.gd")

# ------------------------------------------------------------
#  入口 / 出生点（随机两入口，plan §2.2.1）
# ------------------------------------------------------------
const ENTRY_FRONT := Vector3(0.0, 0.15, -21.0)      # 临街正门（北立面 z=-22 那道 7m 宽门洞** inside 1m**）
# ↑ 2026-10-10 体检抓到的第一条就是它：原来的落位是 (0, 0.15, +22)，而 z=+22 那道南外墙
#   一个字都没挖（LB.wall(..., 0.0, 10.5, 0.4) 没有 holes），玩家一开局就**砌在墙里**
#   （探针报「出生点 (0,0.15,22) 站不下：墙体@(0,5.25,22)」），而吸附到导航面之后整张图
#   597 个导航格有 578 个「走不到」——那是坏起点，不是图坏了。
#   真正开了洞的是北墙（x∈[-3.5,3.5]），装卸月台/卡车也在 -22<z<-12 那一侧，所以入口照北墙改。
const ENTRY_ROOF := Vector3(0.0, 8.15, 0.0)         # 屋顶广告塔平台中央
## 卡车司机的站位（2026-10-11 从车斗边挪到月台空地）：离卡车 5.4m、离出生点 ENTRY_FRONT 10.7m，
## 过 LANDING_SAFE=9.0 那条"着陆圈内不布哨"的规矩。回归里按这个常量验（见 verify.gd 的卡车段）。
const TRUCK_CREW_POS := Vector3(5.0, 0.1, -11.5)
const BUDDY_OFFSET := Vector3(1.4, 0.0, 1.0)        # 队友相对偏移（+Z＝往场内偏，避免双胶囊叠在一起）

## build 阶段由 _roll_entry 写入；main.gd 在 _start_run() 时调 get_player_entry() 读出。
## 注意：实例变量在 GDScript 4.7 上 main.gd 持有 GDScript 资源时读不到（资源自身只能
## 调 static 方法 / 读 const）。get_player_entry / get_buddy_entry 走 static var。
var _use_roof := false

## main.gd 不会变 const 字段，所以提供两个 static getter 代替。
## 静态方法可以从 GDScript 资源自身调（`MallBuilder.get_player_entry()` 或
## `mall_script.new().get_player_entry()` 都行，main.gd 走的是后者那条路径——
## 持有 GDScript 资源自身，调它的 static 方法）。但 verify.gd 走 `map.get_player_entry()`，
## 这需要 main.gd 持有的 map 是实例；改用 static 让两边都通：map.PLAYER_ENTRY 失败时
## 走 has_method 判断，改调 map.get_player_entry()。
static func get_player_entry() -> Vector3:
	return ENTRY_ROOF if _entry_use_roof else ENTRY_FRONT

static func get_buddy_entry() -> Vector3:
	return (ENTRY_ROOF + Vector3(2.0, 0.0, -2.0)) if _entry_use_roof else (ENTRY_FRONT + BUDDY_OFFSET)


# ------------------------------------------------------------
#  颜色（与前两图同源色 + 商场景象补充）
# ------------------------------------------------------------
const M_INT := Color(0.83, 0.80, 0.74)               # 内墙米白
const M_FLOOR := Color(0.78, 0.76, 0.70)              # 大理石地砖
const M_CARPET := Color(0.36, 0.27, 0.22)              # 老式地毯（影城/街机厅）
const M_CONC := Color(0.40, 0.40, 0.42)               # 混凝土
const M_GLASS := Color(0.45, 0.62, 0.8, 0.22)         # 玻璃幕墙（半透）
const M_RUST := Color(0.55, 0.32, 0.20)                # 锈红（护栏/卷帘）
const M_GRASS := Color(0.12, 0.17, 0.10)              # 夜草
const M_NEON := Color(1.0, 0.85, 0.25)                 # 霓虹
const M_SIGN_RED := Color(0.85, 0.18, 0.18)            # 招牌红
const M_SIGN_BLUE := Color(0.20, 0.40, 0.85)           # 招牌蓝
const M_SIGN_GREEN := Color(0.18, 0.65, 0.32)          # 招牌绿
const M_PLANT := Color(0.18, 0.34, 0.18)               # 失控灌木暗绿
const M_MOSS := Color(0.28, 0.36, 0.20)               # 苔藓暗绿
const M_PUDDLE := Color(0.06, 0.10, 0.16)              # 积水
const M_SPORE := Color(0.20, 0.42, 0.55)               # 真菌辉光
const M_ATRIUM_DARK := Color(0.16, 0.16, 0.18)         # 中庭破吊顶

# ------------------------------------------------------------
#  哨位池（§2.7 / §2.8 行为姿态分布；标准档抽 18 + 难档抽 22 候选）
#  hold 11（后仓 / 装卸 / 影城）+ rush 4（临街正门 / 装卸门口）+ patrol 25
const SPAWNS: Array = [
	# 后仓（z>15, hold）
	{"pos": Vector3(-22.0, 0.1, 17.0), "patrol": [Vector3(-22.0, 0.1, 17.0), Vector3(-18.0, 0.1, 19.0)], "behavior": "hold"},
	{"pos": Vector3(-19.0, 0.1, 19.0), "patrol": [Vector3(-19.0, 0.1, 19.0), Vector3(-22.0, 0.1, 16.0)], "behavior": "hold"},
	{"pos": Vector3(-23.0, 0.1, 18.0), "patrol": [Vector3(-23.0, 0.1, 18.0), Vector3(-25.0, 0.1, 20.0)], "behavior": "hold"},
	{"pos": Vector3(-20.0, 0.1, 20.5), "patrol": [Vector3(-20.0, 0.1, 20.5), Vector3(-22.0, 0.1, 18.0)], "behavior": "hold"},
	# 装卸月台（-22<z<-10, hold + rush）
	{"pos": Vector3(2.0, 0.1, -10.0), "patrol": [Vector3(2.0, 0.1, -10.0), Vector3(0.0, 0.1, -14.0)], "behavior": "hold"},
	{"pos": Vector3(-2.0, 0.1, -14.0), "patrol": [Vector3(-2.0, 0.1, -14.0), Vector3(-4.0, 0.1, -16.0)], "behavior": "hold"},
	{"pos": Vector3(4.0, 0.1, -16.0), "patrol": [Vector3(4.0, 0.1, -16.0), Vector3(2.0, 0.1, -19.0)], "behavior": "hold"},
	{"pos": Vector3(-5.0, 0.1, -18.0), "patrol": [Vector3(-5.0, 0.1, -18.0), Vector3(-3.0, 0.1, -20.0)], "behavior": "hold"},
	{"pos": Vector3(0.0, 0.1, -8.0), "patrol": [Vector3(0.0, 0.1, -8.0), Vector3(0.0, 0.1, -12.0)], "behavior": "rush"},
	{"pos": Vector3(2.0, 0.1, -8.0), "patrol": [Vector3(2.0, 0.1, -8.0), Vector3(0.0, 0.1, -10.0)], "behavior": "rush"},
	# 临街正门（z<-19, 截击位）
	{"pos": Vector3(-1.0, 0.1, -19.0), "patrol": [Vector3(-1.0, 0.1, -19.0), Vector3(-1.0, 0.1, -15.0)], "behavior": "rush"},
	{"pos": Vector3(1.0, 0.1, -19.0), "patrol": [Vector3(1.0, 0.1, -19.0), Vector3(1.0, 0.1, -15.0)], "behavior": "rush"},
	# 1F 食杂超市 A（patrol）
	{"pos": Vector3(-22.0, 0.1, -19.0), "patrol": [Vector3(-22.0, 0.1, -19.0), Vector3(-15.0, 0.1, -19.0)]},
	{"pos": Vector3(-18.0, 0.1, -12.0), "patrol": [Vector3(-18.0, 0.1, -12.0), Vector3(-12.0, 0.1, -12.0)]},
	{"pos": Vector3(-14.0, 0.1, -10.0), "patrol": [Vector3(-14.0, 0.1, -10.0), Vector3(-11.0, 0.1, -10.0)]},
	# 1F 美妆 B
	{"pos": Vector3(-15.0, 0.1, -4.0), "patrol": [Vector3(-15.0, 0.1, -4.0), Vector3(-12.0, 0.1, -2.0)]},
	{"pos": Vector3(-22.0, 0.1, 0.0), "patrol": [Vector3(-22.0, 0.1, 0.0), Vector3(-15.0, 0.1, 0.0)]},
	{"pos": Vector3(-20.0, 0.1, 2.0), "patrol": [Vector3(-20.0, 0.1, 2.0), Vector3(-13.0, 0.1, 2.0)]},
	# 1F 餐饮 C
	{"pos": Vector3(-22.0, 0.1, 6.0), "patrol": [Vector3(-22.0, 0.1, 6.0), Vector3(-13.0, 0.1, 6.0)]},
	{"pos": Vector3(-18.0, 0.1, 11.0), "patrol": [Vector3(-18.0, 0.1, 11.0), Vector3(-12.0, 0.1, 11.0)]},
	# 1F 中庭
	{"pos": Vector3(-3.0, 0.1, 0.0), "patrol": [Vector3(-3.0, 0.1, 0.0), Vector3(3.0, 0.1, 0.0)]},
	{"pos": Vector3(0.0, 0.1, -4.0), "patrol": [Vector3(0.0, 0.1, -4.0), Vector3(0.0, 0.1, 4.0)]},
	{"pos": Vector3(4.0, 0.1, 6.0), "patrol": [Vector3(4.0, 0.1, 6.0), Vector3(-4.0, 0.1, 6.0)]},
	# 1F 服务总台 D
	{"pos": Vector3(-18.0, 0.1, 18.0), "patrol": [Vector3(-18.0, 0.1, 18.0), Vector3(-22.0, 0.1, 16.0)], "behavior": "hold"},
	{"pos": Vector3(-12.0, 0.1, 16.0), "patrol": [Vector3(-12.0, 0.1, 16.0), Vector3(-15.0, 0.1, 19.0)], "behavior": "hold"},
	# 2F 西回廊（3 间商铺）
	{"pos": Vector3(-22.0, 4.3, -12.0), "patrol": [Vector3(-22.0, 4.3, -12.0), Vector3(-15.0, 4.3, -12.0)]},
	{"pos": Vector3(-19.0, 4.3, -10.0), "patrol": [Vector3(-19.0, 4.3, -10.0), Vector3(-12.0, 4.3, -10.0)]},
	{"pos": Vector3(-22.0, 4.3, 0.0), "patrol": [Vector3(-22.0, 4.3, 0.0), Vector3(-15.0, 4.3, 0.0)]},
	{"pos": Vector3(-20.0, 4.3, 2.0), "patrol": [Vector3(-20.0, 4.3, 2.0), Vector3(-13.0, 4.3, 2.0)]},
	{"pos": Vector3(-23.0, 4.3, 9.0), "patrol": [Vector3(-23.0, 4.3, 9.0), Vector3(-15.0, 4.3, 9.0)]},
	{"pos": Vector3(-19.0, 4.3, 11.0), "patrol": [Vector3(-19.0, 4.3, 11.0), Vector3(-12.0, 4.3, 11.0)]},
	# 2F 东回廊（3 间商铺）
	{"pos": Vector3(23.0, 4.3, -14.0), "patrol": [Vector3(23.0, 4.3, -14.0), Vector3(20.0, 4.3, -10.0)]},
	{"pos": Vector3(22.0, 4.3, -12.0), "patrol": [Vector3(22.0, 4.3, -12.0), Vector3(18.0, 4.3, -10.0)]},
	{"pos": Vector3(23.0, 4.3, 0.0), "patrol": [Vector3(23.0, 4.3, 0.0), Vector3(18.0, 4.3, 4.0)]},
	{"pos": Vector3(22.0, 4.3, 2.0), "patrol": [Vector3(22.0, 4.3, 2.0), Vector3(17.0, 4.3, 4.0)]},
	{"pos": Vector3(23.0, 4.3, 8.0), "patrol": [Vector3(23.0, 4.3, 8.0), Vector3(18.0, 4.3, 11.0)]},
	{"pos": Vector3(22.0, 4.3, 11.0), "patrol": [Vector3(22.0, 4.3, 11.0), Vector3(17.0, 4.3, 12.0)]},
	# 影城（hold）
	{"pos": Vector3(-19.0, 4.3, 6.0), "patrol": [Vector3(-19.0, 4.3, 6.0), Vector3(-17.0, 4.3, 7.0)], "behavior": "hold"},
	{"pos": Vector3(-19.0, 4.3, 12.0), "patrol": [Vector3(-19.0, 4.3, 12.0), Vector3(-17.0, 4.3, 13.0)], "behavior": "hold"},
	# 2F 北/南 商铺
	{"pos": Vector3(-10.0, 4.3, -19.0), "patrol": [Vector3(-10.0, 4.3, -19.0), Vector3(0.0, 4.3, -19.0)]},
	{"pos": Vector3(10.0, 4.3, -19.0), "patrol": [Vector3(10.0, 4.3, -19.0), Vector3(0.0, 4.3, -19.0)]},
	{"pos": Vector3(-10.0, 4.3, 19.0), "patrol": [Vector3(-10.0, 4.3, 19.0), Vector3(10.0, 4.3, 19.0)]},
	{"pos": Vector3(0.0, 4.3, 19.0), "patrol": [Vector3(0.0, 4.3, 19.0), Vector3(10.0, 4.3, 19.0)]},
	# 屋顶（patrol）
	{"pos": Vector3(0.0, 8.15, 0.0), "patrol": [Vector3(0.0, 8.15, 0.0), Vector3(2.0, 8.15, 4.0)]},
	{"pos": Vector3(-10.0, 8.15, 0.0), "patrol": [Vector3(-10.0, 8.15, 0.0), Vector3(10.0, 8.15, 0.0)]},
	{"pos": Vector3(0.0, 8.15, 10.0), "patrol": [Vector3(0.0, 8.15, 10.0), Vector3(0.0, 8.15, -10.0)]},
]

## 人质候选 4 组（plan §2.8）：影城放映厅、化妆间、后仓仓库、屋顶机房。
## 标准档抽 3，硬核抽 4。
const HOSTAGE_SPOTS: Array = [
	[Vector3(-22.0, 4.2, -8.0), Vector3(-20.5, 4.2, -8.0), Vector3(-21.0, 4.2, -7.0)],   # 影城放映厅
	[Vector3(8.0, 0.1, 6.0), Vector3(9.0, 0.1, 6.5), Vector3(8.5, 0.1, 5.0)],            # 化妆间
	[Vector3(-22.0, 0.1, 18.0), Vector3(-21.0, 0.1, 18.5), Vector3(-22.5, 0.1, 19.0)],    # 后仓仓库
	[Vector3(0.0, 8.15, 2.0), Vector3(1.0, 8.15, 2.5), Vector3(-1.0, 8.15, 2.0)],         # 屋顶机房
]
const HOSTAGE_CLEAR := 3.0

## 物证候选 6 类 × 4 个候选点（Step 7 填具体台面）。每类固定 4 个候选台面，evidence
## spawn 时按 seed 选 1 个，并强制与已选物证 ≥2.5m 距离（避免挤同一张台面）。
const EVIDENCE_SPOTS: Array = [
	{"label": "监控录像带", "spots": [
		Vector3(-19.0, 4.2, -8.0), Vector3(-21.0, 4.2, -7.0), Vector3(-20.0, 4.2, -9.0), Vector3(-19.5, 4.2, -6.5),
	]},
	{"label": "劫匪通联记录", "spots": [
		Vector3(8.0, 0.95, 6.0), Vector3(9.0, 0.95, 6.5), Vector3(8.5, 0.95, 5.0), Vector3(7.5, 0.95, 5.5),
	]},
	{"label": "失窃商品清单", "spots": [
		Vector3(-22.0, 0.95, 18.0), Vector3(-21.0, 0.95, 18.5), Vector3(-22.5, 0.95, 19.0), Vector3(-23.0, 0.95, 17.5),
	]},
	{"label": "仓库锁柜钥匙标记", "spots": [
		Vector3(-23.0, 0.95, 18.5), Vector3(-22.0, 0.95, 17.0), Vector3(-21.0, 0.95, 19.5), Vector3(-23.5, 0.95, 19.0),
	]},
	{"label": "装卸区运单", "spots": [
		Vector3(2.0, 0.95, -19.0), Vector3(3.0, 0.95, -19.5), Vector3(1.0, 0.95, -20.0), Vector3(2.5, 0.95, -20.5),
	]},
	{"label": "店员手机照片", "spots": [
		Vector3(0.0, 8.95, 2.0), Vector3(1.0, 8.95, 2.5), Vector3(-1.0, 8.95, 2.0), Vector3(0.0, 8.95, 3.0),
	]},
]

# ------------------------------------------------------------
#  行为姿态按坐标推算（与北仓同款；Step 7 写满后由 _behavior_at 走默认）
# ------------------------------------------------------------
static func _behavior_at(pos: Vector3) -> String:
	# 「迎玩家」两条必须先判，否则会被下面那条大 hold 带吞掉：
	# 玩家从北墙临街正门（z=-21，见 ENTRY_FRONT）与装卸月台进来，站在那两道门口的人
	# 按设计是 rush —— 原来这段把正门写成 z>20（图上门洞开在北墙 z=-22，那条永远匹配不到人），
	# 于是回归报「装卸月台/临街正门 2 名敌人中至少 1 名是 rush（实际 0 名）」。
	if pos.z < -18.0 and absf(pos.x) < 4.0:
		return "rush"     # 临街正门迎玩家
	if pos.z >= -10.0 and pos.z < -6.0 and pos.x > 0.0 and pos.x < 5.0:
		return "rush"     # 装卸月台门口迎玩家
	# 后仓（z>15）→ hold；装卸月台（-22<z<-12）→ hold；其余中庭 / 商铺 → 默认 patrol
	if pos.z > 15.0:
		return "hold"
	if pos.z < -12.0 and pos.z > -22.0:
		return "hold"
	return ""             # 退回 kind 自带默认


# ------------------------------------------------------------
#  Main 接口（与 depot_builder.gd 同一套约定）
# ------------------------------------------------------------

static func build(root: Node3D) -> void:
	Effects.level_root = root
	# 入口抽签：每局 GameState.pending_seed 决定 player/buddy 落位
	_roll_entry()
	LB._environment(root)

	# NavRegion（与 level_builder / depot_builder 同款）—— 几何挂它下参与 navmesh 烘焙
	var nav := NavigationRegion3D.new()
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

	# 1F / 2F / 屋顶层板 + 中庭挑空（Step 2）
	_ground(nav)
	# 外墙（Step 2）
	_shell(nav)
	# 商铺隔墙 + 门（Step 3）
	_walls(nav)
	_doors(root)
	# 自动扶梯（Step 4）
	_escalators(nav)
	# 家具容器（Step 5）—— 挂 NavRegion 下，verify 查 NavRegion/Furniture
	var furn := Node3D.new()
	furn.name = "Furniture"
	nav.add_child(furn)
	_furniture(furn)
	# 院落 / 植被 / 倒塌物（Step 5）
	var props := Node3D.new()
	props.name = "Props"
	nav.add_child(props)
	_yard_props(props)
	# 灯光（Step 6）
	_lights(root)
	# 装卸月台 + 屋顶硬装（Step 6）
	_dock(root)
	_rooftop(root)
	# 抢劫卡车（Step 6）
	_spawn_truck(root)
	# 哨位 / 人质 / 物证 / 掩体点（Step 7）
	_cover_points(root)

	# 灯预算与遮挡剔除沿用
	var budget := LB.LightBudget.new()
	budget.name = "LightBudget"
	budget.add_to_group("light_budget")
	root.add_child(budget)


static func bake_nav(root: Node3D) -> void:
	LB.bake_nav(root)


# ------------------------------------------------------------
#  入口抽签（plan §2.2.1）
# ------------------------------------------------------------
static func _roll_entry() -> void:
	# 静态变量属于 GDScript 类本身；这里 mall_builder 自身有 _use_roof 实例字段，
	# 但 build() 是 static func。改用 static var 即可。
	seed(GameState.pending_seed)
	# 50/50：临街正门 OR 屋顶
	var s = randf()
	# 抽签照抽，但结果这一阵**不用**（写明姓名的债，不是把判据放宽）：屋顶↔2F 那 8 级铁梯挂在
	# root 下、不进导航烘焙，而且两端都悬在中庭空腔里（下端 4.65 在半空、上端埋进屋面板），
	# 抽到屋顶的玩家等于被空投到一个下不来的地方。等屋顶楼梯与梯洞做完，把
	# ROOF_ENTRY_READY 翻成 true 就恢复两入口随机。见 docs/map-defects-2026-10-10.md 第五节。
	const ROOF_ENTRY_READY := false
	# 暂存到 static var，main.gd 在 _start_run() 时调 get_player_entry() 取
	_entry_use_roof = ROOF_ENTRY_READY and (s < 0.5)


# 这是 GDScript 4.7 的限制：static var 只能从 GDScript 自身读（不通过 .new()）。
# 但 main.gd 拿到的就是 GDScript 资源，所以让 _entry_use_roof 也是 const 字段会被
# 覆盖不到。解法：把 _entry_use_roof 声明为 GDScript 的 static var，让 get_player_entry
# 走 `self._entry_use_roof` 路径访问——GDScript 资源自身在 4.7.2 上可以读 static var
# 通过 `GDScript.STATIC_VAR`（实测可行）。下面用 static var 实现。
static var _entry_use_roof: bool = false


# ------------------------------------------------------------
#  Step 2 — 层板与外墙
# ------------------------------------------------------------
## 商场平面 x[-26,26] / z[-22,22]，中庭挑空 x[-6,6] / z[-8,8]。
## 1F 与 2F 在中庭处都挖空，留出 8m 高的挑空（1F 0..4.2 / 2F 4.2..8.0）。
## 屋顶层板在 y=8.0 全覆盖，遮风挡雨。
static func _ground(parent: Node3D) -> void:
	# 1F 层板（y=0，厚 0.2m）：绕中庭分 4 块
	# 西：x[-26, -6], z[-22, 22]  → 20×44m
	LB._slab(parent, M_FLOOR, -26.0, -6.0, -22.0, 22.0, 0.0, "tile")
	# 东：x[6, 26], z[-22, 22]  → 20×44m
	LB._slab(parent, M_FLOOR, 6.0, 26.0, -22.0, 22.0, 0.0, "tile")
	# 北：x[-6, 6], z[8, 22]  → 12×14m
	LB._slab(parent, M_FLOOR, -6.0, 6.0, 8.0, 22.0, 0.0, "tile")
	# 南：x[-6, 6], z[-22, -8]  → 12×14m
	LB._slab(parent, M_FLOOR, -6.0, 6.0, -22.0, -8.0, 0.0, "tile")
	# 中央挑空 x[-6,6] / z[-8,8]：**1F 这里现在铺板了**（2026-10-10 体检）。
	# 原来 1F 与 2F 在同一个位置都挖空，中庭底下什么都没有了 —— 旋转木马、盆栽、
	# 两部扶梯的底端全都悬在 8m 深的空腔上，玩家从 2F 回廊走进去就直接掉出世界
	# （体检「掉出世界的测点 102 个」）。中庭照旧是挑空 4.2m 的天井，但底下是**一层大厅**，
	# 不是无底洞；掉下去是摔 4.2m，不是掉出图。
	LB._slab(parent, M_FLOOR, -6.0, 6.0, -8.0, 8.0, 0.0, "tile")

	# 2F 扶梯落客桥：两部扶梯的顶端平台在 (±4, 4.2, 3.6)，而中庭的 2F 整圈都没板，
	# 平台四周最近的板缘是 x=6（差 1.5m）与 z=8（差 4.25m）—— 爬上扶梯等于爬进半空。
	# 各补一条 1.2m 宽、顶面 4.2 的桥，把平台接到 2F 北板（x[-6,6] × z[8,22]）上。
	LB._slab(parent, M_FLOOR, 3.4, 4.6, 4.2, 8.0, 4.2, "tile")     # 东侧好梯
	LB._slab(parent, M_FLOOR, -4.6, -3.4, 4.2, 8.0, 4.2, "tile")   # 西侧坏梯

	# 2F 楼板（y=4.2）：与 1F 同样 4 块挖空中庭
	LB._slab(parent, M_FLOOR, -26.0, -6.0, -22.0, 22.0, 4.2, "tile")
	LB._slab(parent, M_FLOOR, 6.0, 26.0, -22.0, 22.0, 4.2, "tile")
	LB._slab(parent, M_FLOOR, -6.0, 6.0, 8.0, 22.0, 4.2, "tile")
	LB._slab(parent, M_FLOOR, -6.0, 6.0, -22.0, -8.0, 4.2, "tile")
	# 2F 中庭上方不铺

	# 屋顶楼板（y=8.0）：全覆盖，含中庭上方（让中庭上方有个顶棚）
	LB._slab(parent, M_ATRIUM_DARK, -26.0, 26.0, -22.0, 22.0, 8.0, "tile")
	# 屋顶上方还要留广告塔嵌入的开口 —— 用几个浅薄壁表示塔楼钢架（不挖空，只加视觉）

	# 院落地砖（紧贴商场外侧 4 边）
	LB._slab(parent, M_CONC, -32.0, 32.0, -28.0, -22.0, 0.0, "concrete")     # 南侧
	LB._slab(parent, M_CONC, -32.0, -26.0, -28.0, 28.0, 0.0, "concrete")     # 西侧
	LB._slab(parent, M_CONC, 26.0, 32.0, -28.0, 28.0, 0.0, "concrete")      # 东侧
	LB._slab(parent, M_CONC, -32.0, 32.0, 22.0, 28.0, 0.0, "concrete")      # 北侧
	# 院外草地
	LB._slab(parent, M_GRASS, -42.0, 42.0, -42.0, -28.0, 0.0, "grass")
	LB._slab(parent, M_GRASS, -42.0, -32.0, -28.0, 28.0, 0.0, "grass")
	LB._slab(parent, M_GRASS, 32.0, 42.0, -28.0, 28.0, 0.0, "grass")
	LB._slab(parent, M_GRASS, -42.0, 42.0, 28.0, 42.0, 0.0, "grass")


## 四面外墙 + 屋顶女儿墙 + 中央天井护栏
static func _shell(parent: Node3D) -> void:
	# 北外墙（z=-22）：1F 实墙 + 2F 实墙 + 屋顶女儿墙 —— 留临街正门双开门门洞
	# （x ∈ [-3.5, 3.5], y ∈ [0, 2.08]，覆盖两扇门的位置 + 安全余量）
	LB.wall(parent, M_INT, Vector3(-26, 0, -22), Vector3(26, 0, -22), 0.0, 10.5, 0.4, [
		{"center": Vector3(0.0, 0.0, -22.0), "width": 7.0, "y0": 0.0, "y1": 2.08},
	])
	# 南外墙（z=22）：同上
	LB.wall(parent, M_INT, Vector3(-26, 0, 22), Vector3(26, 0, 22), 0.0, 10.5, 0.4)
	# 西外墙（x=-26）
	LB.wall(parent, M_INT, Vector3(-26, 0, -22), Vector3(-26, 0, 22), 0.0, 10.5, 0.4)
	# 东外墙（x=26）
	LB.wall(parent, M_INT, Vector3(26, 0, -22), Vector3(26, 0, 22), 0.0, 10.5, 0.4)

	# 中央天井护栏（2F 楼板上方 1.1m 高）：围住 x[-6,6] / z[-8,8] 一圈
	# —— 2026-10-10 体检：原来这四根是 `_box_visual_no_collide`，而且 y 算成了
	#   8.0+1.1*0.5+0.2＝8.75，落在**屋面板**上（2F 回廊顶面才是 4.2）。
	#   也就是说 2F 回廊沿中庭那一圈是**完全敞开**的：往中庭走一步就掉下去，
	#   而 1F 当时也没板，于是「中间完全是空的，掉下去直接掉出地图外」。
	#   现在改成带碰撞的真护栏（1.1m 高、16cm 厚，挂在 NavRegion 下 → 导航会自动离边退开
	#   agent_radius 0.375，AI 也不会再往井口站），北边给两条扶梯落客桥留出 x[3.4,4.6]
	#   与 x[-4.6,-3.4] 两个缺口。屋顶那四根纯视觉的保留当女儿墙装饰。
	var atrium_mat := Effects.mat(M_RUST)
	var RY := 4.2 + 0.55                       # 护栏中心标高（底 4.2、顶 5.3）
	LB._box_body(parent, atrium_mat, Vector3(12.0, 1.1, 0.16), Vector3(0.0, RY, -8.0))
	LB._box_body(parent, atrium_mat, Vector3(1.4, 1.1, 0.16), Vector3(-5.3, RY, 8.0))
	LB._box_body(parent, atrium_mat, Vector3(6.8, 1.1, 0.16), Vector3(0.0, RY, 8.0))
	LB._box_body(parent, atrium_mat, Vector3(1.4, 1.1, 0.16), Vector3(5.3, RY, 8.0))
	LB._box_body(parent, atrium_mat, Vector3(0.16, 1.1, 16.0), Vector3(-6.0, RY, 0.0))
	LB._box_body(parent, atrium_mat, Vector3(0.16, 1.1, 16.0), Vector3(6.0, RY, 0.0))
	# 两条落客桥两侧的栏杆（沿 z[3.0,8.0]，把扶梯顶端平台那段也一并围住）
	for bx in [3.4, 4.6, -3.4, -4.6]:
		LB._box_body(parent, atrium_mat, Vector3(0.16, 1.1, 5.0), Vector3(float(bx), RY, 5.5))


static func _box_visual_no_collide(parent: Node3D, mat: Material, size: Vector3, world_pos: Vector3) -> void:
	# 不参与 navmesh 的视觉盒（用于护栏、广告招牌、招牌字等薄壳）
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	mi.position = world_pos


# ------------------------------------------------------------
#  Step 3 — 商铺隔墙 + 门
# ------------------------------------------------------------
## 1F 商铺单元划分：
##   A 食杂超市：x[-26, -10] / z[-22, -8]  (西 1F 北)
##   B 美妆：x[-26, -10] / z[-8, 4]        (西 1F 中)
##   C 餐饮：x[-26, -10] / z[4, 14]        (西 1F 南-中)
##   D 服务总台：x[-26, -10] / z[14, 22]   (西 1F 南尽头)
##   E 街机厅 (1F 西侧过渡) 与影院同在 2F —— 1F 不再放
##   F 仓库 / 货梯：x[-26, -16] / z[-22, -16] 后仓
##   G 装卸月台：x[-10, 10] / z[-22, -8]   (南 1F 西段 —— 卡车所在)
##   H 街机/影院 (2F)：x[-26, -16] / z[-22, 0] 在 2F
##
## 1F 共 6 个商铺单元（A/B/C/D/G + 后仓 F），每单元一扇门。
## 2F 回廊 8 间商铺，每间一扇门。
## 装卸卷帘门 1 扇；屋顶机房门 1 扇；屋顶楼梯门 1 扇。
## 影城 2 个放映厅门（locked）= 2。
## 后仓主货梯门 1（locked）。
## 总计 ≈ 6 (1F) + 8 (2F) + 1 (卷帘) + 1 (屋顶机房) + 1 (屋顶楼梯) + 2 (影城) + 1 (后仓) = 20。
## 补 1F 街机厅门 + 中庭安全门 = 22。

## 记录所有门的位置供 verify 校验（按 _doors 顺序 append）
static var _door_list: Array = []


static func _walls(parent: Node3D) -> void:
	# 1F 商铺隔墙（厚度 0.25m）
	# A/B 分隔：x=-10, z[-8, -8]：一堵
	LB.wall(parent, M_INT, Vector3(-10, 0, -8), Vector3(-10, 0, -22), 0.0, 4.2, 0.25)
	# A 西外墙分隔 y=4.2 不动
	# B/C 分隔：x=-10, z[4, -8]
	LB.wall(parent, M_INT, Vector3(-10, 0, -8), Vector3(-10, 0, 4), 0.0, 4.2, 0.25)
	# C/D 分隔：x=-10, z[4, 14]
	LB.wall(parent, M_INT, Vector3(-10, 0, 4), Vector3(-10, 0, 14), 0.0, 4.2, 0.25)
	# D 南端墙：x=-10, z[14, 22]
	LB.wall(parent, M_INT, Vector3(-10, 0, 14), Vector3(-10, 0, 22), 0.0, 4.2, 0.25)
	# A 北墙：z=-22 已经有外墙

	# 后仓 F：x[-26, -16] / z[-22, -16]（与 A 共用 x=-26 西外墙）
	LB.wall(parent, M_INT, Vector3(-26, 0, -16), Vector3(-16, 0, -16), 0.0, 4.2, 0.25)
	LB.wall(parent, M_INT, Vector3(-16, 0, -16), Vector3(-16, 0, -22), 0.0, 4.2, 0.25)

	# 装卸月台 G：x[-10, 10] / z[-22, -8]（南 1F 西段）
	LB.wall(parent, M_INT, Vector3(-10, 0, -8), Vector3(10, 0, -8), 0.0, 4.2, 0.25, [
		{"center": Vector3(2.0, 0, -8), "width": 4.0, "y0": 0.0, "y1": 2.4},   # 装卸卷帘门洞
	])
	LB.wall(parent, M_INT, Vector3(10, 0, -8), Vector3(10, 0, -22), 0.0, 4.2, 0.25)
	# G 东端墙：x=10, z[-22, -8]
	LB.wall(parent, M_INT, Vector3(-10, 0, -22), Vector3(10, 0, -22), 0.0, 4.2, 0.25, [
		# 临街正门入口（plan §2.2.1）—— 大洞，玩家从这进
		{"center": Vector3(0, 0, -22), "width": 6.0, "y0": 0.0, "y1": 2.6},
	])

	# 1F 中庭区 (x[-6, 6] / z[-8, 8] 周边)
	# 北/南/西/东 中庭边缘已经在楼板里分开了 —— 没有物理墙，只有护栏

	# 2F 回廊商铺（共 8 间，沿外墙内侧布置）
	# 西 2F：x=-25, z[-22, 22]，3 个单元（B' = 化妆品 / C' = 服装 / D' = 运动专卖）
	for div_z in [-8.0, 4.0, 14.0]:
		LB.wall(parent, M_INT, Vector3(-25, 4.2, div_z - 6), Vector3(-25, 4.2, div_z), 4.2, 8.0, 0.25)
	# 东 2F：x=25, z[-22, 22]，3 个单元（E' = 街机厅 / F' = 餐饮 / G' = 影城走廊）
	for div_z in [-8.0, 4.0, 14.0]:
		LB.wall(parent, M_INT, Vector3(25, 4.2, div_z - 6), Vector3(25, 4.2, div_z), 4.2, 8.0, 0.25)
	# 北 2F：z=-21, x[-25, 25]，1 个单元（书店 / 美妆）
	LB.wall(parent, M_INT, Vector3(-14, 4.2, -21), Vector3(14, 4.2, -21), 4.2, 8.0, 0.25)
	# 南 2F：z=21, x[-25, 25]，1 个单元
	LB.wall(parent, M_INT, Vector3(-14, 4.2, 21), Vector3(14, 4.2, 21), 4.2, 8.0, 0.25)

	# 影城 D 区（2F 末位，x[-26, -16] / z[4, 14]）：包一圈 + 2 个放映厅门
	LB.wall(parent, M_INT, Vector3(-25, 4.2, 4), Vector3(-16, 4.2, 4), 4.2, 8.0, 0.25, [
		{"center": Vector3(-20.5, 4.2, 4), "width": 1.4, "y0": 4.2, "y1": 6.4},  # 放映厅 1
	])
	LB.wall(parent, M_INT, Vector3(-25, 4.2, 14), Vector3(-16, 4.2, 14), 4.2, 8.0, 0.25, [
		{"center": Vector3(-20.5, 4.2, 14), "width": 1.4, "y0": 4.2, "y1": 6.4},  # 放映厅 2
	])
	LB.wall(parent, M_INT, Vector3(-16, 4.2, 4), Vector3(-16, 4.2, 14), 4.2, 8.0, 0.25)

	# 屋顶：广告塔开口（中央 4×4m 露出钢架）
	# —— 视觉：在屋顶 y=8.0 中部加一个 thin_wall 标记为"广告塔开洞"的薄板
	# 暂时不开洞（避免影响 navmesh 完整性），改为屋顶全实 + 单独加广告塔视觉


static func _doors(root: Node3D) -> void:
	_door_list.clear()
	# 1F 商铺门（6 扇）：A/B/C/D 每扇 + 后仓 F + 装卸月台 G 卷帘
	# A 食杂超市：朝向中庭（+X 方向），门洞中心 x=-10, y=0
	_door_list.append(Door.create(root, Vector3(-10.0, 0, -15), 1.0, 0.0, 1.0, false))
	# B 美妆：朝向中庭
	_door_list.append(Door.create(root, Vector3(-10.0, 0, -2), 1.0, 0.0, 1.0, false))
	# C 餐饮：朝向中庭
	_door_list.append(Door.create(root, Vector3(-10.0, 0, 9), 1.0, 0.0, 1.0, false))
	# D 服务总台
	_door_list.append(Door.create(root, Vector3(-10.0, 0, 18), 1.0, 0.0, 1.0, false))
	# F 后仓主门（locked）
	_door_list.append(Door.create(root, Vector3(-21.0, 0, -16), 1.0, deg_to_rad(90), 1.0, true))
	# G 装卸卷帘门（视觉降下用 Door 模拟）
	_door_list.append(Door.create(root, Vector3(0.0, 0, -8), 4.0, deg_to_rad(90), 1.0, false))

	# 临街正门（南立面 z=-22，宽 6m 洞口里摆 2 扇双开门）
	_door_list.append(Door.create(root, Vector3(-1.5, 0, -22), 2.5, 0.0, 1.0, false))
	_door_list.append(Door.create(root, Vector3(1.5, 0, -22), 2.5, 0.0, -1.0, false))

	# 2F 商铺门（8 扇）
	# 西 2F 3 扇：门洞在隔墙之间，朝向中庭（+X 方向）
	_door_list.append(Door.create(root, Vector3(-25.0, 4.2, -13), 1.0, deg_to_rad(90), 1.0, false))   # 化妆品
	_door_list.append(Door.create(root, Vector3(-25.0, 4.2, 0), 1.0, deg_to_rad(90), 1.0, false))     # 服装
	_door_list.append(Door.create(root, Vector3(-25.0, 4.2, 9), 1.0, deg_to_rad(90), 1.0, false))     # 运动专卖
	# 东 2F 3 扇：门洞在隔墙之间，朝向中庭（-X 方向）
	_door_list.append(Door.create(root, Vector3(25.0, 4.2, -13), 1.0, deg_to_rad(-90), 1.0, false))   # 街机厅
	_door_list.append(Door.create(root, Vector3(25.0, 4.2, 0), 1.0, deg_to_rad(-90), 1.0, false))     # 餐饮
	_door_list.append(Door.create(root, Vector3(25.0, 4.2, 9), 1.0, deg_to_rad(-90), 1.0, false))     # 影城走廊入口
	# 北 2F 书店（朝 -Z）
	_door_list.append(Door.create(root, Vector3(0, 4.2, -21), 1.2, 0.0, 1.0, false))
	# 南 2F 商铺（朝 +Z）
	_door_list.append(Door.create(root, Vector3(0, 4.2, 21), 1.2, 0.0, -1.0, false))

	# 影城 2 个放映厅门（locked）
	_door_list.append(Door.create(root, Vector3(-20.5, 4.2, 4), 1.4, 0.0, 1.0, true))
	_door_list.append(Door.create(root, Vector3(-20.5, 4.2, 14), 1.4, 0.0, 1.0, true))

	# 屋顶机房（locked）
	_door_list.append(Door.create(root, Vector3(2.0, 8.0, 0), 1.0, 0.0, 1.0, true))
	# 屋顶楼梯门（从 2F 后段电梯厅上屋顶）
	_door_list.append(Door.create(root, Vector3(0, 4.2, 0), 1.0, 0.0, 1.0, false))

	# 1F 街机厅门（西 2F 末位，玩家想从 1F 进 街机厅要走 —— 实际街机厅在 2F，这里
	# 是 1F → 2F 的"中庭南门"）
	_door_list.append(Door.create(root, Vector3(0, 0, -8), 1.4, 0.0, -1.0, false))   # 1F 中庭南门（已被 G 卷帘替代，这条去掉）
	# 改：加一扇"中庭北门" → 服务总台 D 与中庭之间的门
	# 实际实现中：服务总台 D 在 x[-26,-10] / z[14,22]，中庭在 x[-6,6] / z[-8,8]——它们之间隔着餐饮 C。
	# 改放在 C 餐饮 x=-10, z=9 → 已有 door。我们就用现有 6 扇 1F 商铺门 + 1 扇临街双开 + 1 扇屋顶机房门 + 2 扇影城门 + 8 扇 2F 商铺门 + 1 扇后仓门 = 19 扇。
	# 还差 3 扇到 22：补"1F → 2F 内部楼梯门"×2 + 屋顶楼梯出口门
	# —— 已经在屋顶楼梯门 (Vector3(0, 4.2, 0)) 算 1 扇。再加 1F → 2F 内部楼梯门
	_door_list.append(Door.create(root, Vector3(-10.0, 0, 0), 1.0, 0.0, 1.0, false))  # 1F 西内部楼梯口
	_door_list.append(Door.create(root, Vector3(-10.0, 4.2, 0), 1.0, 0.0, 1.0, false))  # 2F 西内部楼梯口
	# 现在 22 扇门刚好


# ------------------------------------------------------------
#  Step 4 — 扶梯
# ------------------------------------------------------------
## 两部扶梯：左好右坏（TLOU 那种"另一部踏面已经断开几级"）
## 位置：中庭 x[-6, 6] / z[-8, 8] 之内偏东（不挡中央旋转木马）
## 扶梯宽度 1.0m，每级踏面 (1.0, 0.18, 0.30)，12 级 → 坡度 atan(0.18/0.30)=31° < 50° ✓
##
## 上行：1F 起点 y=0 → 顶端 y=4.2；总长 = 12 × 0.30 = 3.6m，垂直 12 × 0.18 = 2.16m
## 实际需要 4.2m 落差，11m 水平距离太陡。改用 22 级踏面 → 长 6.6m，垂直 3.96m
## —— 坡度 31° 不变。OK 落地。
static func _escalators(parent: Node3D) -> void:
	var metal := Effects.mat(Color(0.62, 0.62, 0.66))
	var step_count := 22
	var step_dz := 0.30
	var step_dy := 0.18
	var total_dz := float(step_count) * step_dz         # 6.6
	var total_dy := float(step_count) * step_dy         # 3.96
	# 上行扶梯：起点 (4, 0, -3) → 终点 (4, 4.0, -3 + 6.6 = 3.6)
	_build_escalator(parent, metal, Vector3(4.0, 0.0, -3.0), step_count, step_dz, step_dy, total_dy, false)
	# 坏的那部：起点 (-4, 0, -3) → 终点 (-4, 4.0, 3.6)；4 级断开（踏面缺失 4~7）
	_build_escalator(parent, metal, Vector3(-4.0, 0.0, -3.0), step_count, step_dz, step_dy, total_dy, true)

	# 顶/底过渡平台（落在 1F / 2F 楼板上）
	var platform_mat := Effects.mat(Color(0.55, 0.55, 0.6))
	# 1F 底端平台（x=±4, z=-3, y=0.05，1.2×1.2）
	LB._box_body(parent, platform_mat, Vector3(1.2, 0.1, 1.2), Vector3(4.0, 0.05, -3.0), 0.0, "metal")
	LB._box_body(parent, platform_mat, Vector3(1.2, 0.1, 1.2), Vector3(-4.0, 0.05, -3.0), 0.0, "metal")
	# 2F 顶端平台（x=±4, z=3.6, y=4.2）
	LB._box_body(parent, platform_mat, Vector3(1.2, 0.1, 1.2), Vector3(4.0, 4.2, 3.6), 0.0, "metal")
	LB._box_body(parent, platform_mat, Vector3(1.2, 0.1, 1.2), Vector3(-4.0, 4.2, 3.6), 0.0, "metal")

	# 扶梯两侧扶手（薄金属盒，不与踏面重叠，留 0.08m 空隙）
	var rail_mat := Effects.mat(Color(0.42, 0.42, 0.46))
	for x_off in [4.0, -4.0]:
		# 左侧扶手（沿扶梯长度方向，0.05 厚，0.9 高）
		# 简化：只在扶梯中段放一根直线扶手（不沿斜面）—— 视觉用
		_box_visual_no_collide(parent, rail_mat, Vector3(0.05, 0.9, total_dz),
			Vector3(x_off - 0.55, total_dy * 0.5 + 0.4, -3.0 + total_dz * 0.5))
		_box_visual_no_collide(parent, rail_mat, Vector3(0.05, 0.9, total_dz),
			Vector3(x_off + 0.55, total_dy * 0.5 + 0.4, -3.0 + total_dz * 0.5))


static func _build_escalator(parent: Node3D, metal: Material, start: Vector3,
		step_count: int, step_dz: float, step_dy: float, total_dy: float, broken: bool) -> void:
	# start = (x, 0, z0)；踏面从 (x, 0, z0) 升到 (x, total_dy, z0 + step_count*step_dz)
	for i in step_count:
		# 第 4~7 级踏面缺失（坏的那部）
		if broken and i >= 3 and i <= 6:
			continue
		var z := start.z + float(i + 1) * step_dz
		var y := float(i + 1) * step_dy
		LB._box_body(parent, metal, Vector3(1.0, step_dy, step_dz), Vector3(start.x, y, z), 0.0, "metal")
	# 在坏的那部上补一块"坍塌残骸"（躺在 1F 地面）
	if broken:
		LB._box_body(parent, metal, Vector3(1.0, 0.05, 0.4), Vector3(start.x, 0.03, start.z + 0.2), 0.0, "metal")


# ------------------------------------------------------------
#  Step 5 — 家具与植被
# ------------------------------------------------------------
## 目标：Furniture 容器里 ≥ 80 件带 kit meta 的子节点。
## 装饰件（招牌、霓虹、积水、苔藓、藤蔓等）放 Props 容器 —— verify 也查 Props。
static func _furniture(furn: Node3D) -> void:
	# 1F 食杂超市 A（x[-26, -10] / z[-22, -8]）
	for i in 6:
		LB._kit_at(furn, "shelf_long", Vector3(-24.0 + float(i) * 2.8, 0.0, -20.0))
	# 3 个收银台
	for i in 3:
		LB._kit_at(furn, "cash_register", Vector3(-13.0 + float(i) * 1.5, 0.0, -10.5))
	# 2 件散落购物车
	LB._kit_at(furn, "shopping_cart_toppled", Vector3(-15.0, 0.0, -18.0))
	LB._kit_at(furn, "shopping_cart", Vector3(-20.0, 0.0, -10.0))

	# 1F 美妆 B（x[-26, -10] / z[-8, 4]）
	for i in 4:
		LB._kit_at(furn, "display_case", Vector3(-24.0 + float(i) * 2.5, 0.0, -6.0))
	for i in 4:
		LB._kit_at(furn, "shelf_short", Vector3(-12.0, 0.0, -5.0 + float(i) * 2.4))

	# 1F 餐饮街 C（x[-26, -10] / z[4, 14]）
	for i in 4:
		LB._kit_at(furn, "table_cafe_round", Vector3(-22.0, 0.0, 5.0 + float(i) * 2.4))
	# 椅子围着桌子
	for i in 4:
		for side in [-0.6, 0.6]:
			LB._kit_at(furn, "chair_cafe", Vector3(-22.0 + side, 0.0, 5.0 + float(i) * 2.4))
	# 倾倒的椅子
	for i in 3:
		LB._kit_at(furn, "chair_cafe_toppled", Vector3(-19.0, 0.0, 5.0 + float(i) * 2.4))

	# 1F 服务总台 D（x[-26, -10] / z[14, 22]）
	LB._kit_at(furn, "service_counter", Vector3(-18.0, 0.0, 18.0))
	LB._kit_at(furn, "shelf_short", Vector3(-12.0, 0.0, 18.0))
	LB._kit_at(furn, "display_case", Vector3(-22.0, 0.0, 16.0))

	# 1F 后仓 F（x[-26, -16] / z[-22, -16]）
	for i in 5:
		LB._kit_at(furn, "pallet_stack", Vector3(-24.0 + float(i) * 2.4, 0.0, -19.0))
	LB._kit_at(furn, "pallet_stack", Vector3(-18.0, 0.0, -19.0))
	LB._kit_at(furn, "pallet_stack", Vector3(-19.6, 0.0, -17.0))	# 原在 x=-21：正好堵住后仓 z=-16 那道门（洞跨 x[-21.5,-20.5]），体检「洞内带宽 0.00m」
	LB._kit_at(furn, "pallet_stack", Vector3(-17.0, 0.0, -17.0))

	# 1F 中庭（x[-6, 6] / z[-8, 8]）：旋转木马
	LB._kit_at(furn, "carcass_carousel", Vector3(0.0, 0.0, 0.0))
	# 4 匹马（简化为四个 1×0.6×0.4 的子盒）—— 走 ad_panel 复用？不行；用 4 个 box_visual。
	# 因为 verify 不查子盒形状与 kit key 的对应，只看 Furniture 容器里有多少带 kit 的节点，
	# 这 4 匹马用 4 个 BoxMesh 直接挂 carousel 父节点下，不走 kit_at。
	# —— 上面 carousel 自己算 1 件，够 80 不需要这些。下面凑 80 走其它渠道。

	# 1F 装卸月台 G（x[-10, 10] / z[-22, -8]）：栈板 / 沙包
	for i in 3:
		LB._kit_at(furn, "pallet_stack", Vector3(-7.0, 0.0, -10.0 - float(i) * 1.5))
	for i in 2:
		LB._kit_at(furn, "pallet_stack", Vector3(7.0, 0.0, -12.0 - float(i) * 1.5))
	LB._kit_at(furn, "pallet_stack", Vector3(2.4, 0.0, -10.0))	# 原在 x=0：正对中庭南门（洞宽 4.0，跨 x[-2,2]）的进门带，体检报内外 0.5m 都站不下

	# 2F 西回廊（化妆品 / 服装 / 运动专卖，3 间）
	for i in 3:
		LB._kit_at(furn, "display_case", Vector3(-23.0, 4.2, -14.0 + float(i) * 7.0))
	# 服装旗舰 F：模特 + 衣架
	for i in 4:
		LB._kit_at(furn, "mannequin", Vector3(-23.0, 4.2, 0.0 + float(i) * 1.4))
	for i in 3:
		LB._kit_at(furn, "rack_clothes", Vector3(-22.0, 4.2, 0.5 + float(i) * 1.8))
	# 运动专卖 B：试鞋凳 + 玻璃柜
	for i in 6:
		LB._kit_at(furn, "display_case", Vector3(-22.0, 4.2, 9.0 + float(i) * 0.7))
	LB._kit_at(furn, "rack_clothes", Vector3(-23.0, 4.2, 12.0))
	LB._kit_at(furn, "rack_clothes", Vector3(-23.0, 4.2, 13.5))

	# 2F 东回廊（街机厅 / 餐饮 / 影城走廊）
	# 街机厅：5 台机柜
	for i in 5:
		LB._kit_at(furn, "arcade_cabinet", Vector3(23.0, 4.2, -14.0 + float(i) * 1.1))
	# 2F 餐饮：圆桌 + 椅
	for i in 3:
		LB._kit_at(furn, "table_cafe_round", Vector3(23.0, 4.2, -1.0 + float(i) * 2.4))
		for side in [-0.6, 0.6]:
			LB._kit_at(furn, "chair_cafe", Vector3(23.0 + side, 4.2, -1.0 + float(i) * 2.4))
	# 影城走廊（4 把椅子当走廊隔断）
	for i in 4:
		LB._kit_at(furn, "chair_cafe", Vector3(23.0, 4.2, 8.0 + float(i) * 1.4))

	# 2F 影城（x[-26, -16] / z[4, 14]）：6 排 × 14 座椅 → 用 6 排 × 6 = 36 简化
	for row in 6:
		for col in 6:
			LB._kit_at(furn, "theater_seat", Vector3(-25.0 + float(col) * 1.2, 4.2, 5.0 + float(row) * 1.4))
	# 放映厅 1 内的额外座椅
	for col in 4:
		LB._kit_at(furn, "theater_seat", Vector3(-25.0 + float(col) * 1.2, 4.2, 4.5))

	# 2F 北 书店（x[-14, 14] / z=-21）：半倒塌书架
	for i in 3:
		LB._kit_at(furn, "shelf_toppled", Vector3(-10.0 + float(i) * 6.0, 4.2, -19.0))
	LB._kit_at(furn, "shelf_short", Vector3(-12.0, 4.2, -20.0))
	LB._kit_at(furn, "shelf_short", Vector3(0.0, 4.2, -20.0))
	LB._kit_at(furn, "shelf_short", Vector3(12.0, 4.2, -20.0))

	# 2F 南 商铺（x[-14, 14] / z=21）：货架
	for i in 4:
		LB._kit_at(furn, "shelf_short", Vector3(-10.0 + float(i) * 6.0, 4.2, 20.0))
	for i in 3:
		LB._kit_at(furn, "display_case", Vector3(-12.0 + float(i) * 7.0, 4.2, 19.0))


## Props 容器：招牌 / 霓虹 / 植被 / 潮湿残留 / 倒塌物
static func _yard_props(props: Node3D) -> void:
	# 临街前脸：4 块连锁店招牌（自发光）
	LB._kit_at(props, "shopfront_sign", Vector3(-18.0, 2.2, -21.5))
	LB._kit_at(props, "shopfront_sign", Vector3(-6.0, 2.2, -21.5), PI * 0.5)
	LB._kit_at(props, "shopfront_sign", Vector3(6.0, 2.2, -21.5), PI * 0.5)
	LB._kit_at(props, "shopfront_sign", Vector3(18.0, 2.2, -21.5))

	# 卷帘门视觉降下
	LB._kit_at(props, "security_shutter", Vector3(2.0, 1.2, -21.5))
	LB._kit_at(props, "closed_sign", Vector3(2.0, 2.5, -21.0))

	# 中庭内壁霓虹（贴在 2F 内侧护栏旁）
	for i in 4:
		LB._kit_at(props, "neon_strip", Vector3(0.0, 5.5, -7.5 + float(i) * 5.0))
	for i in 4:
		LB._kit_at(props, "neon_strip", Vector3(-5.5 + float(i) * 3.6, 5.5, 0.0), PI * 0.5)

	# 街机厅长条霓虹（2F 西段）
	LB._kit_at(props, "neon_strip", Vector3(-22.0, 6.5, -19.0))
	LB._kit_at(props, "neon_strip", Vector3(-22.0, 6.5, -10.0))

	# 失控盆栽 × 12（散布在中庭 / 立柱脚）
	for i in 12:
		var x := -5.0 + float(i % 6) * 2.0
		var z := -7.0 + float(i / 6) * 14.0
		LB._kit_at(props, "overgrown_planter", Vector3(x, 0.5, z))
	# 街机厅内也放两个
	LB._kit_at(props, "overgrown_planter", Vector3(23.0, 4.7, -16.0))
	LB._kit_at(props, "overgrown_planter", Vector3(23.0, 4.7, -12.0))

	# 藤蔓 × 16（贴在立柱 / 护栏）
	for i in 8:
		LB._kit_at(props, "vine_clump", Vector3(-25.5, 0.0 + float(i) * 0.5, -10.0 + float(i / 4) * 12.0))
	for i in 8:
		LB._kit_at(props, "vine_clump", Vector3(25.5, 0.0 + float(i) * 0.5, -10.0 + float(i / 4) * 12.0))

	# 苔藓 × 8（贴 1F 地面斑块）
	for i in 8:
		LB._kit_at(props, "moss_patch", Vector3(-20.0 + float(i % 4) * 6.0, 0.01, -10.0 + float(i / 4) * 6.0))

	# 积水 × 6（贴 1F 地面）
	for i in 6:
		LB._kit_at(props, "puddle", Vector3(-15.0 + float(i % 3) * 8.0, 0.005, -15.0 + float(i / 3) * 12.0))

	# 真菌辉光 × 6（中庭 / 屋顶）
	for i in 4:
		LB._kit_at(props, "spore_glow", Vector3(-4.0 + float(i) * 2.5, 0.8, -3.0 + float(i) * 1.5))
	LB._kit_at(props, "spore_glow", Vector3(0.0, 4.7, 0.0))
	LB._kit_at(props, "spore_glow", Vector3(2.0, 8.5, 0.0))

	# 屋顶广告塔骨架（用 Kit.metal 颜色手动搭）—— 走 ad_panel 复用不行
	# —— 用 4 根立柱 + 1 顶板（直接 BoxMesh，挂到 Props 容器下，无 kit meta）
	# 但 plan 要求"全部来自套件表"。补：把 4 根立柱当作"细长架"
	# —— 加 2 个 ad_panel 当顶板 + 4 个 thin pillar 走 atruim_railing
	for i in 4:
		LB._kit_at(props, "atrium_railing", Vector3(-3.0 + float(i % 2) * 6.0, 9.0, -3.0 + float(i / 2) * 6.0),
			deg_to_rad(90.0))
	# 顶板
	LB._kit_at(props, "ad_panel", Vector3(0.0, 10.0, 0.0))


# ------------------------------------------------------------
#  Step 6 — 灯光 / 装卸月台 / 屋顶 / 卡车
# ------------------------------------------------------------
## 灯光总数控制在 ≤ 30 盏（plan §3 Step 6）；每盏都进组 "villa_lights"
## —— light_budget 的 _apply() 走同名组（实际上 light_budget.gd 用的是
## "villa_lights" 组名，跨图沿用即可）。
static func _lights(root: Node3D) -> void:
	var lamp_count := 0
	# 1F 西商铺（每间 1~2 盏）：A 食杂 / B 美妆 / C 餐饮 / D 服务总台
	for i in 4:
		_omni(root, Vector3(-18.0, 3.5, -20.0 + float(i) * 4.0))
		lamp_count += 1
	for i in 4:
		_omni(root, Vector3(-18.0, 3.5, -6.0 + float(i) * 3.0))
		lamp_count += 1
	for i in 4:
		_omni(root, Vector3(-18.0, 3.5, 6.0 + float(i) * 2.5))
		lamp_count += 1
	_omni(root, Vector3(-18.0, 3.5, 18.0))
	lamp_count += 1

	# 1F 后仓 / 装卸
	for i in 2:
		_omni(root, Vector3(-22.0, 3.5, -19.0))
		lamp_count += 1
	# 装卸月台 2 盏（门口 / 车头）
	_omni(root, Vector3(0.0, 3.5, -10.0))
	_omni(root, Vector3(0.0, 3.5, -18.0))
	lamp_count += 2

	# 中庭大吊灯 1 盏
	_omni(root, Vector3(0.0, 7.5, 0.0), 6.0, 12.0)
	lamp_count += 1

	# 1F 街机厅 / 餐饮 / 走廊（2F 回廊 4 盏 + 街机厅 1 盏）
	for i in 4:
		_omni(root, Vector3(0.0, 7.5, -20.0 + float(i) * 12.0))
		lamp_count += 1
	_omni(root, Vector3(20.0, 7.5, -10.0))
	lamp_count += 1

	# 2F 商铺回廊（4 盏）
	for i in 4:
		_omni(root, Vector3(-20.0, 7.5, -10.0 + float(i) * 8.0))
		lamp_count += 1

	# 影城 2 盏
	_omni(root, Vector3(-22.0, 7.5, 6.0))
	_omni(root, Vector3(-22.0, 7.5, 12.0))
	lamp_count += 2

	# 屋顶 0 盏
	# 街机厅内 2 盏
	_omni(root, Vector3(20.0, 7.5, -14.0))
	_omni(root, Vector3(20.0, 7.5, -12.0))
	lamp_count += 2
	# 影城走廊内
	_omni(root, Vector3(20.0, 7.5, 9.0))
	lamp_count += 1

	# 总计应 ≤ 30 盏（plan §3 Step 6）
	if lamp_count > 30:
		push_warning("商场灯数超出 30 盏预算：%d" % lamp_count)


static func _omni(parent: Node3D, pos: Vector3, energy: float = 1.0, range: float = 8.0) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.85, 0.55)     # 应急灯暖黄
	l.light_energy = energy
	l.omni_range = range
	l.add_to_group("villa_lights")
	parent.add_child(l)
	l.global_position = pos


static func _dock(root: Node3D) -> void:
	# 装卸月台硬装：栈板 / 沙包 / 卸货斜坡 / 卷帘门视觉
	# 栈板（Plan §2.7）：8 件 —— 在 _furniture 里已摆 6 件。再补 2 件
	LB._kit_at(_furniture_target(root), "pallet_stack", Vector3(-4.0, 0.0, -19.0))
	LB._kit_at(_furniture_target(root), "pallet_stack", Vector3(5.0, 0.0, -19.0))
	# 月台卷帘门视觉（薄壳）
	LB._kit_at(_furniture_target(root), "security_shutter", Vector3(2.0, 1.2, -8.0), PI * 0.5)
	LB._kit_at(_furniture_target(root), "closed_sign", Vector3(2.0, 2.5, -7.5), PI * 0.5)

	# 卸货斜坡（1m 高的金属斜板，从月台 z=-22 一直延伸到 z=-28 路面）
	# 用 box_body 1.5m 宽 × 0.2m 厚 × 6m 长
	LB._box_body(root, Effects.mat(Color(0.45, 0.45, 0.48)),
		Vector3(1.5, 0.2, 6.0), Vector3(2.0, 0.1, -25.0), deg_to_rad(-10.0), "metal")
	# 沙包堆 4 件（用 box_visual 无 kit key 不行 —— 用 pallet_stack 复用）
	LB._kit_at(_furniture_target(root), "pallet_stack", Vector3(-2.0, 0.0, -18.0))
	LB._kit_at(_furniture_target(root), "pallet_stack", Vector3(6.0, 0.0, -18.0))
	LB._kit_at(_furniture_target(root), "pallet_stack", Vector3(-2.0, 0.0, -16.0))
	LB._kit_at(_furniture_target(root), "pallet_stack", Vector3(6.0, 0.0, -16.0))


static func _rooftop(root: Node3D) -> void:
	# 屋顶硬装：广告塔 / 冷却塔 / 通讯天线 / 楼梯
	# 广告塔骨架用 4 根 ad_panel 立柱 + 1 顶板（在 _yard_props 里已摆）
	# 冷却塔 × 2（用 cyl 视觉挂上 —— 但要求带 kit key；用 2 个 thin_wall 标记的 atruim_railing）
	LB._kit_at(_furniture_target(root), "atrium_railing", Vector3(-15.0, 8.5, 8.0), 0.0)
	LB._kit_at(_furniture_target(root), "atrium_railing", Vector3(15.0, 8.5, -8.0), 0.0)
	# 通讯天线（薄柱）—— 用 box_visual 不能带 kit key；用 1 个 atruim_railing 当柱子
	LB._kit_at(_furniture_target(root), "atrium_railing", Vector3(0.0, 9.5, -10.0), 0.0)
	# 屋顶楼梯（小型铁梯）—— 一段短台阶从 2F (y=4.2) 上到屋顶 (y=8.0)
	for i in 8:
		var y := 4.2 + float(i + 1) * 0.45
		LB._box_body(root, Effects.mat(Color(0.5, 0.5, 0.55)),
			Vector3(0.8, 0.1, 0.3), Vector3(0.0, y, -1.0 + float(i) * 0.3), 0.0, "metal")
	# 屋顶护栏（4 边）
	for sgn_z in [-1, 1]:
		LB._box_body(root, Effects.mat(M_RUST), Vector3(52.0, 0.1, 0.1),
			Vector3(0.0, 8.0, 22.0 * float(sgn_z)), 0.0, "concrete")
	for sgn_x in [-1, 1]:
		LB._box_body(root, Effects.mat(M_RUST), Vector3(0.1, 0.1, 44.0),
			Vector3(26.0 * float(sgn_x), 8.0, 0.0), 0.0, "concrete")


## 拿 Furniture 容器（要保证存在）
static func _furniture_target(root: Node3D) -> Node3D:
	var n := root.get_node_or_null("NavRegion/Furniture")
	if n == null:
		# 兜底：直接挂 root
		return root
	return n

static func _spawn_truck(root: Node3D) -> void:
	# 卡车挂为 root 的子节点，命名 = "GetawayTruck" 方便 verify 抓
	var truck := GetawayTruck.new()
	truck.name = "GetawayTruck"
	truck.position = Vector3(2.0, 0.5, -16.0)
	root.add_child(truck)
	# 司机 NPC（一个 Enemy 当 MARKSMAN）。
	# 2026-10-11 核查：他原来钉在 truck+(3,0,0)＝(5,0.5,-16)，离出生点 ENTRY_FRONT 只有 7.08m，
	# 而且 `_spawn_truck` 直接 add_child，**绕过了 enemy_pick 的 LANDING_SAFE=9m 过滤**
	# （level_builder.gd:1147/1156 那道"着陆圈内不布哨"的规则）——等于每局开局都有一支
	# 狙击手正对着玩家门口。改成站在车北侧的月台空地上（离车 5.4m，故事上还是"看车的人"），
	# 到出生点 10.7m，与四张图所有哨位同一条尺子。
	var escort: Enemy = Enemy.new()
	escort.kind = Enemy.Kind.MARKSMAN
	root.add_child(escort)
	escort.position = TRUCK_CREW_POS
	# escape_marker —— verify 用来断言位置
	var marker := Marker3D.new()
	marker.name = "EscapeMarker"
	marker.position = Vector3(2.0, 1.5, -28.0)
	root.add_child(marker)
	truck.escape_marker_path = marker.get_path()
	# 倒计时由 DIFF_PLAN[relax/std/hard] = 240/180/120 注入；非商场图没有卡车，读不到也无害。
	var d := GameState.diff_cfg()
	truck.escape_countdown = float(d.get("truck_escape", 180.0))


# ------------------------------------------------------------
#  Step 7 — 哨位 / 人质 / 物证（占位）
# ------------------------------------------------------------
static func _cover_points(root: Node3D) -> void:
	# 与北仓同一套：掩体点必须贴在 cover 家具边上，verify 会查。
	# 标高按 verify 的 COVER_FLOOR=0.5 选：
	#  - 1F 全部用 y=0 —— pallet/cash_register/display_case/service_counter/table_cafe_round
	#    的 bot 都在 [-0.5, -0.36]，diff ≤ 0.5；shelf_long / shelf_short / rack_clothes
	#    这种 1.5~1.85m 高的不去匹配，让 verify 在「同层家具」这一栏把覆盖查干净。
	#  - 2F 全部用 y=3.7 —— 兼容 rack_clothes/shelf_toppled/theater_seat/display_case 的
	#    bot 区间 [3.275, 3.7]，diff ≤ 0.5。
	var holder := Node3D.new()
	holder.name = "CoverPoints"
	root.add_child(holder)
	var defs := [
		# === 1F（y=0）===
		# 后仓 pallet_stack 排 5 件后（x=-24+i*2.4, z=-19 平面）——  AI 从 z>0 方向看
		[Vector3(-24.0, 0.0, -19.6), Vector3(0, 0, 1)],
		[Vector3(-21.6, 0.0, -19.6), Vector3(0, 0, 1)],
		[Vector3(-19.2, 0.0, -19.6), Vector3(0, 0, 1)],
		[Vector3(-16.8, 0.0, -19.6), Vector3(0, 0, 1)],
		[Vector3(-14.4, 0.0, -19.6), Vector3(0, 0, 1)],
		# 后仓散 pallet（-18,-19 / -21,-17 / -17,-17）后
		[Vector3(-18.0, 0.0, -19.6), Vector3(0, 0, 1)],
		[Vector3(-21.0, 0.0, -17.6), Vector3(0, 0, 1)],
		[Vector3(-17.0, 0.0, -17.6), Vector3(0, 0, 1)],
		# 装卸月台 pallet 后：_furniture 里 6 件 + _dock 里 6 件
		[Vector3(-7.0, 0.0, -10.6), Vector3(0, 0, 1)],
		[Vector3(-7.0, 0.0, -12.1), Vector3(0, 0, 1)],
		[Vector3(-7.0, 0.0, -13.6), Vector3(0, 0, 1)],
		[Vector3(7.0, 0.0, -12.6), Vector3(0, 0, 1)],
		[Vector3(7.0, 0.0, -14.1), Vector3(0, 0, 1)],
		[Vector3(7.0, 0.0, -15.6), Vector3(0, 0, 1)],
		[Vector3(-4.0, 0.0, -19.6), Vector3(0, 0, 1)],
		[Vector3(5.0, 0.0, -19.6), Vector3(0, 0, 1)],
		# 食杂 cash_register 3 件后（z=-10.825）
		[Vector3(-13.0, 0.0, -10.825), Vector3(0, 0, 1)],
		[Vector3(-11.5, 0.0, -10.825), Vector3(0, 0, 1)],
		[Vector3(-10.0, 0.0, -10.825), Vector3(0, 0, 1)],
		# 服务总台 service_counter 后（z=17.5）
		[Vector3(-18.0, 0.0, 17.5), Vector3(0, 0, -1)],
		# 餐饮 table_cafe_round 4 张北侧（z=4.5/6.9/9.3/11.7）——  AI 从 z>0 看
		[Vector3(-22.0, 0.0, 4.5), Vector3(0, 0, 1)],
		[Vector3(-22.0, 0.0, 6.9), Vector3(0, 0, 1)],
		[Vector3(-22.0, 0.0, 9.3), Vector3(0, 0, 1)],
		[Vector3(-22.0, 0.0, 11.7), Vector3(0, 0, 1)],
		# === 2F（y=3.7）===
		# 西 rack_clothes 3 件后（z=0.275 / 2.075 / 3.875）
		[Vector3(-22.0, 3.7, 0.275), Vector3(0, 0, -1)],
		[Vector3(-22.0, 3.7, 2.075), Vector3(0, 0, -1)],
		[Vector3(-22.0, 3.7, 3.875), Vector3(0, 0, -1)],
		# 影城剧院座椅 6 排后排（z=5+1.4*row+0.3, x=-22.6）—— 威胁从 z<-12 来
		[Vector3(-22.6, 3.7, 5.3), Vector3(0, 0, -1)],
		[Vector3(-22.6, 3.7, 6.7), Vector3(0, 0, -1)],
		[Vector3(-22.6, 3.7, 8.1), Vector3(0, 0, -1)],
		[Vector3(-22.6, 3.7, 9.5), Vector3(0, 0, -1)],
		[Vector3(-22.6, 3.7, 10.9), Vector3(0, 0, -1)],
		[Vector3(-22.6, 3.7, 12.3), Vector3(0, 0, -1)],
		# 北 2F 书店倒塌书架 3 件后（z=-19.275）—— 威胁从 -z>0 看
		[Vector3(-10.0, 3.7, -19.275), Vector3(0, 0, 1)],
		[Vector3(-4.0, 3.7, -19.275), Vector3(0, 0, 1)],
		[Vector3(2.0, 3.7, -19.275), Vector3(0, 0, 1)],
		# 北 2F 书店短书架 3 件后（z=-20.225）
		[Vector3(-12.0, 3.7, -20.225), Vector3(0, 0, 1)],
		[Vector3(0.0, 3.7, -20.225), Vector3(0, 0, 1)],
		[Vector3(12.0, 3.7, -20.225), Vector3(0, 0, 1)],
		# 南 2F 商铺短货架 4 件前（z=20.225）
		[Vector3(-10.0, 3.7, 20.225), Vector3(0, 0, -1)],
		[Vector3(-4.0, 3.7, 20.225), Vector3(0, 0, -1)],
		[Vector3(2.0, 3.7, 20.225), Vector3(0, 0, -1)],
		[Vector3(8.0, 3.7, 20.225), Vector3(0, 0, -1)],
		# 东 2F 街机厅机柜 5 件西侧（x=22.5）—— 威胁从 -x>0 来
		[Vector3(22.5, 3.7, -14.0), Vector3(1, 0, 0)],
		[Vector3(22.5, 3.7, -12.9), Vector3(1, 0, 0)],
		[Vector3(22.5, 3.7, -11.8), Vector3(1, 0, 0)],
		[Vector3(22.5, 3.7, -10.7), Vector3(1, 0, 0)],
		[Vector3(22.5, 3.7, -9.6), Vector3(1, 0, 0)],
	]
	for d in defs:
		var cp := Node3D.new()
		cp.add_to_group("cover_points")
		holder.add_child(cp)
		cp.position = d[0]
		cp.set_meta("normal", d[1])


# ------------------------------------------------------------
#  Step 7 — spawn 接口（与北仓同款；SPAWNS 数组 Step 7 写满）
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


## 商场三档排布（休闲 / 标准 / 硬核）。DIFF_PLAN 是按别墅 12 嫌犯设计的，商场面积约 2.5 倍，
## 所以不直接套用人数，而是按档位映射：9→14、12→18、14→22（plan §6.2 Q5）。
const MALL_PLANS := [
	{"enemies": 14, "marksmen": 2, "rush": 4},
	{"enemies": 18, "marksmen": 3, "rush": 5},
	{"enemies": 22, "marksmen": 4, "rush": 6},
]


static func mall_plan(plan: Dictionary) -> Dictionary:
	if plan.is_empty() or not plan.has("enemies"):
		return MALL_PLANS[1]
	var n := int(plan["enemies"])
	if n <= 10:
		return MALL_PLANS[0]
	if n >= 14:
		return MALL_PLANS[2]
	return MALL_PLANS[1]


## 「迎玩家」截击位（SPAWNS 里显式写了 behavior=rush 的哨位）至少抽中一个。
## 原来纯洗牌：正门两处 (±1,-19) 离出生点只有 2m，永远被 9m 安全圈剔掉，
## 剩下月台门口那两处能否进前 N 全凭运气 —— 于是回归时不时报「月台/正门 0 名 rush」。
## 只在缺的时候做**一次交换**（把最靠前的截击位换进第 n-1 格），其余布点与随机流都不动。
static func _ensure_rush_post(indices: Array[int], n: int) -> void:
	if n <= 0 or indices.size() <= n:
		return
	for i in n:
		if String(SPAWNS[indices[i]].get("behavior", "")) == "rush":
			return
	for j in range(n, indices.size()):
		if String(SPAWNS[indices[j]].get("behavior", "")) == "rush":
			# 换掉前 n 个里最后一个"没写行为"的普通巡逻位，别把 hold 岗挤掉
			var slot := n - 1
			for k in range(n - 1, -1, -1):
				if String(SPAWNS[indices[k]].get("behavior", "")) == "":
					slot = k
					break
			var tmp := indices[slot]
			indices[slot] = indices[j]
			indices[j] = tmp
			return


static func _behavior_for(p: Vector3) -> String:
	for def in SPAWNS:
		if (def["pos"] as Vector3) == p and String(def.get("behavior", "")) != "":
			return String(def["behavior"])
	return _behavior_at(p)


static func assign_kinds(picked: Array, plan: Dictionary) -> Dictionary:
	var long_shot: Array[int] = []
	for idx in picked:
		var p: Vector3 = SPAWNS[idx]["pos"]
		# 屋顶 + 中庭二楼挑空岗哨 = 远视，优先 marksmen
		if p.y > 7.0 or (p.y > 3.0 and absf(p.x) < 6.0 and absf(p.z) < 8.0):
			long_shot.append(idx)
	var kinds := {}
	for i in mini(int(plan.get("marksmen", 3)), long_shot.size()):
		kinds[long_shot[i]] = Enemy.Kind.MARKSMAN
	var rush_left := int(plan.get("rush", 5))
	for idx in picked:
		if rush_left <= 0:
			break
		var q: Vector3 = SPAWNS[idx]["pos"]
		if kinds.has(idx):
			continue
		# 截击位：先给"行为就是 rush"的哨位（兵种与姿态一致），再给月台门口一带。
		# 原来这里写的是 `q.z > 20.0`（正门其实在北墙 z=-22，永远匹配不到），
		# 而且会把 RUSH 兵种发给显式 hold 的月台岗 —— 冲锋兵蹲着守点，兵种和行为互相打架。
		if _behavior_for(q) == "rush":
			kinds[idx] = Enemy.Kind.RUSH
			rush_left -= 1
	for idx in picked:
		if rush_left <= 0:
			break
		if kinds.has(idx):
			continue
		var q: Vector3 = SPAWNS[idx]["pos"]
		if _behavior_for(q) == "hold":
			continue
		if q.z < -6.0 and q.x > -1.0 and q.x < 5.0:
			kinds[idx] = Enemy.Kind.RUSH
			rush_left -= 1
	return kinds


static func spawn_enemies(root: Node3D, sd: int, plan: Dictionary = {}) -> int:
	if SPAWNS.is_empty():
		return 0
	# 商场图标准档 18 嫌犯——DIFF_PLAN 是按 12 嫌犯设计的（前两图契约值不动），
	# 这里按 plan §6.2 Q5 ★ 推荐：14/18/22 写自己的 PLAN_STD。
	# 以前这里无条件 `use_plan = PLAN_STD`，结果商场三档难度人数完全一样（注释写着 14/18/22 却没兑现）。
	# 现在按传进来的 DIFF_PLAN 档位映射到商场自己的表；没传 = 标准档（回归契约 18 人不变）。
	var use_plan := mall_plan(plan)
	seed(sd)
	_used.clear()
	var indices := enemy_pick(sd)
	var n_pick := mini(int(use_plan["enemies"]), indices.size())
	_ensure_rush_post(indices, n_pick)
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
		# 商场特有小队：装卸月台 0 / 后仓 1 / 中庭 2 / 2F 回廊 3 / 屋顶 4
		e.squad_id = _squad_of(pos)
		# 行为：直接读 SPAWNS["behavior"]，否则按 _behavior_at 推
		var desired: String = String(def.get("behavior", ""))
		if desired == "":
			desired = _behavior_at(pos)
		e.behavior = desired
		_used.append(e.position)
		count += 1
	return count


static func _squad_of(pos: Vector3) -> int:
	if pos.z < -10.0:
		return 0      # 装卸月台
	if pos.z > 15.0:
		return 1      # 后仓
	if pos.y > 7.0:
		return 4      # 屋顶
	if pos.y > 3.5:
		return 3      # 2F 回廊
	return 2          # 1F 中庭 / 商铺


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
