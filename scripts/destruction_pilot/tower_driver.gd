extends Node3D

## v4 阶段六：整体结构塔（data/tower_intact.json）+ 碎片级渐进压碎。
##
## 用户反馈靶子：阶段五的塔「每层一个独立盒子」——①生成按层
## 切分、层缝对齐成立面盒带；②触地按 story 整层转换成单层块
## 体。本轮两处都换：
## - 生成（tools/gen_tower_intact.py）：外墙整面全高 Voronoi
##   （墙垛整高、碎片自由跨层、楼层线无贯穿对齐缝）、柱为跨
##   ~2 层错茬长件、板仍逐层（内部）、首层与全楼连续生成。
##   结构图 = 碎片节点 + 几何邻接键（collapse/bond_graph.gd）；
##   story 只作 load_monitor 记账，不对应任何刚体划分。
## - 表示：连通结构自始至终是一个运动学体（枢轴 + 逐碎片代
##   理碰撞），不存在逐层/逐段 detach。触地是碎片级事件：
##   · 按碎片接触角 θ_c 预排序分桶，每 tick 只评估近地带；
##   · 触地瞬间用运动学预判算该片局部冲击强度（最低角点下
##     坠速度，判定源纪律同阶段四：不用接触采样）；
##   · 超压碎阈值 → 脱离为 debris（速度继承），键邻居需求比
##     够高时 2~5 片小簇连带（bond_graph）；
##   · 未超限 → 接地（留在连通体内构成接触层），持续受压
##     累积覆压需求，超强度再压碎；接地片的刚体穿地由 δ 沉
##     降补偿吸收（整栋位姿竖直偏移 = 接地集最大需求），被
##     δ 上限逼出的片按覆压/磨碎离开（低速并入接地累积体、
##     高速压碎）——穿地深度由「下一 tick 预测高度 ≤ 容差
##     即提前转换」构造性保证，并逐 tick 实测审计；
##   · 根部撕裂：根区碎片（首层、铰线落侧）按各自的种子阈
##     值在监视 cut-1 比值爬升途中逐片撕脱（参差断口）。
## - 空中截面失效（阶段五监视/规则/参数口径不变）执行改锯
##   齿断口：断口 ±1 层带内碎片按与断口距离 + 键强逐片判定
##   归属（固定种子），上下各成一个逐碎片形状大件（body_
##   manager.spawn_piece），不是楼层盒。大件落地走同一套
##   碎片级压碎 + damage_gradient 碎裂带（只用带/额外批，
##   裂分臂禁用——不许裂成楼层盒）。
## - 求解器、load_monitor、failure_rules、基线参数口径全部
##   沿用阶段五（collapse_params.json + profiles 不动）；新
##   机制参数（crush/*）只写在本楼 JSON 的 collapse 段。

const FrameSolver = preload("res://scripts/destruction_pilot/frame_solver.gd")
const StructureGraph = preload("res://scripts/destruction_pilot/collapse/structure_graph.gd")
const LoadMonitor = preload("res://scripts/destruction_pilot/collapse/load_monitor.gd")
const FailureRules = preload("res://scripts/destruction_pilot/collapse/failure_rules.gd")
const DamageGradient = preload("res://scripts/destruction_pilot/collapse/damage_gradient.gd")
const BodyManager = preload("res://scripts/destruction_pilot/collapse/body_manager.gd")
const PenAudit = preload("res://scripts/destruction_pilot/collapse/penetration_audit.gd")
const CollapseBody = preload("res://scripts/destruction_pilot/collapse/collapse_body.gd")
const BondGraph = preload("res://scripts/destruction_pilot/collapse/bond_graph.gd")
const DustFx = preload("res://scripts/destruction_pilot/collapse/dust_fx.gd")

const T_BLAST := 240
const T_CREEP := 360
const CREEP_TICKS := 100
const T_END := 1800

const BLAST_POS := Vector3(-1.5, 1.2, 2.9)
const BLAST_R := 3.0
const THETA0 := 0.021

## 运行配置（阶段七矩阵/连锁扩展；a/b 与阶段六逐字同口径）。
## blast=爆心（本塔局部系）、kill_r/kill_floor=柱毁伤半径与层、
## kill_lines=显式柱线清单（[x,z]，优先于半径）、walls=爆破选
## 片的墙单元、dir=爆破冲量主方向。
const RUN_CFG := {
	"a": {"blast": Vector3(-1.5, 1.2, 2.9), "kill_r": 2.2, "kill_floor": 0,
		"walls": ["wall_front_0", "wall_left_0"],
		"dir": Vector3(0.25, 0, -0.45)},
	"b": {"blast": Vector3(-1.5, 1.2, 2.9), "kill_r": 1.35, "kill_floor": 0,
		"walls": ["wall_front_0", "wall_left_0"],
		"dir": Vector3(0.25, 0, -0.45)},
	"t1": {"blast": Vector3(-1.5, 1.2, 2.9), "kill_r": 2.2, "kill_floor": 0,
		"walls": ["wall_front_0", "wall_left_0"],
		"dir": Vector3(0.25, 0, -0.45)},
	"t2": {"blast": Vector3(1.5, 1.2, -2.9), "kill_r": 2.2, "kill_floor": 0,
		"walls": ["wall_back_0", "wall_right_0"],
		"dir": Vector3(-0.25, 0, 0.45)},
	"t3": {"blast": Vector3(0, 1.2, 2.9), "kill_r": 2.2, "kill_floor": 0,
		"walls": ["wall_front_0"], "dir": Vector3(0, 0, -0.5),
		"kill_lines": [[-2.7, 2.7], [2.7, 2.7]]},
	"t4": {"blast": Vector3(-1.5, 13.5, 2.9), "kill_r": 2.2, "kill_floor": 4,
		"walls": ["wall_front_4", "wall_left_4"],
		"dir": Vector3(0.25, 0, -0.45)},
	"c1": {"blast": Vector3(-1.5, 1.2, 2.9), "kill_r": 2.2, "kill_floor": 0,
		"walls": ["wall_front_0", "wall_left_0"],
		"dir": Vector3(0.25, 0, -0.45)},
	# 游戏化测试一（拆迁档）：定向拆除，无爆破。目标倒向 =
	# 朝角柱 (-2.7,+2.7) 的对角线方向 (-1,+1)/√2。拆除序列由
	# 求解器铰边几何反推：铰边是倒向对侧（+x/-z 侧）的支撑边，
	# 塔绕它翻向目标侧——要让铰边落在对侧，就先抽掉目标侧的
	# 支撑：按各柱到目标方向的投影从大到小移除基座柱（角柱
	# (-2.7,2.7) 投影最大先拆，再两根邻边中柱 (0,2.7) 与
	# (-2.7,0)，投影并列、按 x 优先）。移除 = kill_segment
	# 落账 + 碎片无冲量脱离（同 solver_fail 路径），间隔 24
	# tick（0.4s）模拟时序起爆。判定仍由 lean_decision 给出，
	# 本档不含任何新的结构判断分支。
	"demo": {"demolition": {
		"target_dir": [-1.0, 1.0],
		"columns": ["-2.7,2.7", "0,2.7", "-2.7,0"],
		"floor": 0, "first_tick": 240, "interval_ticks": 24}},
}

## 连锁场景装配用导出配置（协调器在 add_child 前设置，优先于
## 命令行参数；单塔运行全部留空 → 行为与阶段六一致）。
@export var cfg_run := ""
@export var cfg_profile := ""
@export var cfg_role := ""          # ""=单塔 / "striker" / "passive"
@export var cfg_shared_world := false
@export var cfg_t_end := 0
@export var cfg_building := ""      # 建筑 JSON 名（不含 .json）
## R19 移植试点适配（游戏仓）：true 时不走内置 T_BLAST 自爆，
## 改订阅 EventBus.explosion 作为损伤入口（正式集成点）。
@export var cfg_use_eventbus := false

var _tick := 0
var _done := false
var _rng := RandomNumberGenerator.new()
var _cam: Camera3D
var _flash: OmniLight3D
var _flash_t := 0.0
var _shake := 0.0

var _run := "a"
var _profile := ""
var _building := "tower_coarse"  # 标准版缺省（粗粒度，2026-11-05 定版 docs §6.8）；building= 可显式覆盖
var _building_meta: Dictionary = {}
var _cam_mode := "wide"
var _m2_arg := ""        # 第十四轮 CLI 覆盖：merge2=on/off
var _m2_tier_arg := ""   # merge2tier=near/far
var _m2_focus_arg := ""  # merge2focus=camera（关注点=相机位）
var _dust_arg := ""        # 第十七轮 CLI 覆盖：dust=on/off（A/B 成本对照）
var _weldbudget_arg := ""  # 第十七轮 CLI 覆盖：weldbudget=N（焊接分帧摊销）
var _dustfx: DustFx = null # 表现层尘土（只消费事件、不回写物理）
var _role := ""
var _shared_world := false
var _t_end := T_END
var _creep_start := T_CREEP
var _params: Dictionary = {}
var _crush: Dictionary = {}

var _solver: RefCounted
var _graph: CollapseStructureGraph
var _monitor: CollapseLoadMonitor
var _rules: CollapseFailureRules
var _gradient: CollapseDamageGradient
var _manager: CollapseBodyManager
var _bonds: CollapseBondGraph

var _frags := {}
var _frag_order: Array = []
var _released_by_cause := {}
var _early_released := {}

var _pivot_node: Node3D
var _proxy: AnimatableBody3D
var _proxy_shapes := {}
var _grace := {}            # body -> 到期 tick（对代理体的碰撞例外）

var _decision := {}
var _mode := "idle"
var _collapse_kind := ""		# "" / "topple"（带铰边） / "pancake"（无铰边坐塌）

# ---------- 原地坐塌（第十三轮新增执行路径） ----------
#
# 触发：求解器判 TOPPLE 但判定里没有铰边（lean_decision 的
# 「no hinge edge separates COM and damage」/支撑凸包退化）
# ——支撑体系含中心线被打穿，不存在可绕之铰边，物理结局
# 不是定向倾倒而是整栋竖直坐塌。前十二轮执行层只有带铰边
# 的倾倒路径，此判定只记账不执行（第十二轮 b4/b6 判倒未倒）。
# 执行复用既有机制、不另起平行系统：沉降走枢轴的竖直通道
# （_pivot_xform 的 origin.y = δ − sink，与 δ 沉降补偿同一
# 出口），碎片到达地面压碎带后的判定/转换全走 _contact_
# step 的逐片压碎 machinery（同一 crush_thr 材料表、同一
# 簇连带门控）；与翻倒路径的差别只在轨迹（纯竖直加速沉
# 降、无转动）与接触结局（沉降体没有可依托的静止接触层，
# 未达压碎阈值的片按 pancake_stack 以沉降速度脱离为
# debris、在地面自行堆积，不进 grounded 驻留态）。
const PANCAKE_ACCEL := 5.9		# 净沉降加速度 m/s²（g 扣除压碎阻力份额）
const PANCAKE_VMAX := 12.0		# 沉降速度封顶 m/s
const PANCAKE_LEAD_M := 1.2		# 压碎带评估提前量 m（最低角点入带高度）
var _sink := 0.0				# 当前沉降深度（枢轴竖直下移量）
var _sink_vel := 0.0
var _pancake_watch: Array = []	# [最低角点静止高度, fid] 升序
var _pancake_ptr := 0
var _pancake_h := 0.0			# 建筑全高（沉降行程上限）
var _theta := 0.0
var _theta_prev := 0.0
var _omega := 0.0
var _k_fall := 0.0
var _axis := Vector3.RIGHT
var _hinge_pt := Vector3.ZERO
var _lean_n := Vector2.ZERO
var _lean_dir3 := Vector3.ZERO
var _delta := 0.0           # δ 沉降补偿（当前）
var _delta_prev := 0.0
var _delta_vel := 0.0
var _delta_max := 0.0

var _comp := {}
var _failed_cuts := {}
var _events: Array = []
var _ratio_trace: Array = []
var _ratio_peak := 0.0
var _ratio_peak_cut := -1
var _ratio_peak_theta := 0.0
var _ratio_low := 0.0

var _watch := {}            # fid -> true（近地带评估集）
var _watch_sorted: Array = []   # [theta_c, fid] 升序
var _watch_ptr := 0
var _grounded := {}         # fid -> true（已接地、留在连通体）
var _watch_max := 0
var _eval_total := 0
var _contact_us := 0
var _grounded_peak := 0
var _grounded_events := 0
var _merges := 0
var _kin_pen_max := 0.0
var _first_contact_tick := -1
var _in_structure_at_first_contact := {}
var _fall_end_tick := -1
var _k_mass_mark := 0.0

var _pieces := {}
var _landed_main: CollapseBody = null
var _release_h := {}
var _band_audit: Array = []
var _break_shed_audit: Array = []
var _tear_audit: Array = []

var _solver_fail_events: Array = []
var _demo_removed := 0
var _com0 := Vector3.ZERO
var _active_peak := 0
var _script_us: Array = []
var _refreeze_passes := 0
var _pen_audit := {}

var _mat_infill: Array = []
var _mat_frame: Array = []
var _mat_inner: StandardMaterial3D
var _mat_glass: StandardMaterial3D
var _mat_column: StandardMaterial3D

func _mat(color: Color, rough := 0.92) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

# ---------- 参数（数据化合并，口径同阶段五） ----------

static func _deep_merge(base: Dictionary, over: Dictionary) -> Dictionary:
	var out := base.duplicate()
	for k in over.keys():
		if k == "_doc":
			continue
		if out.get(k) is Dictionary and over[k] is Dictionary:
			out[k] = _deep_merge(out[k], over[k])
		else:
			out[k] = over[k]
	return out

func _load_params(structure: Dictionary) -> void:
	var f := FileAccess.open("res://scripts/destruction_pilot/data/collapse_params.json", FileAccess.READ)
	var p: Dictionary = JSON.parse_string(f.get_as_text())
	if structure.has("collapse"):
		p = _deep_merge(p, structure["collapse"])
	# 默认 profile（纯数据驱动）：显式 profile=/cfg_profile 已写入
	# _profile 时优先；为空才读合并后参数的 default_profile 字段
	#（collapse_params.json 全局段设定、建筑 collapse 段可覆盖）。
	# 字段缺失或为空 → 不合并任何 profile（旧行为）。
	if _profile == "":
		_profile = String(p.get("default_profile", ""))
	if _profile != "":
		var pf := FileAccess.open("res://scripts/destruction_pilot/data/profiles/%s.json" % _profile,
			FileAccess.READ)
		if pf == null:
			print("TOWER5CHECK FATAL profile not found: ", _profile)
		else:
			var prof: Dictionary = JSON.parse_string(pf.get_as_text())
			p = _deep_merge(p, prof)
	_params = p
	_crush = _params.get("crush", {})
	var imp: Dictionary = _params.get("impact", {})
	print("TOWER5CHECK run=", _run, " profile=",
		_profile if _profile != "" else "(none)",
		" section_capacity_factor=", _params.get("section_capacity_factor"),
		" pred_med_mps=", imp.get("pred_med_mps"),
		" pred_strong_mps=", imp.get("pred_strong_mps"),
		" effective_params=", JSON.stringify(_params))

## 第十四轮 merge2 CLI 覆盖：只翻 perf.merge2 的 enabled/tier
## 字段（参数本体在各建筑 JSON 的 perf.merge2 数据段），在
## body_manager.setup 之前注入 _params。
func _apply_merge2_cli() -> void:
	if _m2_arg == "" and _m2_tier_arg == "" and _weldbudget_arg == "":
		return
	if not _params.has("perf"):
		_params["perf"] = {"enabled": true}
	var perf: Dictionary = _params["perf"]
	if not perf.has("merge2"):
		perf["merge2"] = {}
	var m2: Dictionary = perf["merge2"]
	if _m2_arg != "":
		m2["enabled"] = _m2_arg == "on"
	if _m2_tier_arg != "":
		m2["tier"] = _m2_tier_arg
	if _weldbudget_arg != "":
		m2["weld_budget_per_tick"] = int(_weldbudget_arg)
	print("MERGE2 cli override enabled=", m2.get("enabled", false),
		" tier=", m2.get("tier", "far"), " focus=", _m2_focus_arg,
		" weld_budget_per_tick=", m2.get("weld_budget_per_tick", 0))

## 第十七轮：尘土表现层装配（参数段 dust，缺省开；dust=off
## CLI 覆盖关）。模块只消费事件、零物理回写；关时 _dustfx
## 为 null、全部钩子短路，行为与第十六轮逐字一致（旧 _fx
## 的简易喷尘在模块关时保留原样）。
func _setup_dust() -> void:
	var cfg: Dictionary = _params.get("dust", {})
	if _dust_arg != "":
		cfg = cfg.duplicate()
		cfg["enabled"] = _dust_arg == "on"
	if not bool(cfg.get("enabled", false)):
		print("DUST17 disabled")
		return
	_dustfx = DustFx.new()
	add_child(_dustfx)
	_dustfx.setup(cfg)

func _ready() -> void:
	_rng.seed = 20261112
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", false, 1)
		if kv.size() == 2:
			match kv[0]:
				"run":
					_run = kv[1]
				"profile":
					_profile = kv[1]
				"building":
					_building = kv[1]
				"cam":
					_cam_mode = kv[1]
				"merge2":
					_m2_arg = kv[1]
				"merge2tier":
					_m2_tier_arg = kv[1]
				"merge2focus":
					_m2_focus_arg = kv[1]
				"dust":
					_dust_arg = kv[1]
				"weldbudget":
					_weldbudget_arg = kv[1]
	if cfg_run != "":
		_run = cfg_run
	if cfg_profile != "":
		_profile = cfg_profile
	if cfg_building != "":
		_building = cfg_building
	_role = cfg_role
	_shared_world = cfg_shared_world
	if cfg_t_end > 0:
		_t_end = cfg_t_end
	for i in 6:
		var f := 0.97 + 0.06 * float(i) / 5.0
		_mat_infill.append(_mat(Color(0.76 * f, 0.72 * f, 0.66 * f)))
		_mat_frame.append(_mat(Color(0.80 * f, 0.79 * f, 0.76 * f)))
	_mat_inner = _mat(Color(0.60, 0.59, 0.56))
	_mat_glass = _mat(Color(0.6, 0.83, 0.95, 0.5), 0.15)
	_mat_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_column = _mat(Color(0.62, 0.63, 0.66))
	var sf := FileAccess.open("res://scripts/destruction_pilot/data/%s.json" % _building,
		FileAccess.READ)
	if sf == null:
		print("TOWER5CHECK FATAL building not found: ", _building)
		return
	var structure: Dictionary = JSON.parse_string(sf.get_as_text())
	_building_meta = structure.get("meta", {})
	var mf := FileAccess.open("res://scripts/destruction_pilot/data/materials.json", FileAccess.READ)
	var materials: Dictionary = JSON.parse_string(mf.get_as_text())
	_load_params(structure)
	_apply_merge2_cli()
	_setup_dust()
	_setup_world()
	_build(structure)
	# 初始整体质心（拆迁档终局位移方向的基准，静止位形质量加权）
	var m0 := 0.0
	for fid0 in _frag_order:
		var r0: Dictionary = _frags[fid0]
		_com0 += (r0["rest_pos"] as Vector3) * float(r0["mass"])
		m0 += float(r0["mass"])
	_com0 /= maxf(m0, 0.001)
	_graph = StructureGraph.new()
	_graph.setup(structure, materials)
	_monitor = LoadMonitor.new()
	_monitor.setup(_graph, _params)
	_rules = FailureRules.new()
	_rules.setup(_params)
	_gradient = DamageGradient.new()
	_gradient.setup(_params)
	_bonds = BondGraph.new()
	_bonds.setup(structure)
	_manager = BodyManager.new()
	add_child(_manager)
	_manager.setup(self, _frags, _graph, _params, _rng)
	_setup_proxy()
	_comp = {"lo": 0, "hi": _graph.stories_count - 1}
	_solver = FrameSolver.new()
	_solver.setup(structure, materials)
	print("TOWER5CHECK frags=", _frag_order.size(),
		" units=", _graph.units.size(), " bonds=", _bonds.bond_count,
		" solver_recomputes=", _solver.recompute_count)
	_print_ground_table("initial")
	_apply_camera(0)
	if _m2_focus_arg == "camera" and _cam != null:
		_manager.set_merge_focus(_cam.global_position)
		print("MERGE2 focus=camera at ", _cam.global_position)
	if cfg_use_eventbus:
		EventBus.explosion.connect(_on_eventbus_explosion)
		print("PILOT driver subscribed to EventBus.explosion")

func is_done() -> bool:
	return _done

func get_tick() -> int:
	return _tick

func get_stats() -> Dictionary:
	var s := _script_us.duplicate()
	s.sort()
	var avg := 0.0
	if not s.is_empty():
		var tot := 0
		for v in s:
			tot += int(v)
		avg = float(tot) / s.size()
	var p95 := 0
	if not s.is_empty():
		p95 = int(s[mini(int(s.size() * 0.95), s.size() - 1)])
	return {"ticks": _tick, "script_avg_us": avg, "script_p95_us": p95,
		"active_peak": _active_peak,
		"perf": _manager.perf_snapshot() if _manager else {},
		"solver_recomputes": _solver.recompute_count if _solver else 0,
		"solver_us_total": _solver.recompute_us if _solver else 0,
		"monitor_evals": _monitor.eval_count if _monitor else 0,
		"monitor_us_total": _monitor.eval_total_us if _monitor else 0,
		"monitor_us_max": _monitor.eval_max_us if _monitor else 0,
		"contact_evals": _eval_total, "contact_us_total": _contact_us,
		"watch_max": _watch_max, "grounded_peak": _grounded_peak,
		"grounded_events": _grounded_events,
		"merges": _merges, "kin_pen_max_m": _kin_pen_max,
		"delta_max_m": _delta_max,
		"released_by_cause": _released_by_cause,
		"decision": _decision, "events": _events.size(),
		"ratio_peak": _ratio_peak, "ratio_peak_cut": _ratio_peak_cut,
		"pen_audit": _pen_audit,
		"theta_final_deg": rad_to_deg(_theta)}

func _print_ground_table(tag: String) -> void:
	var parts: Array = []
	for row in _solver.ground_table():
		parts.append("%s%s:%.2f" % [String(row["line"]),
			"" if bool(row["alive"]) else "(dead)", float(row["ratio"])])
	print("TOWER5CHECK stress[", tag, "] max=", snappedf(_solver.max_ratio(), 0.001),
		" ", " ".join(parts))

# ---------- 世界（同前几轮） ----------

func _setup_world() -> void:
	if _shared_world:
		# 连锁场景：阳光/环境/地面/机位由协调器统一提供，本实
		# 例只留爆破闪光与结构枢轴（坐标均为本塔局部系）。
		_flash = OmniLight3D.new()
		_flash.light_color = Color(1.0, 0.72, 0.4)
		_flash.omni_range = 20.0
		_flash.light_energy = 0.0
		add_child(_flash)
		_pivot_node = Node3D.new()
		_pivot_node.name = "StructurePivot"
		add_child(_pivot_node)
		return
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -32, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.75, 0.95)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.9, 1.0)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	add_child(we)
	_cam = Camera3D.new()
	_cam.fov = 55.0
	add_child(_cam)
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.72, 0.4)
	_flash.omni_range = 20.0
	_flash.light_energy = 0.0
	add_child(_flash)
	# 地面碰撞体厚 6m（顶面仍 y=0）：阶段七 T3 实测 1m 薄板会被
	# 重残体（223t）锤击下的轻接地累积体（9.8t）挤穿（整机掉穿
	# 至 y=-729）——世界构造鲁棒性修正，非倒塌模型阈值；视觉
	# 顶面与阶段六一致（板边在 ±100m 外、镜头内不可见）。
	_static_box(Vector3(200, 6, 200), Vector3(0, -3.0, 0), _mat(Color(0.36, 0.5, 0.3)), true)
	_static_box(Vector3(7.8, 0.1, 7.8), Vector3(0, -0.05, 0), _mat(Color(0.66, 0.63, 0.58)), true)
	var l := Label3D.new()
	l.text = "INTACT TOWER 8F - FRAGMENT CRUSH %s" % _run.to_upper()
	l.font_size = 96
	l.pixel_size = 0.007
	l.modulate = Color(0.1, 0.1, 0.25)
	l.outline_size = 12
	l.outline_modulate = Color(1, 1, 1, 0.85)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = Vector3(0, 25.0, 0)
	add_child(l)
	_pivot_node = Node3D.new()
	_pivot_node.name = "StructurePivot"
	add_child(_pivot_node)

func _static_box(size: Vector3, pos: Vector3, mat: Material, collide: bool) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = mat
	mi.mesh = box
	body.add_child(mi)
	if collide:
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
	body.position = pos
	add_child(body)

# ---------- 建楼：碎片网格挂枢轴 + 逐碎片代理碰撞 ----------

func _setup_proxy() -> void:
	_proxy = AnimatableBody3D.new()
	_proxy.name = "StructureProxy"
	_proxy.collision_layer = 1
	_proxy.collision_mask = 0
	_proxy.sync_to_physics = false
	_pivot_node.add_child(_proxy)
	for fid in _frag_order:
		var rec: Dictionary = _frags[fid]
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		var mn := Vector3(1e9, 1e9, 1e9)
		var mx := Vector3(-1e9, -1e9, -1e9)
		for cr in rec["corners_rel"]:
			mn = mn.min(cr as Vector3)
			mx = mx.max(cr as Vector3)
		bs.size = mx - mn
		col.shape = bs
		col.position = (rec["rest_pos"] as Vector3) + (mn + mx) * 0.5
		_proxy.add_child(col)
		_proxy_shapes[fid] = col

func _proxy_remove(fid: int) -> void:
	if _proxy_shapes.has(fid):
		(_proxy_shapes[fid] as Node).queue_free()
		_proxy_shapes.erase(fid)

func _proxy_clear() -> void:
	for fid in _proxy_shapes.keys():
		(_proxy_shapes[fid] as Node).queue_free()
	_proxy_shapes.clear()

func _add_grace(body: PhysicsBody3D, ticks: int) -> void:
	if _proxy == null or not is_instance_valid(_proxy):
		return
	body.add_collision_exception_with(_proxy)
	_grace[body] = _tick + ticks

func _tick_grace() -> void:
	var expired: Array = []
	for b in _grace.keys():
		if _tick >= int(_grace[b]):
			expired.append(b)
	for b in expired:
		_grace.erase(b)
		if is_instance_valid(b) and _proxy != null and is_instance_valid(_proxy):
			(b as PhysicsBody3D).remove_collision_exception_with(_proxy)

func _build(data: Dictionary) -> void:
	var walls: Dictionary = data["walls"]
	var meta: Dictionary = data["meta"]
	var thick := float(meta["wall_thickness"])
	var gthick := float(meta["glass_thickness"])
	var slab_t := float(meta["slab_thickness"])
	var unit_story := {}
	for u in data["units"]:
		unit_story[String(u["unit_id"])] = int(u["story"])
	for fd in data["fragments"]:
		var kind: String = fd["kind"]
		var mesh: Mesh
		var cpts := PackedVector3Array()
		var box_size := Vector3.ZERO
		if kind == "wall" or kind == "glass":
			var wall: String = fd["wall"]
			var wd: Dictionary = walls[wall]
			var u_axis := Vector3(wd["u_axis"][0], wd["u_axis"][1], wd["u_axis"][2])
			var normal := Vector3(wd["normal"][0], wd["normal"][1], wd["normal"][2])
			var pts: Array = []
			for p in fd["poly"]:
				pts.append(Vector2(p[0], p[1]))
			if u_axis.cross(Vector3.UP).dot(normal) < 0.0:
				pts.reverse()
			var g := _fragment_geometry(pts, u_axis, normal,
				gthick if kind == "glass" else thick, kind == "glass",
				float(fd["shade"]))
			mesh = g[0]
			cpts = g[1]
		elif kind == "slab":
			var pts2: Array = []
			for p in fd["poly"]:
				pts2.append(Vector2(p[0], p[1]))
			var g2 := _slab_geometry(pts2, float(fd["shade"]), slab_t)
			mesh = g2[0]
			cpts = g2[1]
		else:
			box_size = Vector3(fd["size"][0], fd["size"][1], fd["size"][2])
			var bm := BoxMesh.new()
			bm.size = box_size
			bm.material = _mat_column
			mesh = bm
		var rest_pos := Vector3(fd["rest_pos"][0], fd["rest_pos"][1], fd["rest_pos"][2])
		var corners_rel: Array = []
		for cp in fd["aabb_rel"]:
			corners_rel.append(Vector3(cp[0], cp[1], cp[2]))
		var rec := {"data": fd, "mesh": mesh, "cpts": cpts, "box_size": box_size,
			"rest_pos": rest_pos, "corners_rel": corners_rel,
			"unit_id": String(fd["unit_id"]),
			"story": unit_story[String(fd["unit_id"])],
			"kind": kind, "wall": String(fd.get("wall", "")),
			"floor": int(fd["floor"]),
			"mass": float(fd["mass"]), "state": "structure",
			"visual": null, "carrier": null,
			"grounded": false, "ob_demand": 0.0, "ob_strength": 1.0,
			"crush_thr": 99.0, "tear_thr": 2.0, "root_zone": false,
			"theta_c": 99.0, "hinge_corners": []}
		_frags[int(fd["id"])] = rec
		_frag_order.append(int(fd["id"]))
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = rest_pos
		_pivot_node.add_child(mi)
		rec["visual"] = mi

func _add_tri(v: PackedVector3Array, n: PackedVector3Array,
		a: Vector3, b: Vector3, c: Vector3) -> void:
	var nrm := (b - a).cross(c - a)
	if nrm.length() < 1e-9:
		return
	nrm = nrm.normalized()
	v.append(a); v.append(b); v.append(c)
	n.append(nrm); n.append(nrm); n.append(nrm)

func _shade_idx(shade: float) -> int:
	return clampi(int(round((shade - 0.97) / 0.06 * 5.0)), 0, 5)

func _fragment_geometry(pts: Array, u_axis: Vector3, normal: Vector3, t: float,
		is_glass: bool, shade: float) -> Array:
	var half := normal * (t * 0.5)
	var front: Array = []
	var back: Array = []
	for p in pts:
		var pv: Vector2 = p
		var base: Vector3 = u_axis * pv.x + Vector3.UP * pv.y
		front.append(base + half)
		back.append(base - half)
	var v_out := PackedVector3Array()
	var n_out := PackedVector3Array()
	var v_in := PackedVector3Array()
	var n_in := PackedVector3Array()
	var np := pts.size()
	for i in range(1, np - 1):
		_add_tri(v_out, n_out, front[0], front[i], front[i + 1])
	for i in range(1, np - 1):
		if is_glass:
			_add_tri(v_out, n_out, back[0], back[i + 1], back[i])
		else:
			_add_tri(v_in, n_in, back[0], back[i + 1], back[i])
	for i in np:
		var j := (i + 1) % np
		_add_tri(v_out, n_out, front[i], front[j], back[j])
		_add_tri(v_out, n_out, front[i], back[j], back[i])
	var mesh := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v_out
	arr[Mesh.ARRAY_NORMAL] = n_out
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	if is_glass:
		mesh.surface_set_material(0, _mat_glass)
	else:
		mesh.surface_set_material(0, _mat_infill[_shade_idx(shade)])
		var arr2 := []
		arr2.resize(Mesh.ARRAY_MAX)
		arr2[Mesh.ARRAY_VERTEX] = v_in
		arr2[Mesh.ARRAY_NORMAL] = n_in
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr2)
		mesh.surface_set_material(1, _mat_inner)
	var cpts := PackedVector3Array()
	for p in front:
		cpts.append(p)
	for p in back:
		cpts.append(p)
	return [mesh, cpts]

func _slab_geometry(pts: Array, shade: float, t: float) -> Array:
	var np := pts.size()
	var top: Array = []
	var bot: Array = []
	for p in pts:
		var pv: Vector2 = p
		top.append(Vector3(pv.x, t * 0.5, pv.y))
		bot.append(Vector3(pv.x, -t * 0.5, pv.y))
	var v_out := PackedVector3Array()
	var n_out := PackedVector3Array()
	var v_in := PackedVector3Array()
	var n_in := PackedVector3Array()
	for i in range(1, np - 1):
		v_out.append(top[0]); v_out.append(top[i + 1]); v_out.append(top[i])
		for k in 3:
			n_out.append(Vector3.UP)
		v_in.append(bot[0]); v_in.append(bot[i]); v_in.append(bot[i + 1])
		for k in 3:
			n_in.append(Vector3.DOWN)
	for i in np:
		var j := (i + 1) % np
		var e: Vector2 = (pts[j] as Vector2) - (pts[i] as Vector2)
		var out2 := Vector2(e.y, -e.x)
		if out2.length() < 1e-9:
			continue
		var n3 := Vector3(out2.x, 0, out2.y).normalized()
		for tri in [[top[i], top[j], bot[j]], [top[i], bot[j], bot[i]]]:
			for vtx in tri:
				v_out.append(vtx)
				n_out.append(n3)
	var mesh := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v_out
	arr[Mesh.ARRAY_NORMAL] = n_out
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, _mat_frame[_shade_idx(shade)])
	var arr2 := []
	arr2.resize(Mesh.ARRAY_MAX)
	arr2[Mesh.ARRAY_VERTEX] = v_in
	arr2[Mesh.ARRAY_NORMAL] = n_in
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr2)
	mesh.surface_set_material(1, _mat_inner)
	var cpts := PackedVector3Array()
	for p in top:
		cpts.append(p)
	for p in bot:
		cpts.append(p)
	return [mesh, cpts]

# ---------- 逐片释放（早期事件，口径同前几轮、单独记账） ----------

func _mark_cause(cause: String) -> void:
	_released_by_cause[cause] = int(_released_by_cause.get(cause, 0)) + 1

func _note_mass_graph(uid: String, kg: float) -> void:
	_graph.note_mass_loss(uid, kg)

func _release_shard_now(fid: int, lin_vel: Vector3, ang_vel: Vector3,
		cause: String) -> void:
	var rec: Dictionary = _frags[fid]
	if String(rec["state"]) != "structure":
		return
	_mark_cause(cause)
	_early_released[fid] = true
	_proxy_remove(fid)
	_watch.erase(fid)
	var body := _manager.spawn_shard(fid, _pivot_xform(), lin_vel, ang_vel)
	_add_grace(body, 10)

func _release_shard_impulse(fid: int, vel: Vector3, cause: String) -> void:
	var rec: Dictionary = _frags[fid]
	if String(rec["state"]) != "structure":
		return
	_mark_cause(cause)
	_early_released[fid] = true
	_proxy_remove(fid)
	_watch.erase(fid)
	# 阶段七：速度直传 spawn（原实现是生成后 apply_central_
	# impulse(vel*mass)，Δv 等价）；直传使 body_manager 的预
	# 算挂起能完整存账/恢复速度，冲量在冻结体上会丢失。
	var body := _manager.spawn_shard(fid, _pivot_xform(), vel, Vector3(
		_rng.randf_range(-2.2, 2.2), _rng.randf_range(-2.2, 2.2),
		_rng.randf_range(-2.2, 2.2)))
	_add_grace(body, 10)

func _field_velocity(world_pt: Vector3) -> Vector3:
	var w := _axis * _omega
	return w.cross(world_pt - _hinge_pt) + Vector3(0, _delta_vel, 0)

func _blast_shards(unit_ids: Array, center: Vector3, radius: float,
		base_speed: float, in_dir: Vector3, cause: String) -> int:
	var mass_lost := {}
	var count := 0
	for uid in unit_ids:
		for fid in _graph.units[uid]["shard_ids"]:
			var rec: Dictionary = _frags[int(fid)]
			if String(rec["state"]) != "structure":
				continue
			var rp: Vector3 = rec["rest_pos"]
			var d: float = rp.distance_to(center)
			if d > radius:
				continue
			var falloff := clampf(1.15 - d / radius, 0.3, 1.0)
			var radial: Vector3 = rp - center
			radial.y = 0.0
			radial = radial.normalized() if radial.length() > 0.05 else Vector3.ZERO
			var vel := (in_dir + radial * 0.6 + Vector3.UP * 0.32).normalized() \
				* base_speed * falloff
			_release_shard_impulse(int(fid), vel, cause)
			mass_lost[uid] = float(mass_lost.get(uid, 0.0)) + float(rec["mass"])
			count += 1
	for uid in mass_lost.keys():
		_solver.note_unit_damage(uid, float(mass_lost[uid]))
		_note_mass_graph(uid, float(mass_lost[uid]))
	print("TOWER5CHECK blast cause=", cause, " released=", count)
	return count

func _dust(at: Vector3, color: Color, amount := 48) -> void:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 1.6
	p.one_shot = true
	p.explosiveness = 0.92
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 70.0
	pm.initial_velocity_min = 1.4
	pm.initial_velocity_max = 4.2
	pm.gravity = Vector3(0, -1.6, 0)
	pm.scale_min = 0.06
	pm.scale_max = 0.2
	pm.color = color
	var quad := QuadMesh.new()
	quad.size = Vector2(0.3, 0.3)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.vertex_color_use_as_albedo = true
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad.material = qm
	p.draw_pass_1 = quad
	p.process_material = pm
	p.position = at
	add_child(p)
	p.emitting = true

func _fx(center: Vector3, shake: float, dust_n := 64) -> void:
	_flash.position = center + Vector3(0, 0.3, 0)
	_flash_t = 1.0
	_shake = shake
	# 尘土模块在位时爆点尘由模块的 emit_blast 承担（调用点
	# 显式触发），旧简易喷尘跳过防双重；模块关时旧行为原样。
	if _dustfx == null:
		_dust(center, Color(0.78, 0.72, 0.64, 0.6), dust_n)

# ---------- 尘土钩子（第十七轮；只递事件、不读判定） ----------

## 碎片体积（m^3）：面片类按生成面积 × 生成厚度、柱按盒体积。
func _frag_volume(rec: Dictionary) -> float:
	var fd: Dictionary = rec["data"]
	match String(rec["kind"]):
		"wall":
			return float(fd.get("area", 0.0)) \
				* float(_building_meta.get("wall_thickness", 0.18))
		"glass":
			return float(fd.get("area", 0.0)) \
				* float(_building_meta.get("glass_thickness", 0.03))
		"slab":
			return float(fd.get("area", 0.0)) \
				* float(_building_meta.get("slab_thickness", 0.22))
		_:
			var bs: Vector3 = rec["box_size"]
			return bs.x * bs.y * bs.z

## 尘色按构件类别取材料表灰系（砌体暖灰 / 混凝土冷灰 / 玻璃青）。
func _frag_dust_color(rec: Dictionary) -> Color:
	match String(rec["kind"]):
		"wall":
			return Color(0.78, 0.74, 0.66)
		"glass":
			return Color(0.62, 0.80, 0.90)
		_:
			return Color(0.80, 0.79, 0.76)

## 转换尘入口：pos 为塔根局部系（尘土节点同系、变换恒等）。
func _dust_convert(pos: Vector3, fid: int) -> void:
	if _dustfx == null:
		return
	var rec: Dictionary = _frags[fid]
	_dustfx.note_conversion(pos, _frag_volume(rec),
		_frag_dust_color(rec))

# ---------- 爆破与决策（判据零改动；两局只差 KILL_R） ----------

func _run_cfg() -> Dictionary:
	return RUN_CFG.get(_run, RUN_CFG["a"])

## 决策武装：TOPPLE 决策 → 铰边/倒向/摆系数/翻倒数据（爆破与
## 连锁重判共用同一条路径，阶段六单塔口径不变）。
func _arm_topple(decision: Dictionary) -> void:
	var ha: Vector2 = decision["hinge_a"]
	var hb: Vector2 = decision["hinge_b"]
	var mid := (ha + hb) * 0.5
	_hinge_pt = Vector3(mid.x, 0.0, mid.y)
	_lean_n = decision["lean_dir"]
	_lean_dir3 = Vector3(_lean_n.x, 0.0, _lean_n.y)
	_axis = Vector3.UP.cross(_lean_dir3).normalized()
	_setup_fall_data(ha)
	_recompute_k()
	_mode = "pre"
	print("TOWER5CHECK topple hinge=(", ha, ")-(", hb, ") axis=", _axis,
		" k_fall(pendulum)=", snappedf(_k_fall, 0.001),
		" theta_crit_deg=", snappedf(float(decision["theta_crit_deg"]), 0.01))

## 决策武装分发（爆破/拆除/连锁三入口共用）：TOPPLE 带铰
## 边走倾倒、无铰边走坐塌；非 TOPPLE 不武装（调用方记账）。
func _arm_decision(decision: Dictionary) -> void:
	if String(decision.get("mode", "")) != "TOPPLE":
		return
	if decision.has("hinge_a"):
		_collapse_kind = "topple"
		_arm_topple(decision)
	else:
		_collapse_kind = "pancake"
		_arm_pancake(decision)

## 坐塌武装：无铰边可绕，整栋按竖直沉降处理。铰边系字段
## 置零后照常调 _setup_fall_data 发放逐片压碎阈值（θ=0 时
## 其闭式高度只剩角点静止高度、与铰边无关，RNG 发放顺序
## 与倾倒路径逐字一致）；根区标记在坐塌中无监视比值输入
## （_ratio_low 恒 0）不会误触撕裂。
func _arm_pancake(decision: Dictionary) -> void:
	_hinge_pt = Vector3.ZERO
	_lean_n = Vector2.ZERO
	_lean_dir3 = Vector3.ZERO
	_axis = Vector3.RIGHT
	_setup_fall_data(Vector2.ZERO)
	# 沉降评估序：按碎片最低角点静止高度升序（自下而上入带）
	var entries: Array = []
	_pancake_h = 0.0
	for fid in _frag_order:
		var rec: Dictionary = _frags[fid]
		var mn := 1e9
		for cr in rec["corners_rel"]:
			var cw: Vector3 = (rec["rest_pos"] as Vector3) + (cr as Vector3)
			mn = minf(mn, cw.y)
			_pancake_h = maxf(_pancake_h, cw.y)
		entries.append([mn, fid])
	entries.sort_custom(func(a: Array, b: Array) -> bool:
		return float(a[0]) < float(b[0]))
	_pancake_watch = entries
	_pancake_ptr = 0
	_sink = 0.0
	_sink_vel = 0.0
	_mode = "pre_pancake"
	print("TOWER5CHECK pancake armed reason=",
		String(decision.get("reason", "")),
		" height_m=", snappedf(_pancake_h, 0.01),
		" frags=", _frag_order.size())

func _do_blast() -> void:
	# 整面全高生成下爆区碎片按质心层归属散在多个单元：对配置
	# 给定的墙单元按距爆心距离选片（口径同阶段五的半径选片，
	# 只是候选集不再限于首层单元——碎片跨层是本轮的事实）。
	var cfg := _run_cfg()
	var bpos: Vector3 = cfg["blast"]
	var bdir: Vector3 = (cfg["dir"] as Vector3).normalized()
	_blast_shards(cfg["walls"], bpos, BLAST_R, 6.5, bdir, "blast_wall")
	var killed: Array = []
	var kfloor := int(cfg["kill_floor"])
	var klines: Array = cfg.get("kill_lines", [])
	for uid in _graph.units.keys():
		var info: Dictionary = _graph.units[uid]
		if String(info["type"]) != "column" or int(info["floor"]) != kfloor:
			continue
		var cpos: Vector3 = info["pos"]
		var hit := false
		if klines.is_empty():
			hit = cpos.distance_to(bpos) <= float(cfg["kill_r"])
		else:
			for lp in klines:
				var l2: Array = lp
				if absf(cpos.x - float(l2[0])) < 0.05 \
						and absf(cpos.z - float(l2[1])) < 0.05:
					hit = true
		if not hit:
			continue
		_solver.kill_segment(String(info["line"]), kfloor, "blast",
			float(_tick) / 60.0)
		_graph.mark_column_destroyed(String(info["line"]), kfloor)
		killed.append(uid)
		for fid in info["shard_ids"]:
			var rec: Dictionary = _frags[int(fid)]
			var radial: Vector3 = (rec["rest_pos"] as Vector3) - bpos
			radial.y = 0.0
			radial = radial.normalized() if radial.length() > 0.05 else Vector3.ZERO
			_release_shard_impulse(int(fid), radial * 2.6 + Vector3.UP * 0.7,
				"blast_column")
	print("TOWER5CHECK run=", _run, " killed column units=", killed)
	_events.append({"tick": _tick, "type": "blast", "killed": killed})
	_fx(bpos, 0.26)
	if _dustfx != null:
		_dustfx.emit_blast(bpos, 1.0)
	_print_ground_table("after_blast")
	_decision = _solver.lean_decision(Vector2(bpos.x, bpos.z))
	print("TOWER5CHECK decision=", _decision)
	if String(_decision["mode"]) == "TOPPLE":
		_arm_decision(_decision)
	else:
		# 阶段七矩阵 T4 等非倒塌结局的正式记录口径：场景只实
		# 现 TOPPLE 执行路径，非 TOPPLE 时保持站立、求解器损
		# 伤步进继续，结局以事件账为准（不冒充 FATAL 中断）。
		print("TOWER5CHECK DECISION_NON_TOPPLE run=", _run,
			" mode=", String(_decision.get("mode", "?")),
			" reason=", String(_decision.get("reason", "")))

## R19 移植试点适配：游戏爆炸广播入口。EventBus.explosion(pos,
## is_flash) → 与 _do_blast 同一下游（半径杀柱 + 半径选墙片释放
## + lean_decision + 武装），区别只在爆心/范围来自外部事件而非
## RUN_CFG。正式集成时游戏内所有爆炸物（手雷/炸药包）都走这条。
func _on_eventbus_explosion(pos: Vector3, is_flash: bool) -> void:
	if is_flash:
		return
	apply_external_blast(pos)

func apply_external_blast(bpos: Vector3, kill_r: float = 2.2) -> void:
	if _mode != "idle":
		print("PILOT external blast ignored (mode=", _mode, ") pos=", bpos)
		return
	var inward := Vector3(-bpos.x, 0.0, -bpos.z)
	inward = inward.normalized() * 0.5 if inward.length() > 0.05 \
		else Vector3(0.25, 0, -0.45)
	# 墙片：取爆心 BLAST_R+1.5 内最近的两面墙单元（口径同
	# _do_blast 的配置选墙，只是候选集按距离生成）
	var wall_cands: Array = []
	for uid in _graph.units.keys():
		var info: Dictionary = _graph.units[uid]
		if String(info["type"]) != "wall":
			continue
		var d: float = (info["pos"] as Vector3).distance_to(bpos)
		if d <= BLAST_R + 1.5:
			wall_cands.append([d, uid])
	wall_cands.sort_custom(func(a: Array, b: Array) -> bool:
		return float(a[0]) < float(b[0]))
	var walls: Array = []
	for i in mini(2, wall_cands.size()):
		walls.append(String(wall_cands[i][1]))
	if not walls.is_empty():
		_blast_shards(walls, bpos, BLAST_R, 6.5, inward, "blast_wall")
	# 柱：三维距离 ≤ kill_r 的柱段全杀（爆心 y≈1.2 时只有首层
	# 柱在范围内，与 run=a 的 kill_floor=0 口径等价）
	var killed: Array = []
	for uid in _graph.units.keys():
		var info2: Dictionary = _graph.units[uid]
		if String(info2["type"]) != "column":
			continue
		var cpos: Vector3 = info2["pos"]
		if cpos.distance_to(bpos) > kill_r:
			continue
		_solver.kill_segment(String(info2["line"]), int(info2["floor"]),
			"blast", float(_tick) / 60.0)
		_graph.mark_column_destroyed(String(info2["line"]),
			int(info2["floor"]))
		killed.append(uid)
		for fid in info2["shard_ids"]:
			var rec: Dictionary = _frags[int(fid)]
			var radial: Vector3 = (rec["rest_pos"] as Vector3) - bpos
			radial.y = 0.0
			radial = radial.normalized() if radial.length() > 0.05 \
				else Vector3.ZERO
			_release_shard_impulse(int(fid), radial * 2.6 + Vector3.UP * 0.7,
				"blast_column")
	print("PILOT external blast pos=", bpos, " walls=", walls,
		" killed column units=", killed)
	_events.append({"tick": _tick, "type": "blast", "killed": killed})
	_fx(bpos, 0.26)
	if _dustfx != null:
		_dustfx.emit_blast(bpos, 1.0)
	_print_ground_table("after_blast")
	_decision = _solver.lean_decision(Vector2(bpos.x, bpos.z))
	print("PILOT decision=", _decision)
	if String(_decision["mode"]) == "TOPPLE":
		_arm_decision(_decision)
	else:
		print("PILOT DECISION_NON_TOPPLE mode=",
			String(_decision.get("mode", "?")), " reason=",
			String(_decision.get("reason", "")))

## 定向拆除（游戏化测试一）：按 demolition 规格逐根移除基座
## 柱。移除只走既有账本：solver.kill_segment 落损伤账 +
## mark_column_destroyed + 该柱单元碎片以 (0,-0.2,0) 零冲量
## 脱离（与 solver_fail 完全同路，柱体靠自重掉下，不给爆破
## 冲量）。每次移除后在 idle 相重跑 lean_decision——判定与
## 武装路径与爆破局共用，本函数不做任何结构判断。
func _demo_step() -> void:
	var spec: Dictionary = _run_cfg()["demolition"]
	var cols: Array = spec["columns"]
	var first := int(spec["first_tick"])
	var interval := int(spec["interval_ticks"])
	while _demo_removed < cols.size() \
			and _tick >= first + _demo_removed * interval:
		_demo_remove_column(String(cols[_demo_removed]),
			int(spec["floor"]))
		_demo_removed += 1

func _demo_remove_column(line_key: String, floor_i: int) -> void:
	_solver.kill_segment(line_key, floor_i, "demolition",
		float(_tick) / 60.0)
	_graph.mark_column_destroyed(line_key, floor_i)
	var uid := "col_%s_%d" % [line_key, floor_i]
	var nfrag := 0
	if _graph.units.has(uid):
		for fid in _graph.units[uid]["shard_ids"]:
			if String(_frags[int(fid)]["state"]) == "structure":
				_release_shard_now(int(fid), Vector3(0, -0.2, 0),
					Vector3.ZERO, "demolition_column")
				nfrag += 1
	_events.append({"tick": _tick, "type": "demolition_remove",
		"line": line_key, "floor": floor_i, "frags": nfrag})
	print("TOWER5CHECK DEMO remove line=", line_key, " floor=", floor_i,
		" t=", snappedf(float(_tick) / 60.0, 0.01),
		" frags_released=", nfrag, " (zero impulse, gravity drop)")
	_print_ground_table("after_demo_remove")
	if _mode == "idle":
		var parts := line_key.split(",")
		_decision = _solver.lean_decision(Vector2(float(parts[0]),
			float(parts[1])))
		print("TOWER5CHECK DEMO decision=", _decision)
		if String(_decision["mode"]) == "TOPPLE":
			_creep_start = _tick + 120
			_arm_decision(_decision)

## 翻倒前一次性预计算（铰边系）：每片 8 个 AABB 角点的 (s, h)、
## 接触角 θ_c = atan2(h, s)（s<=0.02 的角点永不触地）、根区标
## 记、撕裂/压碎阈值的种子抖动。接触判定全程只用这组 (s,h)
## 做闭式高度 h(θ)=h·cosθ − s·sinθ + δ，不做逐帧矩阵采样。
func _setup_fall_data(ha: Vector2) -> void:
	var jit := float(_crush.get("strength_jitter", 0.3))
	var bases: Dictionary = _crush.get("impact_base_mps", {})
	var bonds_ob: Dictionary = _crush.get("overburden_bond", {})
	var tear_lo := float(_crush.get("tear_ratio_lo", 0.25))
	var tear_hi := float(_crush.get("tear_ratio_hi", 0.75))
	var tear_h := float(_crush.get("tear_zone_h_m", 3.2))
	var tear_smin := float(_crush.get("tear_zone_s_min", -0.3))
	var entries: Array = []
	for fid in _frag_order:
		var rec: Dictionary = _frags[fid]
		var rp: Vector3 = rec["rest_pos"]
		var hc: Array = []
		var best := 99.0
		var min_rest_y := 1e9
		for cr in rec["corners_rel"]:
			var cw: Vector3 = rp + (cr as Vector3)
			var s := (Vector2(cw.x, cw.z) - ha).dot(_lean_n)
			hc.append([s, cw.y])
			min_rest_y = minf(min_rest_y, cw.y)
			if s > 0.02:
				best = minf(best, atan2(cw.y, s))
		rec["hinge_corners"] = hc
		rec["theta_c"] = best
		var s_cent := (Vector2(rp.x, rp.z) - ha).dot(_lean_n)
		rec["root_zone"] = min_rest_y < tear_h and s_cent > tear_smin
		var kind := String(rec["kind"])
		var j1 := 1.0 + jit * _rng.randf_range(-1.0, 1.0)
		rec["crush_thr"] = float(bases.get(kind, 8.0)) * j1
		rec["ob_strength"] = float(bonds_ob.get(kind, 1.0)) \
			* (0.7 + 0.6 * _rng.randf())
		rec["tear_thr"] = tear_lo + (tear_hi - tear_lo) * _rng.randf()
		if best < 9.0:
			entries.append([best, fid])
	entries.sort_custom(func(a: Array, b: Array) -> bool:
		return float(a[0]) < float(b[0]))
	_watch_sorted = entries
	_watch_ptr = 0
	# 根区碎片从翻倒开始就进评估集（撕裂判定不依赖接触角）
	for fid in _frag_order:
		if bool(_frags[fid]["root_zone"]):
			_watch[fid] = true

# ---------- 连通体：摆系数 / 变换 / 高度闭式 ----------

func _recompute_k() -> void:
	if _comp.is_empty():
		return
	var sums := _graph.pendulum_sums(int(_comp["lo"]), int(_comp["hi"]),
		Vector2(_hinge_pt.x, _hinge_pt.z), _lean_n)
	if float(sums["s2"]) > 0.0:
		_k_fall = 9.81 * float(sums["s1"]) / float(sums["s2"])
	var tot := _graph.mass_of_stories(int(_comp["lo"]), int(_comp["hi"]))
	_k_mass_mark = tot

func _pivot_xform() -> Transform3D:
	if _theta < 0.00001 and _delta < 0.00001 and _sink < 0.00001:
		return Transform3D.IDENTITY
	var r := Basis(_axis, _theta)
	# 竖直通道 = δ 沉降补偿 − 坐塌沉降（_sink 只在 pancake
	# 模式下非零，倾倒/站立路径此项恒为 0、行为逐字不变）
	var origin := _hinge_pt - r * _hinge_pt + Vector3(0, _delta - _sink, 0)
	return Transform3D(r, origin)

## 碎片在转角 th 下的最低角点高度（铰边系闭式，含 δ 与
## 坐塌沉降 _sink；_sink 在非 pancake 模式恒 0）。
func _frag_h_at(rec: Dictionary, th: float) -> float:
	var cs := cos(th)
	var sn := sin(th)
	var m := 1e9
	for sh in rec["hinge_corners"]:
		var a: Array = sh
		m = minf(m, float(a[1]) * cs - float(a[0]) * sn)
	return m + _delta - _sink

func _frag_impact_intensity(fid: int) -> float:
	# 碎片尺度冲击强度：最低带（最低角点 +0.6m 内）的角点向下
	# 速度最大值。阶段四的 0.8×质心项是给米级块体的（其最低带
	# 采样点集即块体采样点）；碎片本身只有 1~2m，角点集就是它
	# 的采样点——再叠质心项会把高耸碎片「底座轻触」误判成
	# 「整体猛撞」（实测：整高墙垛质心速度项主导误杀）。
	var rec: Dictionary = _frags[fid]
	var xf := _pivot_xform()
	var w := _axis * _omega
	var cs := cos(_theta)
	var sn := sin(_theta)
	var low_y := 1e9
	for sh in rec["hinge_corners"]:
		var a: Array = sh
		low_y = minf(low_y, float(a[1]) * cs - float(a[0]) * sn)
	var rp: Vector3 = rec["rest_pos"]
	var best := 0.0
	for cr in rec["corners_rel"]:
		var cw: Vector3 = rp + (cr as Vector3)
		var s := (Vector2(cw.x, cw.z)
			- Vector2(_hinge_pt.x, _hinge_pt.z)).dot(_lean_n)
		var y := cw.y * cs - s * sn
		if y > low_y + 0.6:
			continue
		var corner_world: Vector3 = xf * cw
		var v := w.cross(corner_world - _hinge_pt) \
			+ Vector3(0, _delta_vel, 0)
		best = maxf(best, maxf(0.0, -v.y))
	return best

func _frag_centroid_speed(fid: int) -> float:
	var rec: Dictionary = _frags[fid]
	var cent_world: Vector3 = _pivot_xform() * (rec["rest_pos"] as Vector3)
	return _field_velocity(cent_world).length()

# ---------- 动态大件的逐片接触压碎（本轮修正 F1） ----------
#
# 诊断（修正轮，数据见 docs §6.4）：细粒度拆迁两局在 θ≈21–35°
# 于 cut 1 空中折断，85% 碎片随上件转入动态大件——运动学逐片
# 压碎（阶段六 A 局转换 286 片的主力路径）就此截断，大件只剩
# damage_gradient 的一次性计划（带占比按档封顶 9/20/34%+7%），
# 终局最大单件达 81.5%/63.6%（阶段六 A 为 29%）。
# 修正是把「触地 = 碎片级事件」这条既有规则推广到全部载体，
# 但脱离时机与运动学版不同（定罪-结算分离，见下）：动态大件
# 在沉降全程（landed 前）同样逐片评估——碎片最低角点进入接
# 触包络（impact.contact_h_m，与计划触发同一包络）时，按本
# 件速度场（v + ω×r，状态量）在该片最低带（最低角点 +0.6m，
# 同 _frag_impact_intensity 口径）算冲击强度，超过该片自己
# 的 crush_thr（_setup_fall_data 已按同一 crush 表逐片发放）
# 即被「定罪」；键邻居连带门控同运动学版（邻居须同在本件、
# 已到自身接触时刻、需求比 ≥ cluster_ratio、簇 ≤ cluster_
# max）。定罪只记账（cause 同名 crush_impact / cluster），实
# 际脱离推迟到本件计划执行或 landed 时统一结算。
# 为什么分离：实测归因（§6.4）——飞行中即时摘除接触区碎片
# 把形状/质量反馈进大件的翻滚动力学：tough 拆迁局倒向误差
# 由 10.83° 恶化到 30.84°（无裂分对照同值，排除裂分因素）；
# standard 局温和（5.05°→2.02°）但同向。物理口径：碎片在撞
# 击瞬间开裂、仍嵌在截面内随体飞行，待本体落定才垮落——飞
# 行全程保持截面完整性也是定向爆破可控向的事实基础。运动学
# 连通体不受此限：其轨迹由摆 ODE 给定、摘除不反馈轨迹，故
# 运动学版保持即时转换（阶段六口径不变）。
# 注：曾试「预测式判定」（按当前场预测 τ=0.1s 后触地、提前
# 转换），实测被否决——standard 局倒向误差 5.05°→16.73° 破
# 线、整件多滑移 ~3m，最大单件仅降到 59.8%。数据见 §6.4。

func _piece_frag_corners(body: CollapseBody, fid: int) -> Array:
	var rec: Dictionary = _frags[fid]
	var xf := _piece_frag_world_xf(body, fid)
	var out: Array = []
	for cr in rec["corners_rel"]:
		out.append(xf * (cr as Vector3))
	return out

func _piece_corners_min_y(corners: Array) -> float:
	var m := 1e9
	for cw in corners:
		m = minf(m, (cw as Vector3).y)
	return m

func _piece_corners_intensity(body: CollapseBody, corners: Array) -> float:
	var low_y := _piece_corners_min_y(corners)
	var best := 0.0
	for cw in corners:
		var cp := cw as Vector3
		if cp.y > low_y + 0.6:
			continue
		var v := _manager.body_field_velocity(body, cp)
		best = maxf(best, maxf(0.0, -v.y))
	return best

func _piece_condemn(body: CollapseBody, fid: int) -> void:
	# 定罪（只记账不脱离）：本体计划状态里记下待结算碎片与
	# 其 cause；已定罪/已离开本件的跳过。
	var st: Dictionary = _pieces.get(body, {})
	if st.is_empty():
		return
	var cond: Dictionary = st["condemned"]
	if cond.has(fid):
		return
	var rec: Dictionary = _frags[fid]
	if String(rec["state"]) != "composite" or rec["carrier"] != body:
		return
	cond[fid] = "crush_impact"
	# 键邻居连带（同运动学版门控：已到自身接触时刻 + 需求比）
	var cmax := int(_crush.get("cluster_max", 5))
	var cratio := float(_crush.get("cluster_ratio", 0.72))
	var contact_h := float(_params["impact"]["contact_h_m"])
	var taken := 1
	var cands: Array = []
	for nb in _bonds.neighbors(fid):
		var nf := int(nb)
		if cond.has(nf):
			continue
		var nrec: Dictionary = _frags[nf]
		if String(nrec["state"]) != "composite" \
				or nrec["carrier"] != body:
			continue
		var nc := _piece_frag_corners(body, nf)
		if _piece_corners_min_y(nc) > contact_h:
			continue
		var ratio := _piece_corners_intensity(body, nc) \
			/ maxf(float(nrec["crush_thr"]), 0.01)
		if ratio >= cratio:
			cands.append([ratio, nf])
	cands.sort_custom(func(a: Array, b: Array) -> bool:
		return float(a[0]) > float(b[0]))
	for c in cands:
		if taken >= cmax:
			break
		cond[int(c[1])] = "cluster"
		taken += 1

## 定罪结算：把本件全部待结算碎片真正脱离为 debris（cause
## 按定罪时所记）。在计划执行前与 landed 时调用。
func _convert_condemned(body: CollapseBody) -> int:
	var st: Dictionary = _pieces.get(body, {})
	if st.is_empty():
		return 0
	var cond: Dictionary = st["condemned"]
	if cond.is_empty():
		return 0
	var n := 0
	for fidv in cond.keys():
		var fid := int(fidv)
		var rec: Dictionary = _frags[fid]
		if String(rec["state"]) != "composite" \
				or rec["carrier"] != body:
			continue
		_mark_cause(String(cond[fidv]))
		_release_h[fid] = _piece_frag_min_height(body, fid)
		_piece_release_frag(body, fid, 0.8 * _rng.randf_range(0.4, 1.3))
		n += 1
	cond.clear()
	if n > 0:
		print("TOWER5CHECK CONDEMNED_SETTLED body=", body.group_id,
			" n=", n, " t=", snappedf(float(_tick) / 60.0, 0.01))
	return n

func _step_piece_crush() -> void:
	if _tick % 2 != 0:
		return
	var contact_h := float(_params["impact"]["contact_h_m"])
	for body in _pieces.keys():
		var st: Dictionary = _pieces[body]
		if String(st["kind"]) == "landed":
			continue
		if not is_instance_valid(body):
			continue
		var b := body as CollapseBody
		if b.freeze or _manager.is_landed(b):
			continue
		var rec := _manager.body_rec(b)
		if rec.is_empty():
			continue
		var fids: Array = (rec["frag_ids"] as Array).duplicate()
		for fidv in fids:
			var fid := int(fidv)
			var frec: Dictionary = _frags[fid]
			if String(frec["state"]) != "composite" \
					or frec["carrier"] != b:
				continue
			var corners := _piece_frag_corners(b, fid)
			if _piece_corners_min_y(corners) > contact_h:
				continue
			if _piece_corners_intensity(b, corners) \
					>= float(frec["crush_thr"]):
				_piece_condemn(b, fid)

## 件内键失效（本轮修正 F3，阶段六报告点名的下一步）：分离体
## （section_up）的落地是独立撞击事件；当其定稿计划允许裂分
## （damage_gradient 的 split 结论，tier ≥1）时，执行前先沿
## 本件内最弱键层裂成两个子体——弱层由键图给出（同件内键按
## 静止系高度 0.75m 分带累加 strength，取中段 25–75% 高度内
## 最弱带），归属用锯齿判定（与断口同口径：距弱层距离概率 +
## 固定种子哈希），不是楼层线、不是 AABB 盒。子体各自继承本
## 件速度场并独立走压碎/计划生命周期，谱系内只裂一次。残体
## （主体结构的延续，其触地已由运动学压碎全程处理）不走此路。
func _split_piece_jagged(st: Dictionary) -> bool:
	var body: CollapseBody = st["body"]
	if _manager.is_landed(body):
		return false
	var rec := _manager.body_rec(body)
	var fids: Array = rec["frag_ids"]
	if fids.size() < 40:
		return false
	var in_piece := {}
	var y_lo := 1e9
	var y_hi := -1e9
	for fidv in fids:
		in_piece[int(fidv)] = true
		var ry := float((_frags[int(fidv)]["rest_pos"] as Vector3).y)
		y_lo = minf(y_lo, ry)
		y_hi = maxf(y_hi, ry)
	var h_span := y_hi - y_lo
	if h_span < 3.0:
		return false
	# 键强按高度带累加（带 = 键两端较低端的静止高度）
	var band_strength := {}
	for fidv in fids:
		var fa := int(fidv)
		var ya := float((_frags[fa]["rest_pos"] as Vector3).y)
		for nb in _bonds.neighbors(fa):
			var fb := int(nb)
			if fb <= fa or not in_piece.has(fb):
				continue
			var yb := float((_frags[fb]["rest_pos"] as Vector3).y)
			var bk := int(floor(minf(ya, yb) / 0.75))
			band_strength[bk] = float(band_strength.get(bk, 0.0)) \
				+ _bonds.strength(fa, fb)
	# 中段内最弱带
	var best_k := -1
	var best_s := 1e18
	for k in band_strength.keys():
		var yc := (float(k) + 0.5) * 0.75
		var frac := (yc - y_lo) / h_span
		if frac < 0.25 or frac > 0.75:
			continue
		if float(band_strength[k]) < best_s:
			best_s = float(band_strength[k])
			best_k = int(k)
	if best_k < 0:
		return false
	var y_star := (float(best_k) + 0.5) * 0.75
	# 锯齿归属（口径同 _section_break_jagged，盐换 23）
	var up_ids: Array = []
	var dn_ids: Array = []
	for fidv in fids:
		var fid := int(fidv)
		var d := float((_frags[fid]["rest_pos"] as Vector3).y) - y_star
		var p_up := clampf(0.5 + d / 2.4, 0.0, 1.0)
		if _seeded_pick(fid, 23) < p_up:
			up_ids.append(fid)
		else:
			dn_ids.append(fid)
	var minor := mini(up_ids.size(), dn_ids.size())
	if minor < int(0.10 * float(fids.size())) or up_ids.is_empty() \
			or dn_ids.is_empty():
		return false
	var w := body.angular_velocity
	var fam := String(body.get_meta("audit_family",
		body.group_id + "@" + str(body.get_instance_id())))
	var made: Array = []
	for grp in [dn_ids, up_ids]:
		var gm := 0.0
		var gc := Vector3.ZERO
		for fidv in grp:
			var frec: Dictionary = _frags[int(fidv)]
			gm += float(frec["mass"])
			gc += (frec["rest_pos"] as Vector3) * float(frec["mass"])
		gc /= maxf(gm, 0.001)
		var frame := body.global_transform \
			* Transform3D(Basis.IDENTITY, gc - body.frame_origin_rest)
		var nb2 := _manager.spawn_piece(body.level + 1,
			body.group_id + "_s", gc, frame, grp, Vector3.ZERO, w, 5)
		nb2.set_meta("audit_family", fam)
		nb2.linear_velocity = _manager.body_field_velocity(body,
			nb2.global_position)
		var nst := _new_piece(nb2, String(st["kind"]))
		nst["split_done"] = true
		made.append(nb2)
	_manager.add_sibling_exceptions(made)
	_manager.consume_body(body)
	st["split_done"] = true
	_events.append({"tick": _tick, "type": "piece_split_jagged",
		"src": body.group_id, "y_star": snappedf(y_star, 0.01),
		"dn": dn_ids.size(), "up": up_ids.size()})
	print("TOWER5CHECK PIECE_SPLIT body=", body.group_id,
		" y_star=", snappedf(y_star, 0.01),
		" dn=", dn_ids.size(), " up=", up_ids.size(),
		" t=", snappedf(float(_tick) / 60.0, 0.01))
	return true

# ---------- 碎片离开连通体的四条路径 ----------

func _leave_common(fid: int) -> void:
	_proxy_remove(fid)
	_watch.erase(fid)
	_grounded.erase(fid)
	var rec: Dictionary = _frags[fid]
	if int(rec["story"]) >= int(_comp.get("lo", 0)) \
			and int(rec["story"]) <= int(_comp.get("hi", 99)):
		_note_mass_graph(String(rec["unit_id"]), float(rec["mass"]))

func _spawn_debris_from_structure(fid: int, cause: String,
		scatter: float) -> void:
	var rec: Dictionary = _frags[fid]
	var cent_world: Vector3 = _pivot_xform() * (rec["rest_pos"] as Vector3)
	if cause in ["crush_impact", "cluster", "tear", "pancake_stack",
			"chain_grind"]:
		_dust_convert(cent_world, fid)
	var vel := _field_velocity(cent_world)
	if scatter > 0.0:
		var out_dir := Vector3(cent_world.x - _hinge_pt.x, 0.0,
			cent_world.z - _hinge_pt.z)
		if out_dir.length() < 0.2:
			out_dir = _lean_dir3
		out_dir = out_dir.normalized()
		vel += out_dir * _rng.randf_range(0.3, 1.0) * scatter \
			+ Vector3.UP * _rng.randf_range(0.1, 0.5) * scatter
	_leave_common(fid)
	_mark_cause(cause)
	_release_h[fid] = _frag_h_at(rec, _theta)
	var body := _manager.spawn_shard(fid, _pivot_xform(), vel,
		_axis * _omega + Vector3(_rng.randf_range(-0.5, 0.5),
			_rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.5, 0.5)))
	_add_grace(body, 10)

func _crush_frag(fid: int, cause: String, intensity: float,
		allow_cluster: bool) -> void:
	var rec: Dictionary = _frags[fid]
	if String(rec["state"]) != "structure":
		return
	_spawn_debris_from_structure(fid, cause, 0.8)
	if not allow_cluster:
		return
	# 小簇连带：键邻居的需求比够高时一并脱离（上限见参数）
	var cmax := int(_crush.get("cluster_max", 5))
	var cratio := float(_crush.get("cluster_ratio", 0.72))
	var taken := 1
	var cands: Array = []
	for nb in _bonds.neighbors(fid):
		var nrec: Dictionary = _frags[int(nb)]
		if String(nrec["state"]) != "structure":
			continue
		var ratio := 0.0
		if bool(nrec["grounded"]):
			ratio = float(nrec["ob_demand"]) \
				/ maxf(float(nrec["ob_strength"]), 0.01)
		elif _watch.has(int(nb)) \
				and float(nrec["theta_c"]) <= _theta + 0.02:
			# 未到自身接触时刻的邻居不许连带（防级联误杀：
			# watch 领先窗内的高预测强度不等于已失效）
			ratio = _frag_impact_intensity(int(nb)) \
				/ maxf(float(nrec["crush_thr"]), 0.01)
		if ratio >= cratio:
			cands.append([ratio, int(nb)])
	cands.sort_custom(func(a: Array, b: Array) -> bool:
		return float(a[0]) > float(b[0]))
	for c in cands:
		if taken >= cmax:
			break
		_spawn_debris_from_structure(int(c[1]), "cluster", 0.8)
		taken += 1

func _tear_frag(fid: int) -> void:
	var rec: Dictionary = _frags[fid]
	if String(rec["state"]) != "structure":
		return
	_tear_audit.append({"fid": fid, "h": _frag_h_at(rec, _theta),
		"ratio": _ratio_low, "theta_deg": rad_to_deg(_theta)})
	_spawn_debris_from_structure(fid, "tear", 0.5)
	_events.append({"tick": _tick, "type": "hinge_tear", "fid": fid,
		"ratio": snappedf(_ratio_low, 0.001),
		"theta_deg": snappedf(rad_to_deg(_theta), 0.01)})

func _merge_frag(fid: int) -> void:
	var rec: Dictionary = _frags[fid]
	if String(rec["state"]) != "structure":
		return
	var world_xf := _pivot_xform() \
		* Transform3D(Basis.IDENTITY, rec["rest_pos"] as Vector3)
	# 阶段七定位的表示层缺陷修正：被 δ 上限逼出的接地片在运
	# 动学姿态下可深埋地下（接地片被铰边转动拖入地下，实测
	# 最深约 0.96m），原姿态并入接地累积体会把穿地一并搬进
	# 动态体（终局地面沉陷审计同值）。并入姿态按最低角点钳
	# 制到 -0.02m：该片在结构内时本就埋在地下不可见，钳制
	# 只改它在累积体中的落位，不改离开结构的时刻/原因记账，
	# 不触碰任何压碎/撕裂阈值。
	var miny := 1e9
	for cr in rec["corners_rel"]:
		miny = minf(miny, (world_xf * (cr as Vector3)).y)
	if miny < -0.02:
		world_xf.origin.y += -0.02 - miny
	_leave_common(fid)
	_mark_cause("merged")
	_merges += 1
	if _landed_main == null or not is_instance_valid(_landed_main):
		var w := _axis * _omega
		var lin := w.cross(world_xf.origin - _hinge_pt) \
			+ Vector3(0, _delta_vel, 0)
		_landed_main = _manager.spawn_piece(0, "landed_main",
			rec["rest_pos"] as Vector3, world_xf, [fid], lin, w, 0)
		var st := _new_piece(_landed_main, "landed")
		st["planned"] = true
		st["executed"] = true
		st["phase"] = 2
		print("TOWER5CHECK LANDED_MAIN spawned t=",
			snappedf(float(_tick) / 60.0, 0.01), " fid=", fid)
	else:
		_manager.piece_add_frag(_landed_main, fid, world_xf)

# ---------- δ 沉降补偿 ----------

## δ = 接地集里「若无补偿将穿地最深」的量，被上限逼出的片
## 先行离开（覆压比够高则压碎、否则低速并入接地体）。
func _update_delta() -> void:
	var cap := float(_crush.get("delta_cap_m", 0.35))
	for _pass in 10:
		var need := 0.0
		var binding := -1
		for fid in _grounded.keys():
			var rec: Dictionary = _frags[int(fid)]
			if String(rec["state"]) != "structure":
				continue
			var cs := cos(_theta)
			var sn := sin(_theta)
			var m := 1e9
			for sh in rec["hinge_corners"]:
				var a: Array = sh
				m = minf(m, float(a[1]) * cs - float(a[0]) * sn)
			if -m > need:
				need = -m
				binding = int(fid)
		_delta = clampf(need, 0.0, cap)
		if need <= cap or binding < 0:
			break
		var brec: Dictionary = _frags[binding]
		if float(brec["ob_demand"]) >= 0.6 * float(brec["ob_strength"]):
			_crush_frag(binding, "overburden", 0.0, false)
		elif _frag_centroid_speed(binding) <= 4.0:
			_merge_frag(binding)
		else:
			_crush_frag(binding, "grind_forced", 0.0, false)
	_delta_max = maxf(_delta_max, _delta)

# ---------- 触地系统（碎片级渐进压碎） ----------

func _contact_step(dt: float) -> void:
	var us0 := Time.get_ticks_usec()
	var pen_tol := float(_crush.get("pen_tol_m", 0.05))
	var lead := float(_crush.get("watch_lead_rad", 0.10))
	var pancaking := _mode == "pancake"
	# 分桶推进：接触角已到的碎片进入评估集
	while _watch_ptr < _watch_sorted.size() \
			and float(_watch_sorted[_watch_ptr][0]) <= _theta + lead:
		_watch[int(_watch_sorted[_watch_ptr][1])] = true
		_watch_ptr += 1
	_watch_max = maxi(_watch_max, _watch.size())
	var th_next := _theta + _omega * dt
	var ob_k := float(_crush.get("overburden_k", 2.5))
	var keys := _watch.keys()
	_eval_total += keys.size()
	for fidv in keys:
		var fid := int(fidv)
		var rec: Dictionary = _frags[fid]
		if String(rec["state"]) != "structure":
			_watch.erase(fid)
			continue
		var h_now := _frag_h_at(rec, _theta)
		if h_now < 0.0:
			_kin_pen_max = maxf(_kin_pen_max, -h_now)
		# 根部撕裂（接地与否都判；比值来自监视 cut-low）
		if bool(rec["root_zone"]) and _ratio_low >= float(rec["tear_thr"]):
			_tear_frag(fid)
			continue
		if bool(rec["grounded"]):
			rec["ob_demand"] = float(rec["ob_demand"]) + dt * ob_k \
				* maxf(_ratio_low, 0.05) * (1.0 + 0.5 * sin(_theta))
			if float(rec["ob_demand"]) >= float(rec["ob_strength"]):
				_crush_frag(fid, "overburden", 0.0, true)
				continue
			if _frag_h_at(rec, _theta + 2.0 * _omega * dt) <= -pen_tol:
				if float(rec["ob_demand"]) \
						>= 0.6 * float(rec["ob_strength"]):
					_crush_frag(fid, "overburden", 0.0, false)
				elif _frag_centroid_speed(fid) <= 4.0:
					_merge_frag(fid)
				else:
					_crush_frag(fid, "grind_forced", 0.0, false)
			continue
		# 首次触地判定（两 tick 预测高度：高速转动下单 tick
		# 步进位移可达 0.3m 以上，提前一 tick 转换把穿地过冲
		# 压回容差量级；代价是释放高度多零点几米、审计分账可见）
		# 坐塌模式的预测换成沉降口径（无转动：按当前沉降速度
		# 两 tick 外推），判定阈值与材料口径不变。
		var h_pred := _frag_h_at(rec, _theta + 2.0 * _omega * dt)
		if pancaking:
			h_pred = h_now - 2.0 * _sink_vel * dt
		if h_pred <= pen_tol:
			if _first_contact_tick < 0:
				_first_contact_tick = _tick
				var in_s := 0
				for f2 in _frag_order:
					if String(_frags[f2]["state"]) in ["structure", "composite"]:
						in_s += 1
				_in_structure_at_first_contact = {"count": in_s,
					"total": _frag_order.size()}
				print("TOWER5CHECK FIRST_CONTACT t=",
					snappedf(float(_tick) / 60.0, 0.01),
					" theta_deg=", snappedf(rad_to_deg(_theta), 0.01),
					" in_structure=", in_s, "/", _frag_order.size())
			var inten := _frag_impact_intensity(fid)
			if pancaking:
				# 坐塌接触结局：达压碎阈值 → 压碎（簇连带同
				# 口径）；未达 → 以沉降速度脱离为 debris 在地
				# 面自行堆积（pancake_stack）。不进 grounded
				# 驻留态：沉降体下方没有静止接触层可依托，
				# 驻留片会被后续沉降拖入地下（δ 补偿是绕铰
				# 转动几何的产物、不覆盖纯沉降）。
				if inten >= float(rec["crush_thr"]):
					_crush_frag(fid, "crush_impact", inten, true)
				else:
					_spawn_debris_from_structure(fid,
						"pancake_stack", 0.3)
			elif inten >= float(rec["crush_thr"]):
				_crush_frag(fid, "crush_impact", inten, true)
			else:
				rec["grounded"] = true
				_grounded[fid] = true
				_grounded_events += 1
				_grounded_peak = maxi(_grounded_peak, _grounded.size())
	_contact_us += Time.get_ticks_usec() - us0

# ---------- 截面失效：锯齿断口（监视触发，执行层） ----------

func _section_break_jagged(cut: int) -> void:
	var lo := int(_comp["lo"])
	var hi := int(_comp["hi"])
	cut = clampi(cut, lo + 1, hi)
	var cut_y := 3.0 * cut
	var xf := _pivot_xform()
	var w := _axis * _omega
	# 1) 断口剥落（选片口径同阶段五，分账）：断口相邻两层
	# （cut-1 与 cut）仍在结构中的墙/玻璃/板片，按距断口距离
	# 升序取参数占比
	var shed_frac := float(_params["break_shed"]["frac_of_adjacent"])
	var cands: Array = []
	for s in [cut - 1, cut]:
		if s < lo or s > hi:
			continue
		for uid in _graph.unit_ids_of_stories(s, s):
			for fid in _graph.units[uid]["shard_ids"]:
				var rec: Dictionary = _frags[int(fid)]
				if String(rec["state"]) != "structure":
					continue
				if String(rec["kind"]) not in ["wall", "glass", "slab"]:
					continue
				cands.append({"fid": int(fid),
					"d": absf(float((rec["rest_pos"] as Vector3).y) - cut_y)})
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["d"]) < float(b["d"]))
	var want := int(round(shed_frac * float(cands.size())))
	var jit := float(_params["break_shed"]["jitter_mps"])
	var shed_n := 0
	for c in cands:
		if shed_n >= want:
			break
		var fid := int(c["fid"])
		var rec2: Dictionary = _frags[fid]
		_break_shed_audit.append({"fid": fid, "cut": cut,
			"h": _frag_h_at(rec2, _theta)})
		_early_released[fid] = true
		_mark_cause("break_shed")
		_proxy_remove(fid)
		_watch.erase(fid)
		var vel := _field_velocity(xf * (rec2["rest_pos"] as Vector3)) \
			+ Vector3(_rng.randf_range(-jit, jit),
				_rng.randf_range(-jit, jit), _rng.randf_range(-jit, jit))
		_manager.spawn_shard(fid, xf, vel,
			Vector3(_rng.randf_range(-0.5, 0.5),
				_rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.5, 0.5)))
		_note_mass_graph(String(rec2["unit_id"]), float(rec2["mass"]))
		shed_n += 1
	# 2) 锯齿归属判定：带内 |质心相对断面| <= 3m 的按距离概率 +
	# 固定种子哈希；带外按 story；已接地碎片留在连通体（上件
	# 不许带走接触层）
	var up_ids: Array = []
	for fid in _frag_order:
		var rec: Dictionary = _frags[fid]
		if String(rec["state"]) != "structure":
			continue
		var story := int(rec["story"])
		var in_band := absf((rec["rest_pos"] as Vector3).y - cut_y) <= 3.0
		if bool(rec["grounded"]):
			continue
		if story >= cut and not in_band:
			up_ids.append(fid)
		elif in_band:
			var d := (rec["rest_pos"] as Vector3).y - cut_y
			var p_up := clampf(0.5 + d / 2.4, 0.0, 1.0)
			if _seeded_pick(int(fid), 11) < p_up:
				up_ids.append(fid)
	# 3) 分离上件（逐碎片形状大件；帧口径同 spawn_composite）
	var up_mass := 0.0
	var up_c := Vector3.ZERO
	for fid in up_ids:
		var rec: Dictionary = _frags[fid]
		up_mass += float(rec["mass"])
		up_c += (rec["rest_pos"] as Vector3) * float(rec["mass"])
	up_c = up_c / maxf(up_mass, 0.001)
	var frame := xf * Transform3D(Basis.IDENTITY, up_c)
	for fid in up_ids:
		_leave_common(int(fid))
	var body := _manager.spawn_piece(1, "section_up", up_c, frame,
		up_ids, Vector3.ZERO, w, 5)
	body.linear_velocity = w.cross(body.global_position - _hinge_pt) \
		+ Vector3(0, _delta_vel, 0)
	_new_piece(body, "section_up")
	_comp = {"lo": lo, "hi": cut - 1}
	_recompute_k()
	_failed_cuts[cut] = true
	_events.append({"tick": _tick, "type": "section_break_jagged",
		"cut": cut, "up_frags": up_ids.size(), "shed": shed_n,
		"theta_deg": snappedf(rad_to_deg(_theta), 0.01),
		"ratio": snappedf(_ratio_peak, 0.001)})
	print("TOWER5CHECK SECTION_BREAK_JAGGED t=",
		snappedf(float(_tick) / 60.0, 0.01), " cut=", cut,
		" up_frags=", up_ids.size(), " shed=", shed_n,
		" theta_deg=", snappedf(rad_to_deg(_theta), 0.01))
	_fx(xf * Vector3(0, cut_y, 0), 0.22, 56)

## 固定种子哈希选片（0..1）：同输入恒同输出，与运行顺序无关
func _seeded_pick(fid: int, salt: int) -> float:
	var h := (fid * 2654435761 + salt * 40503) & 0x7fffffff
	return float(h % 10000) / 10000.0

# ---------- 翻倒结束：残余整体转一个残体大件 ----------

func _release_remaining_as_piece(_lo_story: int) -> void:
	var xf := _pivot_xform()
	var w := _axis * _omega
	var ids: Array = []
	var mass := 0.0
	var centroid := Vector3.ZERO
	for fid in _frag_order:
		var rec: Dictionary = _frags[fid]
		if String(rec["state"]) == "structure":
			ids.append(fid)
			mass += float(rec["mass"])
			centroid += (rec["rest_pos"] as Vector3) * float(rec["mass"])
	if ids.is_empty():
		return
	centroid = centroid / maxf(mass, 0.001)
	for fid in ids:
		_proxy_remove(int(fid))
		_watch.erase(int(fid))
		_grounded.erase(int(fid))
	_proxy_clear()
	var body := _manager.spawn_piece(0, "remnant", centroid,
		xf * Transform3D(Basis.IDENTITY, centroid), ids,
		Vector3.ZERO, w, 5)
	body.linear_velocity = w.cross(body.global_position - _hinge_pt) \
		+ Vector3(0, _delta_vel, 0)
	_new_piece(body, "remnant")
	print("TOWER5CHECK REMNANT released t=",
		snappedf(float(_tick) / 60.0, 0.01), " frags=", ids.size(),
		" mass_kg=", int(mass))
	_events.append({"tick": _tick, "type": "remnant_release",
		"frags": ids.size(), "mass_kg": int(mass),
		"theta_deg": snappedf(rad_to_deg(_theta), 0.01)})
	if is_instance_valid(_pivot_node):
		_pivot_node.queue_free()

# ---------- 大件（section_up / remnant / landed）状态机 ----------
#
# 生命周期与阶段五 tower4 的块体编排同构（采样→近地计划→触地
# 执行→强档额外批→再击），执行层换成逐碎片形状操作：
# - 计划：damage_gradient.make_plan（碎片描述由块体自身速度场
#   与逐片真实变换给出，强度 = predict_intensity 运动学预判）；
# - 执行：band 片逐片 piece_remove_frag + spawn_shard；
# - 裂分臂禁用：plan 的 split 结论一律不执行（grounding.
#   band_only_split）——大件只掉带与额外批，永不裂成楼层盒；
# - 再击：CollapseBody 的 impact_ex 回调（时刻确认 + 门控，
#   强度取撞击方采样速度，口径同阶段五），目标可为接地累积体。

func _new_piece(body: CollapseBody, kind: String) -> Dictionary:
	var st := {"body": body, "kind": kind, "planned": false,
		"executed": false, "phase": 0, "plan": {},
		"condemned": {},
		"touch_tick": -1, "plan_tick": -1, "rebreaks": 0,
		"extra_due": -1, "extra_body": null, "extra_src": "",
		"spawn_tick": _tick, "sampled_speed": 0.0, "sampled_tick": -100,
		"observed_peak": 0.0, "split_suppressed": false}
	_pieces[body] = st
	return st

## 逐片块体中某碎片的当前世界变换（视觉节点变换即真值——
## 并入接地体的碎片其局部变换不服从 rest 帧公式，必须走这条）
func _piece_frag_world_xf(body: CollapseBody, fid: int) -> Transform3D:
	var node := body.get_node_or_null("frag_%d" % fid) as Node3D
	if node == null:
		return body.global_transform
	return body.global_transform * node.transform

func _piece_frag_min_height(body: CollapseBody, fid: int) -> float:
	var xf := _piece_frag_world_xf(body, fid)
	var m := 1e9
	for cr in _frags[fid]["corners_rel"]:
		m = minf(m, (xf * (cr as Vector3)).y)
	return m

func _piece_field_fn(body: CollapseBody) -> Callable:
	return func(p: Vector3) -> Vector3:
		return _manager.body_field_velocity(body, p)

func _plan_piece(st: Dictionary, field_fn: Callable,
		forced_intensity := -1.0) -> void:
	var body: CollapseBody = st["body"]
	var rec := _manager.body_rec(body)
	var fids: Array = rec["frag_ids"]
	var samples := _manager.body_samples_world(body)
	var inten := _gradient.predict_intensity(samples, field_fn,
		body.global_position)
	if forced_intensity > 0.0:
		inten = forced_intensity
	var descs: Array = []
	var ent_min := _manager.body_min_height(body)
	for fid in fids:
		var rec2: Dictionary = _frags[int(fid)]
		var cxf := _piece_frag_world_xf(body, int(fid))
		var v: Vector3 = field_fn.call(cxf.origin)
		descs.append({"fid": int(fid), "kind": String(rec2["kind"]),
			"rest_pos": rec2["rest_pos"],
			"min_h": _piece_frag_min_height(body, int(fid)),
			"down_speed": maxf(0.0, -v.y)})
	var plan := _gradient.make_plan(descs, ent_min, inten, _rules)
	plan["extra_want"] = _gradient.extra_count(fids.size(), int(plan["tier"]))
	st["plan"] = plan
	st["planned"] = true
	st["plan_tick"] = _tick
	print("TOWER5CHECK PLAN body=", body.group_id,
		" tier=", int(plan["tier"]),
		" intensity=", snappedf(inten, 0.01),
		" band=", (plan["band"] as Array).size(), "/", fids.size(),
		" split=", bool(plan["split"]), " extra=", int(plan["extra_want"]))

func _frag_descs_for_body(body: CollapseBody) -> Array:
	var rec := _manager.body_rec(body)
	var descs: Array = []
	for fid in rec["frag_ids"]:
		var rec2: Dictionary = _frags[int(fid)]
		var cxf := _piece_frag_world_xf(body, int(fid))
		var v := _manager.body_field_velocity(body, cxf.origin)
		descs.append({"fid": int(fid), "kind": String(rec2["kind"]),
			"rest_pos": rec2["rest_pos"],
			"min_h": _piece_frag_min_height(body, int(fid)),
			"down_speed": maxf(0.0, -v.y)})
	return descs

## 从逐片块体释放一片为 debris（位置/速度取碎片当前真值）
func _piece_release_frag(body: CollapseBody, fid: int,
		scatter_spd: float) -> void:
	var rec3: Dictionary = _frags[fid]
	var cxf := _piece_frag_world_xf(body, fid)
	_dust_convert(to_local(cxf.origin), fid)
	var cv3 := _manager.body_field_velocity(body, cxf.origin)
	var out_dir := Vector3(cxf.origin.x - body.global_position.x, 0.0,
		cxf.origin.z - body.global_position.z)
	if out_dir.length() < 0.2:
		out_dir = Vector3(_rng.randf_range(-1.0, 1.0), 0.0,
			_rng.randf_range(-1.0, 1.0))
	out_dir = out_dir.normalized()
	var vel := cv3 + out_dir * scatter_spd 		+ Vector3.UP * _rng.randf_range(0.2, 0.7)
	_manager.piece_remove_frag(body, fid)
	_manager.spawn_shard(fid,
		cxf * Transform3D(Basis.IDENTITY, -(rec3["rest_pos"] as Vector3)),
		vel, body.angular_velocity + Vector3(
			_rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.5, 0.5),
			_rng.randf_range(-0.5, 0.5)))

## 执行块体损伤计划（碎裂带 + 强档额外批排期；裂分禁用）。
## src: "impact"（触地）或 "restrike"（被砸再破碎）。
func _exec_plan(st: Dictionary, src: String) -> void:
	st["executed"] = true
	st["phase"] = 2
	var body: CollapseBody = st["body"]
	var plan: Dictionary = st["plan"]
	# 定罪结算（修正 F1）：计划执行前先把本件已定罪的接触区
	# 碎片垮落出来，裂分/选带都在结算后的实际构成上进行。
	_convert_condemned(body)
	# 修正 F3（件内键失效）：分离体的定稿计划允许裂分时，先沿
	# 本件最弱键层裂成两个子体（见 _split_piece_jagged），本
	# 计划即被裂分消费——子体各自独立重新计划。谱系只裂一次。
	if bool(plan.get("split", false)) \
			and String(st["kind"]) == "section_up" \
			and not bool(st.get("split_done", false)):
		if _split_piece_jagged(st):
			st["executed"] = true
			st["phase"] = 2
			return
	# 修正 F2（执行时刻活选）：碎裂带不再执行计划时刻的快照
	# 选片——长件逐段落地时计划几何与执行几何相差悬殊（先触
	# 地的边缘选出的带覆盖不到后拍下的远端）。按定稿的 tier/
	# 强度在执行瞬间用活几何重选带，与额外批「必须执行时刻
	# 活选」的既有先例（阶段四）统一。tier 由强度经同一
	# impact_tier 复算、与定稿值一致。
	var live := _gradient.make_plan(_frag_descs_for_body(body),
		_manager.body_min_height(body), float(plan["intensity"]), _rules)
	plan["band"] = live["band"]
	plan["band_target"] = int(live.get("band_target", 0))
	# 带短缺补齐（本轮修正 F2b）：执行几何下候选被高度/深度门
	# 槛饿死时（长件斜挂半空执行计划是常态），实选数常低于档
	# 位目标——差额并入额外批，在本体落定后按活几何补选（额
	# 外批本就是为「执行时刻几何与计划不符」设的第二阶段，此
	# 处把它的数量口径从 tier≥2 的固定 7% 推广为「带目标短缺
	# 额与原额外额取大」）。占比/门槛/档位均未动。
	var shortfall := int(plan["band_target"]) - (live["band"] as Array).size()
	if shortfall > int(plan.get("extra_want", 0)):
		plan["extra_want"] = shortfall
	var band: Array = plan["band"]
	if bool(plan.get("split", false)):
		st["split_suppressed"] = true
		print("TOWER5CHECK SPLIT_SUPPRESSED body=", body.group_id,
			" (band_only_split: 大件不裂成块)")
	var ent_h_pre := _manager.entity_min_height(
		_manager.body_rec(body)["frag_ids"], body.global_transform)
	var spd := 0.65 * (0.5 + float(plan["intensity"]) / 10.0)
	for fid in band:
		var f := int(fid)
		if not _release_h.has(f):
			_release_h[f] = ent_h_pre
		_band_audit.append({"fid": f,
			"h": _piece_frag_min_height(body, f),
			"extra": false, "src": src})
		_mark_cause("damage_band")
		_piece_release_frag(body, f, spd * _rng.randf_range(0.4, 1.3))
	var extra_want := int(plan.get("extra_want", 0))
	if extra_want > 0:
		st["phase"] = 1
		st["extra_due"] = _tick + int(_params["impact"]["extra_delay_ticks"])
		st["extra_body"] = body
		st["extra_src"] = src
	_events.append({"tick": _tick, "type": "plan_exec", "src": src,
		"body": body.group_id, "tier": int(plan["tier"]),
		"intensity": float(plan["intensity"]), "band": band.size()})
	print("TOWER5CHECK PLAN_EXEC body=", body.group_id, " src=", src,
		" t=", snappedf(float(_tick) / 60.0, 0.01),
		" tier=", int(plan["tier"]),
		" intensity=", snappedf(float(plan["intensity"]), 0.01),
		" debris=", band.size())

## 阶段 B：强档块体躺稳后从其贴地侧再掉一批（活选，阶段四口径）。
func _exec_extra(st: Dictionary) -> void:
	st["phase"] = 2
	var target := st["extra_body"] as CollapseBody
	if target == null or not is_instance_valid(target):
		return
	var plan: Dictionary = st["plan"]
	var want := int(plan.get("extra_want", 0))
	if want <= 0:
		return
	var rec := _manager.body_rec(target)
	var cands: Array = []
	for fid in rec["frag_ids"]:
		var kind := String(_frags[int(fid)]["kind"])
		if kind in ["wall", "glass", "slab"]:
			cands.append({"fid": int(fid),
				"min_h": _piece_frag_min_height(target, int(fid))})
	var shed := _gradient.pick_extra(cands, want)
	if shed.is_empty():
		return
	var ent_h_pre := _manager.entity_min_height(rec["frag_ids"],
		target.global_transform)
	var spd := 0.65 * (0.5 + float(plan["intensity"]) / 10.0)
	for fid in shed:
		var f := int(fid)
		if not _release_h.has(f):
			_release_h[f] = ent_h_pre
		_band_audit.append({"fid": f,
			"h": _piece_frag_min_height(target, f),
			"extra": true, "src": String(st.get("extra_src", "impact"))})
		_mark_cause("extra_batch")
		_piece_release_frag(target, f, spd * _rng.randf_range(0.4, 1.3))
	print("TOWER5CHECK PLAN_EXTRA body=", target.group_id,
		" t=", snappedf(float(_tick) / 60.0, 0.01), " shed=", shed.size())

# ---------- 冲击回调（时刻确认 / 观测 / 再击触发） ----------

func _on_composite_touch(other: Node, self_body: CollapseBody) -> void:
	var st: Dictionary = _pieces.get(self_body, {})
	if st.is_empty() or int(st["touch_tick"]) >= 0:
		return
	if other is StaticBody3D and (other as StaticBody3D).collision_layer & 1 != 0:
		st["touch_tick"] = _tick
	elif other is RigidBody3D and bool((other as RigidBody3D).get_meta("landed", false)):
		st["touch_tick"] = _tick

func _on_body_impact_ex(body: CollapseBody, speed: float, other: Object,
		_wp: Vector3) -> void:
	var st: Dictionary = _pieces.get(body, {})
	if not st.is_empty():
		st["observed_peak"] = maxf(float(st["observed_peak"]), speed)
		if int(st["touch_tick"]) < 0 and other is StaticBody3D:
			st["touch_tick"] = _tick
		# 冲击尘：大件撞击静态世界（地面/静止体）才扬尘，
		# 量由模块按 √(质量×速度) 折算；纯表现、不回写。
		# 触发口径 = 速度 ≥3 m/s + 每体 45 tick 冷却：逐接触
		# 回调全量触发实测把粒子预算挤占殆尽（单塔 84 爆
		# 发、转换尘反被丢弃）；改按首次触地门控又被接触信
		# 号抢先置 touch_tick 误杀（只剩 1 次）——速度门 +
		# 独立冷却账才对得上「主砸落扬尘、弹跳零星」的画面。
		if _dustfx != null and other is StaticBody3D and speed >= 3.0:
			var last_dust := int(st.get("dust_impact_tick", -100000))
			if _tick - last_dust >= 45:
				st["dust_impact_tick"] = _tick
				_dustfx.emit_impact(to_local(_wp), body.mass, speed)
	# 连锁第二环：other 是已落地且已结算的块体、body 是撞击方
	if other is CollapseBody and not st.is_empty():
		var tst: Dictionary = _pieces.get(other, {})
		if not tst.is_empty() and bool(tst["executed"]) \
				and _manager.is_landed(other as CollapseBody):
			var striker_speed := speed
			if _tick - int(st["sampled_tick"]) <= 6 \
					and float(st["sampled_speed"]) > 0.0:
				striker_speed = float(st["sampled_speed"])
			if _rules.restrike_ok(striker_speed, body.mass,
					(other as CollapseBody).mass, int(tst["rebreaks"])):
				tst["rebreaks"] = int(tst["rebreaks"]) + 1
				var target := other as CollapseBody
				if target.freeze:
					target.freeze = false
					target.sleeping = false
				var descs := _frag_descs_for_body(target)
				var inten := striker_speed
				var plan := _gradient.make_plan(descs,
					_manager.body_min_height(target), inten, _rules)
				plan["extra_want"] = 0
				tst["plan"] = plan
				tst["planned"] = true
				_events.append({"tick": _tick, "type": "restrike",
					"target": target.group_id, "striker": body.group_id,
					"intensity": inten})
				print("TOWER5CHECK RESTRIKE target=", target.group_id,
					" striker=", body.group_id,
					" t=", snappedf(float(_tick) / 60.0, 0.01),
					" intensity=", snappedf(inten, 0.01))
				_exec_plan(tst, "restrike")

func _step_pieces() -> void:
	var contact_h := float(_params["impact"]["contact_h_m"])
	var timeout := int(_params["impact"]["plan_timeout_ticks"])
	for body in _pieces.keys():
		var st: Dictionary = _pieces[body]
		if not is_instance_valid(body):
			continue
		var b := body as CollapseBody
		if String(st["kind"]) == "landed":
			continue  # 接地累积体只作再击目标，不自走计划
		# 定罪结算（修正 F1）：本体落定后垮落已开裂的接触区碎片
		if _manager.is_landed(b):
			_convert_condemned(b)
		if not _manager.is_landed(b) and _tick % 3 == 0:
			st["sampled_speed"] = _manager.body_lowest_band_speed(b)
			st["sampled_tick"] = _tick
		if not bool(st["planned"]):
			if _manager.body_min_height(b) <= contact_h:
				_plan_piece(st, _piece_field_fn(b))
				st["peak_intensity"] = float(st["plan"].get("intensity", 0.0))
		elif not bool(st["executed"]) and int(st["phase"]) == 0:
			# 峰值跟踪：大件分离初期最低点擦地、质心尚高，按
			# 当时速度场定的强度系统性偏低；块体的主要撞击在
			# 其质心落地时。执行前持续以当前运动学状态复算预
			# 测强度并记峰值，落定后按峰值定稿计划（选片用执
			# 行时刻的活几何）。全程纯运动学量，接触信号只给
			# 执行时刻的门控（纪律同阶段四/五）。
			if _tick % 3 == 0:
				var inten_now := _gradient.predict_intensity(
					_manager.body_samples_world(b), _piece_field_fn(b),
					b.global_position)
				st["peak_intensity"] = maxf(
					float(st.get("peak_intensity", 0.0)), inten_now)
				st["last_intensity"] = inten_now
			var touched := int(st["touch_tick"]) >= 0
			var peak := float(st.get("peak_intensity", 0.0))
			var now_i := float(st.get("last_intensity", peak))
			var slammed := touched and peak > 2.0 \
				and now_i <= 0.5 * peak
			var settled := b.linear_velocity.length() < 0.8 \
				and b.angular_velocity.length() < 0.25
			var hard_cap := touched \
				and _tick - int(st["touch_tick"]) > 200
			var no_touch_timeout := not touched \
				and _tick - int(st["plan_tick"]) >= timeout
			if slammed or (touched and settled) or hard_cap \
					or no_touch_timeout:
				if peak > float(st["plan"].get("intensity", 0.0)) * 1.3:
					print("TOWER5CHECK PLAN_FINALIZE body=", b.group_id,
						" intensity ", snappedf(float(st["plan"].get("intensity", 0.0)), 0.01),
						" -> peak ", snappedf(peak, 0.01))
					_plan_piece(st, _piece_field_fn(b), peak)
				_exec_plan(st, "impact")
		elif int(st["phase"]) == 1:
			var lo := st["extra_body"] as CollapseBody
			if lo == null or not is_instance_valid(lo):
				st["phase"] = 2
				continue
			var settled2 := _manager.body_min_height(lo) <= 0.45 \
				and lo.linear_velocity.length() < 1.5 \
				and lo.angular_velocity.length() < 0.8
			if settled2 or _tick >= int(st["extra_due"]):
				_exec_extra(st)

# ---------- 时间线 ----------

func _physics_process(_delta: float) -> void:
	var us0 := Time.get_ticks_usec()
	_tick += 1
	var dt := 1.0 / 60.0
	_theta_prev = _theta
	if _role != "passive":
		if _run_cfg().has("demolition"):
			_demo_step()
		elif _tick == T_BLAST and not cfg_use_eventbus:
			_do_blast()
	# 求解器步进只在站立/倾斜相（分工口径同阶段五）
	var newly: Array = []
	if _mode in ["idle", "pre", "creep", "pre_pancake"]:
		newly = _solver.tick_damage(dt, float(_tick) / 60.0)
	for n in newly:
		_solver_fail_events.append(n)
		print("TOWER5CHECK SOLVER_FAIL ", n)
		_graph.mark_column_destroyed(String(n["line"]), int(n["floor"]))
		var uid := "col_%s_%d" % [String(n["line"]), int(n["floor"])]
		if _graph.units.has(uid):
			for fid in _graph.units[uid]["shard_ids"]:
				_release_shard_now(int(fid), Vector3(0, -0.2, 0),
					Vector3.ZERO, "solver_fail")
	_tick_grace()
	match _mode:
		"pre":
			if _tick >= _creep_start:
				_mode = "creep"
				print("TOWER5CHECK creep start t=",
					snappedf(float(_tick) / 60.0, 0.01),
					" (no crush_zone: contact system replaces it)")
		"pre_pancake":
			if _tick >= _creep_start:
				_mode = "pancake"
				print("TOWER5CHECK pancake start t=",
					snappedf(float(_tick) / 60.0, 0.01),
					" (vertical sink, crush band reuses _contact_step)")
		"pancake":
			_pancake_step(dt)
		"creep":
			var ct := clampf(float(_tick - _creep_start) / float(CREEP_TICKS), 0.0, 1.0)
			_theta = THETA0 * (ct * ct * (3.0 - 2.0 * ct))
			_omega = (_theta - _theta_prev) / dt
			# 枢轴变换是本塔局部数学，必须写 local transform：
			# 写 global 会丢掉塔根在多实例场景（街区/连锁）中的
			# 平移偏移——第十三轮取证坐实：creep 首 tick 枢轴
			# （含 AnimatableBody 代理与全部结构视觉）按偏移量
			# 瞬移到世界原点，且代理的瞬移速度场（偏移×60/s）
			# 把贴结构静置的碎片以数百 m/s 弹射出界。单塔场景
			# 塔根在原点，local 与 global 逐字等价、行为不变。
			_pivot_node.transform = _pivot_xform()
			if ct >= 1.0:
				_mode = "fall"
				print("TOWER5CHECK fall start t=",
					snappedf(float(_tick) / 60.0, 0.01),
					" theta0_deg=", snappedf(rad_to_deg(_theta), 0.01))
		"fall":
			_fall_step(dt)
	_step_pieces()
	_step_piece_crush()
	_manager.tick_update(_tick)
	if _fall_end_tick > 0 and _refreeze_passes < 2 \
			and _tick >= _fall_end_tick + 300 + _refreeze_passes * 180:
		var nf := _manager.refreeze_settled()
		_refreeze_passes += 1
		print("TOWER5CHECK refreeze pass=", _refreeze_passes, " frozen=", nf,
			" t=", snappedf(float(_tick) / 60.0, 0.01))
	if _tick % 15 == 0:
		_active_peak = maxi(_active_peak, _manager.active_count())
	if _flash_t > 0.0:
		_flash_t = maxf(0.0, _flash_t - 0.09)
		_flash.light_energy = 16.0 * _flash_t
	_shake *= 0.93
	_apply_camera(_tick)
	if _tick == _t_end and not _done:
		_done = true
		_final_report()
	_script_us.append(Time.get_ticks_usec() - us0)

## 翻倒单步：先触地（碎片级渐进压碎，地面事实优先），再监视
## 截面；质量账变化 >2% 或截面失效后重算摆系数。
func _fall_step(dt: float) -> void:
	_delta_prev = _delta
	_omega += _k_fall * sin(_theta) * dt
	_theta = minf(_theta + _omega * dt,
		deg_to_rad(float(_params["kinematics"]["theta_cap_deg"])))
	_update_delta()
	_delta_vel = (_delta - _delta_prev) / dt
	_pivot_node.transform = _pivot_xform()	# local 写入（同 creep 处注）
	_contact_step(dt)
	# 全集穿地抽查（每 15 tick，闭式高度）
	if _tick % 15 == 0:
		for fid in _frag_order:
			var rec: Dictionary = _frags[fid]
			if String(rec["state"]) != "structure":
				continue
			var h := _frag_h_at(rec, _theta)
			if h < 0.0:
				_kin_pen_max = maxf(_kin_pen_max, -h)
	# K 重算（质量损失 >2%）
	var tot := _graph.mass_of_stories(int(_comp["lo"]), int(_comp["hi"]))
	if _k_mass_mark > 0.0 and tot < _k_mass_mark * 0.98:
		_recompute_k()
	# 截面监视
	var alpha := _k_fall * sin(_theta)
	var res := _monitor.evaluate(int(_comp["lo"]), int(_comp["hi"]),
		_theta, alpha, _lean_n)
	_ratio_low = 0.0
	for sec in res["sections"]:
		if int(sec["cut"]) == int(_comp["lo"]) + 1:
			_ratio_low = float(sec["ratio"])
	if float(res["max_ratio"]) > _ratio_peak:
		_ratio_peak = float(res["max_ratio"])
		_ratio_peak_cut = int(res["max_cut"])
		_ratio_peak_theta = rad_to_deg(_theta)
	if _tick % 30 == 0:
		_ratio_trace.append({"tick": _tick,
			"theta_deg": snappedf(rad_to_deg(_theta), 0.01),
			"max_ratio": snappedf(float(res["max_ratio"]), 0.001),
			"max_cut": int(res["max_cut"]),
			"ratio_low": snappedf(_ratio_low, 0.001),
			"comp": [int(_comp["lo"]), int(_comp["hi"])]})
	var evs := _rules.section_events(res, _failed_cuts)
	if not evs.is_empty():
		var best: Dictionary = evs[0]
		for e in evs:
			if float(e["ratio"]) > float(best["ratio"]):
				best = e
		_section_break_jagged(int(best["cut"]))
	# 翻倒收尾：转角到位或结构清空 → 残余整体转残体大件
	var remaining := 0
	for fid in _frag_order:
		if String(_frags[fid]["state"]) == "structure":
			remaining += 1
	if remaining == 0 or _theta >= deg_to_rad(88.0):
		_release_remaining_as_piece(int(_comp["lo"]))
		_mode = "settle"
		_fall_end_tick = _tick
		print("TOWER5CHECK fall complete t=",
			snappedf(float(_tick) / 60.0, 0.01),
			" theta_final_deg=", snappedf(rad_to_deg(_theta), 0.01),
			" axis_above_ground_deg=",
			snappedf(90.0 - rad_to_deg(_theta), 0.01),
			" remaining_structure_frags=", remaining)

## 坐塌单步：沉降积分（净加速度 + 速度封顶）→ 枢轴竖直通
## 道写变换 → 评估集按高度推进 → 触地系统逐片转换（与翻
## 倒共用 _contact_step，模式分支见彼处）。收尾：结构清空
## （全部经压碎带转换）直接 settle；沉降走完全高仍有残余
## 的兜底整体转残体大件（常态下压碎带会先清空结构，此路
## 径只防未达阈值的片随沉降过冲）。
func _pancake_step(dt: float) -> void:
	_sink_vel = minf(_sink_vel + PANCAKE_ACCEL * dt, PANCAKE_VMAX)
	_sink += _sink_vel * dt
	_delta_vel = -_sink_vel
	_pivot_node.transform = _pivot_xform()
	# 沉降尘：本 tick 沉降体积（基座面积 × 沉降距离）持续涌尘
	if _dustfx != null:
		var fp: Array = _building_meta.get("footprint", [6.0, 6.0])
		_dustfx.note_settle(Vector3.ZERO,
			0.5 * maxf(float(fp[0]), float(fp[1])) + 0.4,
			float(fp[0]) * float(fp[1]) * _sink_vel * dt)
	while _pancake_ptr < _pancake_watch.size() \
			and float(_pancake_watch[_pancake_ptr][0]) - _sink \
				<= PANCAKE_LEAD_M:
		_watch[int(_pancake_watch[_pancake_ptr][1])] = true
		_pancake_ptr += 1
	_watch_max = maxi(_watch_max, _watch.size())
	_contact_step(dt)
	var remaining := 0
	for fid in _frag_order:
		if String(_frags[fid]["state"]) == "structure":
			remaining += 1
	if remaining == 0:
		_mode = "settle"
		_fall_end_tick = _tick
		print("TOWER5CHECK pancake complete t=",
			snappedf(float(_tick) / 60.0, 0.01),
			" sink_m=", snappedf(_sink, 0.01),
			" (structure fully converted via crush band)")
	elif _sink >= _pancake_h + 1.0:
		_release_remaining_as_piece(int(_comp["lo"]))
		_mode = "settle"
		_fall_end_tick = _tick
		print("TOWER5CHECK pancake complete (sink exhausted) t=",
			snappedf(float(_tick) / 60.0, 0.01),
			" sink_m=", snappedf(_sink, 0.01),
			" remaining_structure_frags=", remaining)

# ---------- 终局报告 ----------

func _release_h_bins() -> Dictionary:
	var bins := {"le0.3": 0.0, "le1.0": 0.0, "le3.0": 0.0, "gt3": 0.0}
	var tot := 0.0
	for fid in _release_h.keys():
		var h := float(_release_h[fid])
		var m := float(_frags[int(fid)]["mass"])
		tot += m
		if h <= 0.3:
			bins["le0.3"] = float(bins["le0.3"]) + m
		elif h <= 1.0:
			bins["le1.0"] = float(bins["le1.0"]) + m
		elif h <= 3.0:
			bins["le3.0"] = float(bins["le3.0"]) + m
		else:
			bins["gt3"] = float(bins["gt3"]) + m
	bins["total_kg"] = tot
	bins["frags"] = _release_h.size()
	return bins

func _final_report() -> void:
	# 释放高度补账：仍在块体/接地体中、从未单独解体的碎片，
	# 按其载体当前实体最低点记账
	var carrier_h := {}
	var tear_fids := {}
	for e in _tear_audit:
		tear_fids[int(e["fid"])] = true
	for fid in _frag_order:
		if _release_h.has(fid) or _early_released.has(fid) or tear_fids.has(fid):
			continue
		var rec: Dictionary = _frags[fid]
		if String(rec["state"]) != "composite":
			continue
		var carrier: Object = rec["carrier"]
		if not carrier_h.has(carrier):
			var cb := carrier as CollapseBody
			carrier_h[carrier] = _manager.entity_min_height(
				_manager.body_rec(cb)["frag_ids"], cb.global_transform) \
				if is_instance_valid(cb) else 0.0
		_release_h[fid] = float(carrier_h[carrier])
	var in_struct := 0
	for fid in _frag_order:
		if String(_frags[fid]["state"]) == "structure":
			in_struct += 1
	print("TOWER5CHECK FINALE run=", _run, " profile=", _profile)
	print("TOWER5CHECK FINALE released_by_cause=", _released_by_cause)
	print("TOWER5CHECK FINALE solver_failed=", _solver.failed_segments())
	print("TOWER5CHECK FINALE unreleased_kinematic=", in_struct)
	if _dustfx != null:
		print("DUST17 stats=", _dustfx.stats())
	print("TOWER5CHECK FINALE contact_stats evals=", _eval_total,
		" total_ms=", snappedf(float(_contact_us) / 1000.0, 0.01),
		" watch_max=", _watch_max, " grounded_peak=", _grounded_peak,
		" grounded_events=", _grounded_events,
		" merges=", _merges, " kin_pen_max_m=", snappedf(_kin_pen_max, 0.001),
		" delta_max_m=", snappedf(_delta_max, 0.001))
	var rhb := _release_h_bins()
	var rh_tot := float(rhb["total_kg"])
	print("TOWER5CHECK FINALE release_height_audit bins_kg=", rhb,
		" pct_le1.0=", snappedf(100.0 * (float(rhb["le0.3"]) + float(rhb["le1.0"])) / maxf(rh_tot, 0.1), 0.1),
		" pct_gt3=", snappedf(100.0 * float(rhb["gt3"]) / maxf(rh_tot, 0.1), 0.2))
	# 断口剥落单列
	var bs_mass := 0.0
	var bs_max := 0.0
	for e in _break_shed_audit:
		bs_mass += float(_frags[int(e["fid"])]["mass"])
		bs_max = maxf(bs_max, float(e["h"]))
	print("TOWER5CHECK FINALE break_shed n=", _break_shed_audit.size(),
		" mass_t=", snappedf(bs_mass / 1000.0, 1), " max_h=",
		snappedf(bs_max, 0.01))
	# 撕裂单列
	var tr_mass := 0.0
	var tr_max := 0.0
	for e in _tear_audit:
		tr_mass += float(_frags[int(e["fid"])]["mass"])
		tr_max = maxf(tr_max, float(e["h"]))
	print("TOWER5CHECK FINALE tear_audit n=", _tear_audit.size(),
		" mass_t=", snappedf(tr_mass / 1000.0, 1), " max_h=",
		snappedf(tr_max, 0.01))
	# 碎裂带单列
	var band_mass := 0.0
	var band_max := 0.0
	var band_gt3 := 0
	for e in _band_audit:
		band_mass += float(_frags[int(e["fid"])]["mass"])
		band_max = maxf(band_max, float(e["h"]))
		if float(e["h"]) > 3.0:
			band_gt3 += 1
	print("TOWER5CHECK FINALE band_audit n=", _band_audit.size(),
		" mass_t=", snappedf(band_mass / 1000.0, 0.1),
		" max_h=", snappedf(band_max, 0.01), " gt3_count=", band_gt3)
	# 存活块体清单（含接地累积体与残体）
	var segs: Array = []
	for body in _manager.bodies:
		if not is_instance_valid(body) or not (body is CollapseBody):
			continue
		var cb := body as CollapseBody
		var rec := _manager.body_rec(cb)
		if rec.is_empty() or (rec["frag_ids"] as Array).is_empty():
			continue
		segs.append({"level": cb.level, "group": cb.group_id,
			"frags": (rec["frag_ids"] as Array).size(), "mass_kg": cb.mass,
			"pos": cb.global_position})
	segs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["frags"]) > int(b["frags"]))
	print("TOWER5CHECK FINALE surviving_pieces=", segs)
	# 逐 story 去向（本轮主验收账：不再有「整层成块」一项，
	# 去向只有 结构内/接地体/大件/独立 debris 四类）
	for s in _graph.stories_count:
		var landed := 0
		var piece := 0
		var indiv := 0
		var total := 0
		var stru := 0
		for fid in _frag_order:
			var rec: Dictionary = _frags[fid]
			if int(rec["story"]) != s:
				continue
			total += 1
			match String(rec["state"]):
				"composite":
					if rec["carrier"] == _landed_main:
						landed += 1
					else:
						piece += 1
				"body":
					indiv += 1
				"structure":
					stru += 1
		print("TOWER5CHECK FINALE story=", s, " total=", total,
			" landed=", landed, " piece=", piece, " individual=", indiv,
			" structure=", stru)
	print("TOWER5CHECK FINALE events=", _events)
	print("TOWER5CHECK FINALE ratio_peak=", snappedf(_ratio_peak, 0.001),
		" at_cut=", _ratio_peak_cut, " theta_deg=",
		snappedf(_ratio_peak_theta, 0.01))
	print("TOWER5CHECK FINALE ratio_trace=", _ratio_trace)
	print("TOWER5CHECK FINALE monitor evals=", _monitor.eval_count,
		" rebuilds=", _monitor.rebuild_count,
		" total_ms=", snappedf(float(_monitor.eval_total_us) / 1000.0, 0.01),
		" avg_us=", snappedf(float(_monitor.eval_total_us) / maxf(float(_monitor.eval_count), 1.0), 0.1),
		" max_us=", _monitor.eval_max_us)
	_pen_audit = PenAudit.audit(_manager.collect_unit_boxes())
	print("TOWER5CHECK FINALE pen_audit=", _pen_audit)
	var moving := 0
	for body in _manager.bodies:
		if is_instance_valid(body):
			var b := body as RigidBody3D
			if not b.freeze and (b.linear_velocity.length() > 0.2
					or b.angular_velocity.length() > 0.25):
				moving += 1
	print("TOWER5CHECK FINALE active_peak=", _active_peak,
		" refrozen=", _manager.refrozen_total, " still_moving=", moving,
		" theta_final_deg=", snappedf(rad_to_deg(_theta), 0.01),
		" axis_above_ground_deg=", snappedf(90.0 - rad_to_deg(_theta), 0.01))
	print("TOWER5CHECK FINALE perf=", _manager.perf_snapshot())
	if not _in_structure_at_first_contact.is_empty():
		print("TOWER5CHECK FINALE first_contact in_structure=",
			_in_structure_at_first_contact)
	_print_ground_table("final")
	if _run_cfg().has("demolition"):
		_demo_finale_metrics()

## 拆迁档终局指标（§5 测试一）：终局全碎片质量质心位移方向
## vs 目标方向的夹角误差、半径 18m containment、残骸计数对
## 账（按状态计数 + 簇内/队列单列，总数必须等于碎片总数）。
## 碎片世界位置一律走 body_manager.frag_world_xf（合并簇内
## 碎片取其簇下视觉节点变换），代表点 = 碎片静止原点。
func _demo_finale_metrics() -> void:
	var spec: Dictionary = _run_cfg()["demolition"]
	var td: Array = spec["target_dir"]
	var target := Vector2(float(td[0]), float(td[1])).normalized()
	var pxf := _pivot_xform()
	var tot := 0.0
	var com := Vector3.ZERO
	var inside := 0.0
	var states := {}
	var merged := 0
	for fid in _frag_order:
		var rec: Dictionary = _frags[fid]
		var m := float(rec["mass"])
		var st := String(rec["state"])
		states[st] = int(states.get(st, 0)) + 1
		if st == "body" and bool(rec.get("merged", false)):
			merged += 1
		var p: Vector3 = _manager.frag_world_xf(fid, pxf).origin
		com += p * m
		tot += m
		if Vector2(p.x, p.z).length() <= 18.0:
			inside += m
	com /= maxf(tot, 0.001)
	var disp := Vector2(com.x, com.z) - Vector2(_com0.x, _com0.z)
	var err_txt := "n/a"
	if disp.length() > 0.05:
		err_txt = str(snappedf(rad_to_deg(acos(clampf(
			disp.normalized().dot(target), -1.0, 1.0))), 0.01))
	var counted := 0
	for k in states.keys():
		counted += int(states[k])
	print("TOWER5CHECK DEMO_FINALE target_dir=", target,
		" com_initial=", _com0, " com_final=", com,
		" displacement_xz=", disp,
		" disp_len_m=", snappedf(disp.length(), 0.01),
		" dir_error_deg=", err_txt,
		" containment18_pct=", snappedf(100.0 * inside / maxf(tot, 0.1), 0.1),
		" states=", states, " in_clusters=", merged,
		" held_in_queue=", int(_manager.perf_snapshot().get(
			"held_current", 0)),
		" frags_counted=", counted, " frags_total=", _frag_order.size(),
		" reconciled=", counted == _frag_order.size())

# ---------- 连锁实验接口（阶段七；协调器 tower6_chain 调用） ----------
#
# 全部坐标约定：带 local 的是本塔局部系（塔根在场景中的平移
# 由协调器负责换算）；世界系量由本实例按 global_transform 给出。

func chain_state() -> Dictionary:
	return {"mode": _mode, "tick": _tick, "done": _done,
		"decision": String(_decision.get("mode", "")),
		"kind": _collapse_kind}

func chain_active_count() -> int:
	return _manager.active_count() if _manager else 0

## 本栋世界 AABB（按自身平面/层数，街区协调器用；chain_
## world_aabb 是整体塔的固定值、层数不同栋不适用）。
func district_world_aabb() -> AABB:
	var fp: Array = _building_meta.get("footprint", [6.0, 6.0])
	var floors := int(_building_meta.get("floors", 8))
	var pitch := float(_building_meta.get("pitch", 3.0))
	var o := global_transform.origin
	return AABB(o + Vector3(-float(fp[0]) * 0.5 - 0.3, 0.0,
		-float(fp[1]) * 0.5 - 0.3),
		Vector3(float(fp[0]) + 0.6, floors * pitch + 0.6,
			float(fp[1]) + 0.6))

## 街区空袭落账（修正轮街区档）：与盒子局同一公式的输入
## （协调器已算好 E 与 R_kill），落账走本场景既有账本——
## story 0..1 墙单元按 _blast_shards 在 R_kill 内释放（物理
## 开洞 + 质量记账），柱按 params 的平面规则击毁（平面距
## ≤ R_kill、层在 floors_killed 内；kill_segment + 碎片径向
## 脱离，同 _do_blast 口径）。仅当有柱实际击毁且本栋仍站立
## （idle）时才调 chain_evaluate 判定（与盒子局修正后的门控
## 一致：墙扣账单独不触发判定；已进入倾倒的不重复判定）。
func district_apply_blast(local_xz: Vector2, r_kill: float,
		floors_killed: Array, dir: Vector3) -> Dictionary:
	var center := Vector3(local_xz.x, 1.2, local_xz.y)
	var wall_units: Array = []
	for uid in _graph.units.keys():
		var info: Dictionary = _graph.units[uid]
		if String(info["type"]) == "wall" and int(info["story"]) <= 1:
			wall_units.append(uid)
	var nw := _blast_shards(wall_units, center, r_kill, 6.5, dir,
		"blast_wall")
	var killed: Array = []
	for uid in _graph.units.keys():
		var info: Dictionary = _graph.units[uid]
		if String(info["type"]) != "column":
			continue
		if not floors_killed.has(int(info["floor"])):
			continue
		var cpos: Vector3 = info["pos"]
		if Vector2(cpos.x, cpos.z).distance_to(local_xz) > r_kill:
			continue
		_solver.kill_segment(String(info["line"]), int(info["floor"]),
			"airstrike", float(_tick) / 60.0)
		_graph.mark_column_destroyed(String(info["line"]),
			int(info["floor"]))
		killed.append(uid)
		for fid in info["shard_ids"]:
			var rec: Dictionary = _frags[int(fid)]
			var radial: Vector3 = (rec["rest_pos"] as Vector3) - center
			radial.y = 0.0
			radial = radial.normalized() if radial.length() > 0.05 \
				else Vector3.ZERO
			_release_shard_impulse(int(fid), radial * 2.6
				+ Vector3.UP * 0.7, "blast_column")
	var decision: Dictionary = {}
	if not killed.is_empty() and _mode == "idle":
		decision = chain_evaluate(center)
	_events.append({"tick": _tick, "type": "airstrike_blast",
		"r_kill": snappedf(r_kill, 0.01), "cols": killed,
		"wall_shards": nw})
	print("TOWER5CHECK AIRSTRIKE run=", _run,
		" t=", snappedf(float(_tick) / 60.0, 0.01),
		" r_kill=", snappedf(r_kill, 0.01), " cols_killed=", killed,
		" wall_shards=", nw, " decision=",
		String(decision.get("mode", "(not evaluated)")))
	# 爆点尘：本栋确有毁伤才扬（爆心在本塔局部系、与尘土同系）
	if _dustfx != null and (not killed.is_empty() or nw > 0):
		_dustfx.emit_blast(center, clampf(r_kill / 3.0, 0.5, 1.8))
	return {"cols_killed": killed.size(), "wall_shards": nw,
		"decision": decision}

func chain_world_aabb() -> AABB:
	var o := global_transform.origin
	return AABB(o + Vector3(-3.2, 0.0, -3.2), Vector3(6.4, 24.6, 6.4))

## 撞击方采样：动态大件（采样点 + 本体质量/线速度）与翻倒中
## 连通体的全部结构碎片（位置/场速度/质量）。debris 不在内
## （任务口径：碎片不算跨楼撞击体）。
func chain_strike_samples() -> Dictionary:
	var pieces: Array = []
	for body in _manager.bodies:
		if body is CollapseBody and is_instance_valid(body) \
				and not bool((body as CollapseBody).get_meta("consumed", false)):
			var cb := body as CollapseBody
			pieces.append({"mass": cb.mass, "lin_vel": cb.linear_velocity,
				"samples": _manager.body_samples_world(cb)})
	var frags: Array = []
	if _mode == "fall":
		var xf := _pivot_xform()
		# 世界位置须再过本实例的全局变换（街区/连锁场景中实例
		# 带平移偏移；第十二轮修正——此前漏了偏移，采样位置是
		# 局部系、与协调器的世界 AABB 错位）。速度场在纯平移
		# 下与坐标系无关，仍按局部点计算。
		var wxf := global_transform * xf
		for fid in _frag_order:
			var rec: Dictionary = _frags[fid]
			if String(rec["state"]) != "structure":
				continue
			var lpos: Vector3 = xf * (rec["rest_pos"] as Vector3)
			frags.append({"pos": wxf * (rec["rest_pos"] as Vector3),
				"vel": _field_velocity(lpos),
				"mass": float(rec["mass"])})
	return {"pieces": pieces, "frags": frags}

## 研磨转换：连通体碎片的世界位置已进入目标 AABB 的，逐片按
## 既有碎片级路径脱离为 debris（撞击面就地压碎，不许穿身而过）。
func chain_convert_intruding(aabb: AABB) -> Dictionary:
	var out := {"count": 0, "mass": 0.0}
	if _mode != "fall":
		return out
	# 世界系测试：与 chain_strike_samples 同口径（第十二轮
	# 坐标系修正，见彼处注释）。
	var xf := global_transform * _pivot_xform()
	var ids: Array = []
	var tot := 0.0
	for fid in _frag_order:
		var rec: Dictionary = _frags[fid]
		if String(rec["state"]) != "structure":
			continue
		var pos: Vector3 = xf * (rec["rest_pos"] as Vector3)
		if aabb.has_point(pos):
			ids.append(fid)
			tot += float(rec["mass"])
	for fid in ids:
		_spawn_debris_from_structure(int(fid), "chain_grind", 0.4)
	out["count"] = ids.size()
	out["mass"] = tot
	return out

## 跨楼损伤落账：撞击区（局部系球域）内的墙碎片按定向爆破口
## 径释放、柱段按求解器 kill 落账——与 _do_blast 同一套账本，
## 只是触发源换成邻楼撞击。返回落账摘要。
func chain_apply_damage(local_center: Vector3, radius: float,
		dir: Vector3) -> Dictionary:
	var wall_units: Array = []
	for uid in _graph.units.keys():
		if String(_graph.units[uid]["type"]) == "wall":
			wall_units.append(uid)
	var nw := _blast_shards(wall_units, local_center, radius, 6.5,
		dir, "chain_wall")
	var killed: Array = []
	for uid in _graph.units.keys():
		var info: Dictionary = _graph.units[uid]
		if String(info["type"]) != "column":
			continue
		var cpos: Vector3 = info["pos"]
		if cpos.distance_to(local_center) > radius:
			continue
		_solver.kill_segment(String(info["line"]), int(info["floor"]),
			"chain_impact", float(_tick) / 60.0)
		_graph.mark_column_destroyed(String(info["line"]), int(info["floor"]))
		killed.append(uid)
		for fid in info["shard_ids"]:
			var rec: Dictionary = _frags[int(fid)]
			var radial: Vector3 = (rec["rest_pos"] as Vector3) - local_center
			radial.y = 0.0
			radial = radial.normalized() if radial.length() > 0.05 else Vector3.ZERO
			_release_shard_impulse(int(fid),
				radial * 2.6 + Vector3.UP * 0.7, "chain_column")
	_events.append({"tick": _tick, "type": "chain_damage",
		"center": local_center, "radius": snappedf(radius, 0.01),
		"wall_shards": nw, "columns": killed})
	print("TOWER5CHECK CHAIN_DAMAGE run=", _run,
		" t=", snappedf(float(_tick) / 60.0, 0.01),
		" center=", local_center, " radius=", snappedf(radius, 0.01),
		" wall_shards=", nw, " columns_killed=", killed)
	_fx(local_center, 0.2)
	_print_ground_table("after_chain_damage")
	return {"wall_shards": nw, "columns": killed}

## 损伤落账后重跑求解器评估：TOPPLE 则按与爆破相同的武装路
## 径进入倾倒（creep 起点顺延到当前时刻 +30 tick）。
func chain_evaluate(focus_local: Vector3) -> Dictionary:
	_decision = _solver.lean_decision(Vector2(focus_local.x, focus_local.z))
	print("TOWER5CHECK CHAIN_DECISION run=", _run, " decision=", _decision)
	if String(_decision["mode"]) == "TOPPLE":
		_creep_start = _tick + 30
		_arm_decision(_decision)
	return _decision

# ---------- 机位 ----------

func _cam_pose(pos: Vector3, look: Vector3) -> void:
	var off := Vector3.ZERO
	if _shake > 0.003:
		off = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1),
			_rng.randf_range(-1, 1)) * _shake
	_cam.global_position = pos + off
	_cam.look_at(look, Vector3.UP)

func _apply_camera(tick: int) -> void:
	if _cam == null:
		return
	if _cam_mode == "root":
		_cam_pose(Vector3(-13.5, 3.2, 15.5), Vector3(0.5, 1.2, 0.5))
		return
	if _cam_mode == "root2":
		_cam_pose(Vector3(-9.5, 2.4, 11.5), Vector3(-3.0, 0.7, 3.5))
		return
	if _cam_mode == "top":
		# 拆迁档终局俯视：近垂直高机位看残骸分布（略偏倒向侧）
		_cam_pose(Vector3(-2.0, 55.0, 7.0), Vector3(-4.0, 0.0, 4.0))
		return
	if tick < T_BLAST:
		var t := clampf(float(tick) / float(T_BLAST), 0.0, 1.0)
		_cam_pose(Vector3(26, 15, 27).lerp(Vector3(24.5, 14, 25.5), t),
			Vector3(0, 11, 0))
	elif _fall_end_tick < 0 or tick <= _fall_end_tick:
		var t := clampf(float(tick - T_BLAST) / 900.0, 0.0, 1.0)
		_cam_pose(Vector3(24.5, 14, 25.5).lerp(Vector3(28, 15.5, 29), t),
			Vector3(0, 11, 0).lerp(Vector3(-3.5, 8, 3), t))
	else:
		var t := clampf(float(tick - _fall_end_tick) / 420.0, 0.0, 1.0)
		_cam_pose(Vector3(28, 15.5, 29).lerp(Vector3(31, 16.5, 33), t),
			Vector3(-3.5, 8, 3).lerp(Vector3(-5.5, 1.5, 9.5), t))
