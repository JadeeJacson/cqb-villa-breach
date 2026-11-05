class_name CollapseBodyManager
extends Node

## 涌现倒塌 · 表示转换的唯一出口。
## 职责：连通运动学体（枢轴节点下的 AnimatableBody3D 代理 +
## 逐片视觉）⇄ 分离后的动态复合体 ⇄ 单片碎片刚体，全部生成/
## 销毁/速度继承（ω×r）只在这里发生；场景只下指令、记账。
##
## 依赖（单向）：structure_graph（单元几何）、场景的碎片注册表
## （mesh/质量/状态，字典引用共享）、collapse_body、参数。
## 不依赖 load_monitor / failure_rules / damage_gradient。
##
## 穿模治理（阶段五新规）：
## - 动态复合体的碰撞盒统一内缩 inset_m（参数）：完整态 tiling
##   的共面/微叠（墙盒含柱区 0.015m 级）在拆成独立刚体后不再
##   构成结构性重叠；视觉网格不内缩。
## - 运动学代理体用全尺寸盒（完整态无缝拼图本就无穿模问题，
##   且它不与自身碰撞）。
## - 碰撞例外带生命周期：兄弟子体例外永久（同父拆出、互叠是
##   构造性的，阶段三教训）；碎片↔复合体例外永久（碎片在段体
##   AABB 体积内出生，阶段四教训）；新分离块体↔代理体例外只
##   给 grace tick（分离初期速度场相同、相对运动≈0，过期后
##   恢复碰撞，让它能真实地砸在下部结构上）。

var _parent: Node
var _frags: Dictionary = {}
var _graph: CollapseStructureGraph
var _params: Dictionary = {}
var _rng: RandomNumberGenerator

var bodies: Array = []              # 全部动态体（复合体 + 碎片体）
var _recs: Dictionary = {}          # body -> 本管理器账
var _landed_state: Dictionary = {}  # body -> {calm, landed}
var _proxy: AnimatableBody3D = null
var _proxy_units: Array = []
var _proxy_grace: Dictionary = {}   # body -> 过期 tick
var refrozen_total := 0

# ---------- 性能系统（阶段七新增；调度/表现层，不碰物理规则） ----------
#
# 由参数 perf 段门控（data 侧开启，阶段五 tower4 的参数集无此
# 段 → 行为逐字不变）。三件套：
# - 小碎片碰撞分层：小片（质量/尺寸低于门槛）只与地面层（层 1：
#   地面/代理体/静止簇）碰撞、不与任何碎片刚体互碰（大片 mask
#   不含小片层、小片 mask 不含刚体层，互斥由层位构造保证）；
# - 静止合并：已 landed（低速持续 30 tick，landed 账既有口径）
#   的碎片按世界网格并入 StaticBody 簇（形状并集、视觉随迁），
#   刚体销毁——活跃数随沉降自动下降。簇不再参与结构账：与全
#   部复合体互设碰撞例外（等同碎片时代的碎片↔复合体例外拓
#   扑），再击只作用于仍活跃的大件（近似，报告明示）；
# - 活跃预算队列：同时活跃碎片超预算时，新碎片以冻结+隐藏+
#   形状禁用方式挂起（速度存账），预算释放后按 FIFO 复活并
#   恢复速度。判定/转换本身不被队列延迟、只延迟刚体化身；
#   队列深度与最大延迟入 perf_stats 供报告入账。
var _perf: Dictionary = {}
var _perf_on := false
var _perf_tick := 0
var _shard_set: Dictionary = {}     # body -> {fid, small, held, counted}
var _shard_active := 0
var _held: Array = []               # [{body, lin, ang, tick}]
var _clusters: Array = []           # StaticBody3D（世界恒等变换）
var _cluster_by_cell: Dictionary = {}
var _landed_since: Dictionary = {}  # body -> landed 成立 tick

# ---------- 三层合并 / 焊接簇（第十四轮；perf.merge2 门控） ----------
#
# 阶段七静止合并只合物理：碎片网格节点逐片搬进 StaticBody 簇，
# 绘制仍逐片、无成员账、不可再击。本节在其上补齐三件：
# - 视觉焊接：簇成员网格按各自终局世界变换烘焙合并为单一
#   ArrayMesh（按材质分组；第十七轮起同步搬运成员自带的
#   TEX_UV/COLOR，缺失补齐——此前只带 VERTEX/NORMAL/INDEX），簇 = 一个静
#   态体 + 成员碰撞形状组 + 一个焊接网格；替换先建后换、同
#   帧完成，碎片的可见表示从不中断（连续性口径见第十三轮）。
# - 成员账 + 再裂：簇保存 {fid -> 合并时世界变换 + 世界 AABB}；
#   冲击（动态体高速进入簇 AABB 邻域，或外部 apply_impact）
#   超阈值时以冲击点为中心按半径把成员放回独立刚体（继承冲
#   击速度份额 + 径向散射），余部重建焊接网格与碰撞。
# - 距离分级：near/far 两档参数（rest_ticks / max_members /
#   max_span_m）；场景传关注点时按碎片距离选档，否则全场用
#   场景级 tier。
# 分组 = 接触图连通分量（世界 AABB 外扩 0.06m 相交判邻接），
# 处理顺序按 fid 排序、确定性；与既有簇相邻的分量并入该簇。
# 物理口径与阶段七合并严格对齐：同一 landed 闸门、同一 10
# tick 节奏（far 档 rest_ticks=0 时逐片成为静态体的 tick 与
# 阶段七一致）、同样的形状与碰撞例外拓扑——分组只决定碎片
# 进哪个簇（表示/账目组织），不改成为静态体的时刻与形状。
var _m2: Dictionary = {}
var _m2_on := false
var _m2_focus := Vector3.ZERO
var _m2_has_focus := false
var _wclusters: Array = []          # [{body, mesh_node, members, shapes, member_aabbs, aabb, tier, cooldown_until, buffers, dirty}]
var _wcluster_seq := 0
var _weld_dirty: Dictionary = {}    # 本 pass 待上传的簇（键为簇字典）
var _aabb_cache: Dictionary = {}    # body -> {pos, aabb}：landed 候选 AABB 缓存
var _cluster_grace: Dictionary = {} # 再裂碎片 -> {cluster, until}：对源簇的碰撞例外宽限（碎片在簇体积内出生、与阶段四碎片↔复合体例外同理）
var _impactors: Array = []          # 外部冲击体（track_impactor 登记）
# 焊接分帧摊销（第十七轮；perf.merge2.weld_budget_per_tick
# > 0 时启用，缺省 0 = 第十四轮立即路径逐字不变）：规划产
# 出的待焊成员先进 FIFO 队列，执行每 tick 至多消费预算个
# 数；候选池增量维护（见 _weld_plan）。
var _weld_queue: Array = []         # [{body, target, tier, tick}]
var _weld_in_queue: Dictionary = {} # body -> true
var _weld_pool: Dictionary = {}     # body -> 入池 tick（已合资格未分组）
var _weld_plan_count := 0
var _weld_chunk_seq := 0            # chunk 自增 id（目标解析键）
var _weld_pending_targets: Dictionary = {}  # chunk id -> 已建簇

func set_merge_focus(p: Vector3) -> void:
	_m2_focus = p
	_m2_has_focus = true

## 登记一个管理器之外的动态体为再裂冲击源（如测试锤、未来
## 的车辆/弹体）；检测口径与管理器内动态体一致。drop 为检
## 测点相对体原点的下移量（锤类用半高，使检测点落在接触面）。
func track_impactor(body: RigidBody3D, drop := 0.0) -> void:
	for e in _impactors:
		if (e as Dictionary)["body"] == body:
			return
	_impactors.append({"body": body, "drop": drop})
var perf_stats := {"merged_shards": 0, "held_total": 0, "held_max": 0,
	"held_max_delay": 0, "small_shards": 0, "shard_peak_active": 0,
	"spawned_shards": 0, "floor_guard_events": 0,
	"floor_guard_max_m": 0.0,
	"floor_guard3_events": 0, "floor_guard3_max_m": 0.0,

	"eject_guard_events": 0, "eject_guard_max_m": 0.0,
	"weld_merges": 0, "weld_rebuilds": 0, "rebreak_events": 0,
	"rebreak_released": 0, "weld_uv_members": 0,
	"weld_queue_enqueued": 0, "weld_queue_executed": 0,
	"weld_queue_backlog_max": 0, "weld_queue_wait_max": 0,
	"weld_plan_passes": 0, "weld_plan_active_total": 0,
	"weld_pool_peak": 0, "weld_rebake_members": 0}

var _fg3: Dictionary = {}        # body -> 第三线持续满足条件的 tick 数
var _eject_seen: Dictionary = {}  # CollapseBody -> 已汇入 perf 的弹出计数

## 弹出护栏参数注入（第十五轮）：ejection_guard 段（collapse_
## params.json）→ 每个 CollapseBody。关时字段 enabled=false、
## 本体 _integrate_forces 内直接跳过、行为逐字不变。
func _apply_eject_guard(body: CollapseBody) -> void:
	var eg: Dictionary = _params.get("ejection_guard", {})
	body.eject_guard_enabled = bool(eg.get("enabled", false))
	body.eject_max_residual_m = float(eg.get("max_residual_m", 0.8))
	body.eject_clamp_speed_mps = float(eg.get("clamp_speed_mps", 30.0))

func setup(parent: Node, frags: Dictionary, graph: CollapseStructureGraph,
		params: Dictionary, rng: RandomNumberGenerator) -> void:
	_parent = parent
	_frags = frags
	_graph = graph
	_params = params
	_rng = rng
	_perf = _params.get("perf", {})
	_perf_on = bool(_perf.get("enabled", false))
	_m2 = _perf.get("merge2", {})
	_m2_on = _perf_on and bool(_m2.get("enabled", false))
	if _m2_on:
		print("BODYMANAGER merge2 ON tier=", String(_m2.get("tier", "far")),
			" rebreak=", _m2.get("rebreak", {}))

func perf_snapshot() -> Dictionary:
	var s := perf_stats.duplicate()
	s["clusters"] = _clusters.size()
	s["held_current"] = _held.size()
	s["shard_active_now"] = _shard_active
	s["weld_clusters"] = _wclusters.size()
	var wm := 0
	for cl in _wclusters:
		wm += (cl["members"] as Dictionary).size()
	s["weld_members"] = wm
	s["weld_queue_now"] = _weld_queue.size()
	s["weld_pool_now"] = _weld_pool.size()
	return s

# ---------- 运动学代理体（连通体的碰撞表示） ----------

func setup_proxy(pivot_node: Node) -> void:
	_proxy = AnimatableBody3D.new()
	_proxy.name = "ConnectedProxy"
	_proxy.collision_layer = 1
	_proxy.collision_mask = 0
	_proxy.sync_to_physics = false
	pivot_node.add_child(_proxy)

func set_proxy_units(unit_ids: Array) -> void:
	_proxy_units = unit_ids.duplicate()
	for ch in _proxy.get_children():
		(ch as Node).queue_free()
	for uid in unit_ids:
		var urec: Dictionary = _graph.units[uid]
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = urec["aabb_size"]
		col.shape = bs
		col.position = urec["aabb_center"]
		_proxy.add_child(col)

func proxy_add_grace(body: PhysicsBody3D, until_tick: int) -> void:
	if _proxy == null:
		return
	body.add_collision_exception_with(_proxy)
	_proxy_grace[body] = until_tick

# ---------- 生成 / 销毁 ----------

func _phys_mat() -> PhysicsMaterial:
	var pm := PhysicsMaterial.new()
	pm.friction = 1.0
	pm.bounce = 0.02
	return pm

func _register_body(body: RigidBody3D) -> void:
	bodies.append(body)
	_landed_state[body] = {"calm": 0, "landed": false}
	body.set_meta("landed", false)

func _detach_frag_visual(fid: int) -> void:
	var rec: Dictionary = _frags[fid]
	if rec.get("visual") != null:
		(rec["visual"] as Node).queue_free()
		rec["visual"] = null
	var carrier: Object = rec.get("carrier")
	if carrier is CollapseBody and is_instance_valid(carrier):
		var node := (carrier as Node).get_node_or_null("frag_%d" % fid)
		if node != null:
			node.queue_free()

## 生成单片碎片刚体（L2 / 早期释放 / 断口剥落共用）。
## xf_global 为枢轴系变换时与 tower3 同口径：内部再乘 rest_pos。
func spawn_shard(fid: int, xf_global: Transform3D, lin_vel: Vector3,
		ang_vel: Vector3) -> RigidBody3D:
	var rec: Dictionary = _frags[fid]
	_detach_frag_visual(fid)
	var body := RigidBody3D.new()
	body.mass = float(rec["mass"])
	body.can_sleep = true
	body.collision_layer = 2
	body.collision_mask = 3
	# 性能分层：小片改走层 4 + mask 1（只碰地面层），与层 2 的
	# 大片/块体在层位上互斥（双方 mask 都不含对方层）。
	var is_small := false
	if _perf_on:
		var mn := Vector3(1e18, 1e18, 1e18)
		var mx := Vector3(-1e18, -1e18, -1e18)
		for cr in rec["corners_rel"]:
			var c: Vector3 = cr
			mn = mn.min(c)
			mx = mx.max(c)
		var dim := mx - mn
		var max_dim := maxf(dim.x, maxf(dim.y, dim.z))
		is_small = float(rec["mass"]) < float(_perf.get("small_mass_kg", 300.0)) \
			or max_dim < float(_perf.get("small_max_dim_m", 1.05))
		if is_small:
			body.collision_layer = 4
			body.collision_mask = 1
			perf_stats["small_shards"] = int(perf_stats["small_shards"]) + 1
	body.physics_material_override = _phys_mat()
	body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	var mi := MeshInstance3D.new()
	mi.mesh = rec["mesh"]
	body.add_child(mi)
	var col := CollisionShape3D.new()
	if String(rec["kind"]) == "column":
		var bs := BoxShape3D.new()
		bs.size = rec["box_size"]
		col.shape = bs
	else:
		var cs := ConvexPolygonShape3D.new()
		cs.points = rec["cpts"]
		col.shape = cs
	body.add_child(col)
	body.global_transform = xf_global \
		* Transform3D(Basis.IDENTITY, rec["rest_pos"] as Vector3)
	_parent.add_child(body)
	body.freeze = false
	body.sleeping = false
	body.linear_velocity = lin_vel
	body.angular_velocity = ang_vel
	rec["state"] = "body"
	rec["carrier"] = body
	_register_body(body)
	# 碎片↔全部存活复合体碰撞例外（防 AABB 互叠弹射，阶段四）
	for b in bodies:
		if b is CollapseBody and is_instance_valid(b) \
				and not bool((b as CollapseBody).get_meta("consumed", false)):
			body.add_collision_exception_with(b as PhysicsBody3D)
	# 性能系统登记 + 预算挂起（速度已在上方写入本体，挂起时
	# 存账、复活时恢复；调用方拿到的仍是同一刚体句柄）
	if _perf_on:
		var entry := {"fid": fid, "small": is_small, "held": false,
			"counted": true}
		_shard_set[body] = entry
		_shard_active += 1
		perf_stats["spawned_shards"] = int(perf_stats["spawned_shards"]) + 1
		perf_stats["shard_peak_active"] = maxi(
			int(perf_stats["shard_peak_active"]), _shard_active)
		if _shard_active > int(_perf.get("shard_budget", 260)):
			entry["held"] = true
			entry["counted"] = false
			_shard_active -= 1
			_held.append({"body": body, "lin": lin_vel, "ang": ang_vel,
				"tick": _perf_tick})
			perf_stats["held_total"] = int(perf_stats["held_total"]) + 1
			perf_stats["held_max"] = maxi(int(perf_stats["held_max"]),
				_held.size())
			body.freeze = true
			body.visible = false
			for ch in body.get_children():
				if ch is CollisionShape3D:
					(ch as CollisionShape3D).disabled = true
	return body

## 生成复合体。frame_origin_rest：本体局部原点对应的静止世界点；
## frame_global_xf：该框架此刻的世界变换（枢轴或父体给出）。
## stories：块体覆盖的静止系 story 区间 [lo, hi]（裂分边界的
## 选取依据，由场景传入、本处只记账）。
func spawn_composite(level: int, group_id: String, frame_origin_rest: Vector3,
		frame_global_xf: Transform3D, unit_ids: Array, frag_ids: Array,
		lin_vel: Vector3, ang_vel: Vector3, grace: int,
		stories: Array) -> CollapseBody:
	var inset := float(_params["collision"]["inset_m"])
	var body := CollapseBody.new()
	body.level = level
	body.group_id = group_id
	body.frame_origin_rest = frame_origin_rest
	body.frag_ids = frag_ids.duplicate()
	body.scene_ref = _parent
	var total_mass := 0.0
	for uid in unit_ids:
		var urec: Dictionary = _graph.units[uid]
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		var sz: Vector3 = urec["aabb_size"]
		bs.size = Vector3(maxf(sz.x - 2.0 * inset, 0.02),
			maxf(sz.y - 2.0 * inset, 0.02),
			maxf(sz.z - 2.0 * inset, 0.02))
		col.shape = bs
		col.position = (urec["aabb_center"] as Vector3) - frame_origin_rest
		body.add_child(col)
	for fid in frag_ids:
		var rec: Dictionary = _frags[fid]
		_detach_frag_visual(fid)
		var mi := MeshInstance3D.new()
		mi.name = "frag_%d" % int(fid)
		mi.mesh = rec["mesh"]
		mi.position = (rec["rest_pos"] as Vector3) - frame_origin_rest
		body.add_child(mi)
		total_mass += float(rec["mass"])
		rec["state"] = "composite"
		rec["carrier"] = body
	body.mass = total_mass
	body.can_sleep = true
	body.contact_monitor = true
	body.max_contacts_reported = 24
	body.collision_layer = 2
	body.collision_mask = 3
	body.physics_material_override = _phys_mat()
	body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	body.global_transform = frame_global_xf
	_parent.add_child(body)
	body.freeze = false
	body.sleeping = false
	body.linear_velocity = lin_vel
	body.angular_velocity = ang_vel
	body.spawn_tick = Engine.get_physics_frames()
	body.grace_ticks = grace
	var bd: Dictionary = _params["bodies"]
	if level >= 1:
		body.angular_damp = float(bd["l1_angular_damp"])
		body.linear_damp = float(bd["l1_linear_damp"])
	else:
		body.angular_damp = float(bd["l0_angular_damp"])
	body.body_entered.connect(_parent._on_composite_touch.bind(body))
	_apply_eject_guard(body)
	_register_body(body)
	_add_cluster_exceptions(body)
	# 采样点：块体覆盖 story 的合并 AABB 角点（本体局部系）
	var samples_local: Array = []
	for s in range(int(stories[0]), int(stories[1]) + 1):
		for cnr in _graph.story_aabb_corners(s):
			samples_local.append((cnr as Vector3) - frame_origin_rest)
	_recs[body] = {"level": level, "group_id": group_id,
		"frag_ids": frag_ids.duplicate(), "unit_ids": unit_ids.duplicate(),
		"stories": stories.duplicate(), "samples_local": samples_local,
		"samples_aabb": _aabb_of_points(samples_local),
		"spawn_tick": Engine.get_physics_frames()}
	# 与此前已释放的单片刚体互为例外（防生成瞬间互叠弹射）
	for b in bodies:
		if b != body and b is RigidBody3D and not (b is CollapseBody) \
				and is_instance_valid(b):
			body.add_collision_exception_with(b as PhysicsBody3D)
	return body

func consume_body(body: CollapseBody) -> void:
	body.set_meta("consumed", true)
	bodies.erase(body)
	_landed_state.erase(body)
	_recs.erase(body)
	_proxy_grace.erase(body)
	body.queue_free()

func add_sibling_exceptions(group: Array) -> void:
	for i in group.size():
		for j in range(i + 1, group.size()):
			(group[i] as PhysicsBody3D).add_collision_exception_with(
				group[j] as PhysicsBody3D)

func body_rec(body: CollapseBody) -> Dictionary:
	return _recs.get(body, {})

# ---------- 碎片 / 块体几何查询（审计与计划共用） ----------

func frag_world_xf(fid: int, pivot_xf: Transform3D) -> Transform3D:
	var rec: Dictionary = _frags[fid]
	match String(rec["state"]):
		"structure":
			return pivot_xf * Transform3D(Basis.IDENTITY,
				rec["rest_pos"] as Vector3)
		"body":
			# 已静止合并的碎片：刚体已销毁。焊接合并（merge2）
			# 的成员共享一个焊接网格节点、逐片变换单独记账在
			# merged_xf；阶段七合并的视觉节点逐片独立、变换在其
			# 全局变换上（合并时按刚体全局变换落位）。
			if bool(rec.get("merged", false)):
				if rec.has("merged_xf"):
					return rec["merged_xf"]
				if rec.get("visual") != null:
					return (rec["visual"] as Node3D).global_transform
			return (rec["carrier"] as RigidBody3D).global_transform
		"composite":
			var b := rec["carrier"] as CollapseBody
			return b.global_transform * Transform3D(Basis.IDENTITY,
				(rec["rest_pos"] as Vector3) - b.frame_origin_rest)
	return Transform3D.IDENTITY

func frag_min_height(fid: int, pivot_xf: Transform3D) -> float:
	var rec: Dictionary = _frags[fid]
	var xf := frag_world_xf(fid, pivot_xf)
	var m := 1e9
	for cr in rec["corners_rel"]:
		m = minf(m, (xf * (cr as Vector3)).y)
	return m

func entity_min_height(fids: Array, pivot_xf: Transform3D) -> float:
	var m := 1e9
	for fid in fids:
		m = minf(m, frag_min_height(int(fid), pivot_xf))
	return m

func body_samples_world(body: CollapseBody) -> Array:
	var out: Array = []
	var xf := body.global_transform
	for p in _recs[body]["samples_local"]:
		out.append(xf * (p as Vector3))
	return out

func _aabb_of_points(pts: Array) -> AABB:
	if pts.is_empty():
		return AABB()
	var mn := Vector3(1e18, 1e18, 1e18)
	var mx := Vector3(-1e18, -1e18, -1e18)
	for p in pts:
		var pw := p as Vector3
		mn = mn.min(pw)
		mx = mx.max(pw)
	return AABB(mn, mx - mn)

## 块体最低点（采样 AABB 八角点变换取最低）：检测器用，
## 免每 tick 重建全采样数组（残体采样数千点、是脚本开销）。
func body_lowest_point(body: CollapseBody) -> Vector3:
	var rec: Dictionary = _recs.get(body, {})
	var ab: AABB = rec.get("samples_aabb", AABB())
	var xf := body.global_transform
	var best := Vector3(0, 1e18, 0)
	for i in 8:
		var corner := Vector3(
			ab.end.x if i & 1 else ab.position.x,
			ab.end.y if i & 2 else ab.position.y,
			ab.end.z if i & 4 else ab.position.z)
		var pw: Vector3 = xf * corner
		if pw.y < best.y:
			best = pw
	return best

func body_min_height(body: CollapseBody) -> float:
	var m := 1e9
	for p in body_samples_world(body):
		m = minf(m, (p as Vector3).y)
	return m

## 刚体速度场在某点的速度（状态量，非接触量）
func body_field_velocity(body: RigidBody3D, world_pt: Vector3) -> Vector3:
	return body.linear_velocity \
		+ body.angular_velocity.cross(world_pt - body.global_position)

## 块体最低带的采样下行速度（运动学预判/再击门控共用）
func body_lowest_band_speed(body: CollapseBody) -> float:
	var samples := body_samples_world(body)
	if samples.is_empty():
		return 0.0
	var min_y := 1e9
	for p in samples:
		min_y = minf(min_y, (p as Vector3).y)
	var band_h := float(_params["impact"]["band_height_m"])
	var best := 0.0
	for p in samples:
		var pw := p as Vector3
		if pw.y > min_y + band_h:
			continue
		var v := body_field_velocity(body, pw)
		best = maxf(best, maxf(0.0, -v.y))
	return best

# ---------- landed / 回收 / 例外生命周期 ----------

func tick_update(tick: int) -> void:
	# 代理例外到期恢复
	var expired: Array = []
	for b in _proxy_grace.keys():
		if tick >= int(_proxy_grace[b]):
			expired.append(b)
	for b in expired:
		_proxy_grace.erase(b)
		if is_instance_valid(b) and _proxy != null and is_instance_valid(_proxy):
			(b as PhysicsBody3D).remove_collision_exception_with(_proxy)
	# 再裂出生宽限到期恢复（对源簇的碰撞例外）
	var gexp: Array = []
	for b in _cluster_grace.keys():
		if tick >= int((_cluster_grace[b] as Dictionary)["until"]):
			gexp.append(b)
	for b in gexp:
		var g: Dictionary = _cluster_grace[b]
		_cluster_grace.erase(b)
		# 簇体可能已被销毁：以无类型承接再判有效性（赋给强类
		# 型变量会在已释放实例上直接报错）
		var cbv: Variant = g["cluster"]
		if is_instance_valid(b) and cbv != null and is_instance_valid(cbv):
			(b as PhysicsBody3D).remove_collision_exception_with(
				cbv as PhysicsBody3D)
	# landed 标记（速度平静持续 30 tick）
	for body in bodies:
		if not is_instance_valid(body):
			continue
		var st: Dictionary = _landed_state.get(body, {"calm": 0, "landed": false})
		if bool(st["landed"]):
			continue
		var b := body as RigidBody3D
		if b.freeze:
			continue
		if b.linear_velocity.length() < 0.35 \
				and b.angular_velocity.length() < 0.35:
			st["calm"] = int(st["calm"]) + 1
			if int(st["calm"]) >= 30:
				st["landed"] = true
				_landed_since[body] = tick
				b.set_meta("landed", true)
				if b is CollapseBody:
					(b as CollapseBody).landed = true
		else:
			st["calm"] = 0
		_landed_state[body] = st
	# 弹出护栏计数汇聚（本体自记、此处入 perf_stats 同账）
	for body in bodies:
		if body is CollapseBody and is_instance_valid(body):
			var cb := body as CollapseBody
			var seen := int(_eject_seen.get(cb, 0))
			if cb.eject_events != seen:
				_eject_seen[cb] = cb.eject_events
				perf_stats["eject_guard_events"] = \
					int(perf_stats["eject_guard_events"]) \
					+ (cb.eject_events - seen)
				perf_stats["eject_guard_max_m"] = maxf(
					float(perf_stats["eject_guard_max_m"]), cb.eject_max_m)
	_floor_guard()
	if _perf_on:
		_perf_pass(tick)
	else:
		_perf_tick = tick

## 地面穿透安全网（第十三轮取证新增，表示层统一兜底）：
## 大质量堆压/高速撞击下仍有刚体被挤穿地面整板（第十二轮
## b3 累积体沉至 -6.4m、个别碎片掉出世界至 -2500m）。判定
## 用碎片/块体最低角点，触发须越过正常撞击包络（AABB 角
## 点对真实包络的测量松弛 ≈0.35m + 20m/s 撞击的单步过冲
## ≈0.33m）：带明显下行速度（<-1.0m/s）穿过 -0.85m，或
## 无条件穿过 -1.2m（含已冻结的被压穿体），才整体系上提
## 回 -0.02m 并截断下行速度。首版门槛 -0.35m 实测在阶段
## 六 A 局误触 179 次并改变终局（残体 240→256 片），故收
## 紧至此——安全网只回收求解器已经丢失的体，不参与正常
## 撞击的穿透恢复，事件计数与最大深度入 perf_stats 同账。
##
## 第三线（第十五轮，参数 floor_guard 段）：慢速挤压埋入——
## 残骸堆压力下小碎片以低速被逐 tick 压入地面（第十三轮终
## 局残余 134 个、最深 -1.17m），速度太低、深度未及线二，
## 线一/二都够不着。最终判据：主体只认「停泊」（freeze 或
## sleeping，已退出动力学过程），最低角点 < -line3_depth_m
## 持续 line3_ticks tick 即回收上提；清醒体只留一条窄门
## （已入 landed 账且深陷 >0.35m）。活跃动态体一律不碰
## （两轮实测教训详见 _floor_guard3 内注：证据门对停泊类
## 恒假、对活跃类又会被倒塌进行中的被压 shard 凑齐而改
## 结局）。计数单列 floor_guard3_events / floor_guard3_max_m。
func _floor_guard() -> void:
	for body in bodies:
		if not is_instance_valid(body):
			continue
		var rb := body as RigidBody3D
		var min_y := 1e9
		if rb is CollapseBody:
			min_y = body_min_height(rb as CollapseBody)
		elif _shard_set.has(rb):
			var fid := int((_shard_set[rb] as Dictionary)["fid"])
			var xf := rb.global_transform
			for cr in _frags[fid]["corners_rel"]:
				min_y = minf(min_y, (xf * (cr as Vector3)).y)
		else:
			continue
		var lifted := false
		if min_y <= -0.85:
			var deep := min_y < -1.2
			if deep or (not rb.freeze and rb.linear_velocity.y < -1.0):
				_guard_lift(rb, min_y)
				perf_stats["floor_guard_events"] = \
					int(perf_stats["floor_guard_events"]) + 1
				perf_stats["floor_guard_max_m"] = maxf(
					float(perf_stats["floor_guard_max_m"]), -min_y)
				lifted = true
		if not lifted:
			_floor_guard3(rb, min_y)

## 安全网统一上提：整体系回到最低角点 -0.02m、截断下行速
## 度；CollapseBody 同步作废弹出护栏的预测基准（管理搬运
## 不许被误判为求解器弹出）。
func _guard_lift(rb: RigidBody3D, min_y: float) -> void:
	rb.global_position += Vector3(0.0, -0.02 - min_y, 0.0)
	if rb.linear_velocity.y < 0.0:
		var lv := rb.linear_velocity
		lv.y = 0.0
		rb.linear_velocity = lv
	rb.sleeping = false
	if rb is CollapseBody:
		(rb as CollapseBody).guard_resync()

func _floor_guard3(rb: RigidBody3D, min_y: float) -> void:
	var fg: Dictionary = _params.get("floor_guard", {})
	if fg.is_empty() or not bool(fg.get("enabled", true)):
		_fg3.erase(rb)
		return
	# 深度门统一 line3_depth_m：曾试过冻结体单独放低到
	# 0.05（冻结即静止、浅埋也是永久埋入），实测在阶段六 A
	# 局触发 9 次并改残体账（240→231 片）——活跃残骸堆里的
	# 冻结 shard 还会被后续过程再暴露/再合并，不是「已丢失
	# 的体」，安全网不许参与，已回退（第十五轮留账）。
	if min_y >= -float(fg.get("line3_depth_m", 0.2)):
		_fg3.erase(rb)
		return
	if _shard_set.has(rb) \
			and bool((_shard_set[rb] as Dictionary).get("held", false)):
		_fg3.erase(rb)
		return
	# 只回收「停泊」体：freeze（refreeze 冻结）或 sleeping
	# （求解器停泊）——两者都已退出动力学过程，埋在地下永
	# 不自愈，上提不改变任何进行中的结局。活跃动态体一律
	# 不碰：第十五轮实测两轮教训——①证据门（速度+接触）版
	# 在堆压微抖下逐 tick 闪断、街区 9 栋只触发 2 次（且冻
	# 结体不报接触、landed 账跳过冻结体，证据对停泊类恒
	# 假）；②漏桶/深层持续版在阶段六 A 局触发 8 次改残体
	# 账（240→231 片）：倒塌进行中被压在残体下的 shard 同
	# 样凑得齐「深+慢+接触 60 tick」，它还是过程的一部分，
	# 不是已丢失的体。活跃深陷体等它停泊后自会被本线回收。
	if not (rb.freeze or rb.sleeping):
		# 清醒体只剩一条窄门：已入 landed 账（自身平静满 30
		# tick 的落定记录）且深陷越过角点松弛（0.35m）——街
		# 区终局被残骸堆困住的清醒 shard 属此类；阶段六 A 倒
		# 塌进行中被压的 shard 未入账、走不到这条门。
		if not (is_landed(rb) and min_y < -0.35):
			_fg3.erase(rb)
			return
	var need := int(fg.get("line3_ticks", 60))
	var n := int(_fg3.get(rb, 0)) + 1
	if n < need:
		_fg3[rb] = n
		return
	_fg3.erase(rb)
	_guard_lift(rb, min_y)
	perf_stats["floor_guard3_events"] = \
		int(perf_stats["floor_guard3_events"]) + 1
	perf_stats["floor_guard3_max_m"] = maxf(
		float(perf_stats["floor_guard3_max_m"]), -min_y)

func is_landed(body: RigidBody3D) -> bool:
	var st: Dictionary = _landed_state.get(body, {})
	return bool(st.get("landed", false))

# ---------- 性能主循环：预算队列释放 + 静止合并 ----------

func _add_cluster_exceptions(body: PhysicsBody3D) -> void:
	if not _perf_on:
		return
	for c in _clusters:
		if is_instance_valid(c):
			body.add_collision_exception_with(c as PhysicsBody3D)
			(c as PhysicsBody3D).add_collision_exception_with(body)
	for cl in _wclusters:
		var cb := cl["body"] as PhysicsBody3D
		if is_instance_valid(cb):
			body.add_collision_exception_with(cb)
			cb.add_collision_exception_with(body)

func _perf_pass(tick: int) -> void:
	_perf_tick = tick
	# 队列释放：预算有空位就按 FIFO 复活（恢复可见/形状/速度）
	var budget := int(_perf.get("shard_budget", 260))
	while not _held.is_empty() and _shard_active < budget:
		var h: Dictionary = _held.pop_front()
		var b := h["body"] as RigidBody3D
		if not is_instance_valid(b) or not _shard_set.has(b):
			continue
		for ch in b.get_children():
			if ch is CollisionShape3D:
				(ch as CollisionShape3D).disabled = false
		b.visible = true
		b.freeze = false
		b.sleeping = false
		b.linear_velocity = h["lin"]
		b.angular_velocity = h["ang"]
		var e: Dictionary = _shard_set[b]
		e["held"] = false
		e["counted"] = true
		_shard_active += 1
		perf_stats["held_max_delay"] = maxi(
			int(perf_stats["held_max_delay"]), tick - int(h["tick"]))
	# 静止合并（每 10 tick 一轮）
	if _m2_on:
		_m2_detect_impacts()
		if _weld_budget() > 0:
			# 分帧摊销：规划每 10 tick、执行每 tick 按预算消费
			if tick % 10 == 0:
				_weld_plan(tick)
			_weld_execute(tick)
		elif tick % 10 == 0:
			_weld_pass(tick)
		return
	if tick % 10 != 0:
		return
	var grid := float(_perf.get("merge_grid_m", 3.0))
	var cands: Array = []
	for b in _shard_set.keys():
		if not is_instance_valid(b):
			continue
		if bool((_shard_set[b] as Dictionary).get("held", false)):
			continue
		var st: Dictionary = _landed_state.get(b, {})
		if bool(st.get("landed", false)):
			cands.append(b)
	for b in cands:
		_merge_shard(b as RigidBody3D, grid)

func _merge_shard(b: RigidBody3D, grid: float) -> void:
	var pos := b.global_position
	var cell := Vector3i(floori(pos.x / grid), floori(pos.y / grid),
		floori(pos.z / grid))
	var key := str(cell)
	var cluster: StaticBody3D = _cluster_by_cell.get(key)
	if cluster == null:
		cluster = StaticBody3D.new()
		cluster.name = "RubbleCluster_%d_%d_%d" % [cell.x, cell.y, cell.z]
		cluster.collision_layer = 1
		cluster.collision_mask = 0
		cluster.physics_material_override = _phys_mat()
		_parent.add_child(cluster)
		# 簇挂在场景根下（连锁场景中根带平移）：把簇的世界变换
		# 钉成恒等，子节点局部变换即世界变换、与单塔口径一致
		cluster.global_transform = Transform3D.IDENTITY
		_cluster_by_cell[key] = cluster
		_clusters.append(cluster)
		for ob in bodies:
			if ob is CollapseBody and is_instance_valid(ob):
				cluster.add_collision_exception_with(ob as PhysicsBody3D)
				(ob as PhysicsBody3D).add_collision_exception_with(cluster)
	var xf := b.global_transform
	var mesh_node: Node3D = null
	for k in b.get_children():
		b.remove_child(k)
		cluster.add_child(k)
		if k is Node3D:
			(k as Node3D).transform = xf
		if k is MeshInstance3D:
			mesh_node = k
	var e: Dictionary = _shard_set[b]
	var rec: Dictionary = _frags[int(e["fid"])]
	rec["carrier"] = cluster
	rec["merged"] = true
	if mesh_node != null:
		rec["visual"] = mesh_node
	if bool(e.get("counted", false)):
		_shard_active -= 1
	_shard_set.erase(b)
	_landed_state.erase(b)
	bodies.erase(b)
	perf_stats["merged_shards"] = int(perf_stats["merged_shards"]) + 1
	b.queue_free()

func refreeze_settled() -> int:
	var n := 0
	for body in bodies:
		if not is_instance_valid(body):
			continue
		var b := body as RigidBody3D
		if b.freeze:
			continue
		if b.linear_velocity.length() < 0.2 \
				and b.angular_velocity.length() < 0.25:
			b.freeze = true
			if _shard_set.has(b):
				var e: Dictionary = _shard_set[b]
				if bool(e.get("counted", false)):
					e["counted"] = false
					_shard_active -= 1
			n += 1
	refrozen_total += n
	return n

func active_count() -> int:
	var n := 0
	for body in bodies:
		if is_instance_valid(body) and not (body as RigidBody3D).freeze:
			n += 1
	return n

# ---------- 逐碎片形状块体（阶段六新增，旧方法不动） ----------
#
# 与 spawn_composite（单元 AABB 盒）的区别：碰撞形状逐碎片
# （碎片自身 AABB 盒、内缩同口径），块体外形是碎片的真实拼图
# 而不是单元盒的并集——阶段六「整体结构」表示的基础设施。
# 三个操作：整块生成（分离大件/残体）、逐片并入（触地幸存者
# 累积成接地体）、逐片摘除（块体触地渐进压碎/碎裂带执行）。

func _frag_box(rec: Dictionary, inset: float) -> Dictionary:
	var mn := Vector3(1e9, 1e9, 1e9)
	var mx := Vector3(-1e9, -1e9, -1e9)
	for cr in rec["corners_rel"]:
		var c: Vector3 = cr
		mn = mn.min(c)
		mx = mx.max(c)
	var sz := mx - mn
	return {"size": Vector3(maxf(sz.x - 2.0 * inset, 0.02),
			maxf(sz.y - 2.0 * inset, 0.02),
			maxf(sz.z - 2.0 * inset, 0.02)),
		"center": (mn + mx) * 0.5}

func _piece_add_nodes(body: CollapseBody, fid: int,
		local_xf: Transform3D, inset: float) -> void:
	var rec: Dictionary = _frags[fid]
	var mi := MeshInstance3D.new()
	mi.name = "frag_%d" % fid
	mi.mesh = rec["mesh"]
	mi.transform = local_xf
	body.add_child(mi)
	var fb := _frag_box(rec, inset)
	var col := CollisionShape3D.new()
	col.name = "shp_%d" % fid
	var bs := BoxShape3D.new()
	bs.size = fb["size"]
	col.shape = bs
	col.transform = local_xf * Transform3D(Basis.IDENTITY, fb["center"])
	body.add_child(col)
	rec["state"] = "composite"
	rec["carrier"] = body

func _samples_rebuild(body: CollapseBody) -> void:
	var rec: Dictionary = _recs[body]
	var out: Array = []
	var by_frag: Dictionary = rec["samples_by_frag"]
	for fid in by_frag.keys():
		out.append_array(by_frag[fid])
	rec["samples_local"] = out
	rec["samples_aabb"] = _aabb_of_points(out)

## 生成逐碎片形状块体。frame 口径同 spawn_composite。
func spawn_piece(level: int, group_id: String, frame_origin_rest: Vector3,
		frame_global_xf: Transform3D, frag_ids: Array, lin_vel: Vector3,
		ang_vel: Vector3, grace: int) -> CollapseBody:
	var inset := float(_params["collision"]["inset_m"])
	var body := CollapseBody.new()
	body.level = level
	body.group_id = group_id
	body.frame_origin_rest = frame_origin_rest
	body.frag_ids = frag_ids.duplicate()
	body.scene_ref = _parent
	var total_mass := 0.0
	var by_frag: Dictionary = {}
	for fid in frag_ids:
		var rec: Dictionary = _frags[int(fid)]
		_detach_frag_visual(int(fid))
		var local_xf := Transform3D(Basis.IDENTITY,
			(rec["rest_pos"] as Vector3) - frame_origin_rest)
		_piece_add_nodes(body, int(fid), local_xf, inset)
		var corners: Array = []
		for cr in rec["corners_rel"]:
			corners.append((rec["rest_pos"] as Vector3) + (cr as Vector3)
				- frame_origin_rest)
		by_frag[int(fid)] = corners
		total_mass += float(rec["mass"])
	body.mass = total_mass
	body.can_sleep = true
	body.contact_monitor = true
	body.max_contacts_reported = 24
	body.collision_layer = 2
	body.collision_mask = 3
	body.physics_material_override = _phys_mat()
	body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	body.global_transform = frame_global_xf
	_parent.add_child(body)
	body.freeze = false
	body.sleeping = false
	body.linear_velocity = lin_vel
	body.angular_velocity = ang_vel
	body.spawn_tick = Engine.get_physics_frames()
	body.grace_ticks = grace
	var bd: Dictionary = _params["bodies"]
	if level >= 1:
		body.angular_damp = float(bd["l1_angular_damp"])
		body.linear_damp = float(bd["l1_linear_damp"])
	else:
		body.angular_damp = float(bd["l0_angular_damp"])
	body.body_entered.connect(_parent._on_composite_touch.bind(body))
	_apply_eject_guard(body)
	_register_body(body)
	_add_cluster_exceptions(body)
	_recs[body] = {"level": level, "group_id": group_id,
		"frag_ids": frag_ids.duplicate(), "unit_ids": [],
		"stories": [-1, -1], "samples_local": [],
		"samples_by_frag": by_frag, "per_frag": true,
		"samples_aabb": AABB(),
		"spawn_tick": Engine.get_physics_frames()}
	_samples_rebuild(body)
	_recs[body]["samples_aabb"] = _aabb_of_points(_recs[body]["samples_local"])
	for b in bodies:
		if b != body and b is RigidBody3D and not (b is CollapseBody) \
				and is_instance_valid(b):
			body.add_collision_exception_with(b as PhysicsBody3D)
	return body

## 把一片仍在场景坐标系中的碎片并入既有块体（world_xf 为
## 碎片静止原点的当前世界变换）。块体可冻结——接地累积体在
## 累积期保持动态、稳定后由场景冻结，都不影响并入。
func piece_add_frag(body: CollapseBody, fid: int,
		world_xf: Transform3D) -> void:
	var rec: Dictionary = _frags[fid]
	_detach_frag_visual(fid)
	var inset := float(_params["collision"]["inset_m"])
	var local_xf := body.global_transform.affine_inverse() * world_xf
	_piece_add_nodes(body, fid, local_xf, inset)
	var corners: Array = []
	for cr in rec["corners_rel"]:
		corners.append(local_xf * (cr as Vector3))
	var brec: Dictionary = _recs[body]
	(brec["samples_by_frag"] as Dictionary)[fid] = corners
	(brec["frag_ids"] as Array).append(fid)
	body.frag_ids.append(fid)
	body.mass += float(rec["mass"])
	_samples_rebuild(body)

## 从块体摘除一片（摘除后碎片的去向由调用方处理：通常随即
## spawn_shard 成独立刚体或彻底释放）。返回是否摘到。
func piece_remove_frag(body: CollapseBody, fid: int) -> bool:
	var brec: Dictionary = _recs.get(body, {})
	if brec.is_empty() or not (brec["frag_ids"] as Array).has(fid):
		return false
	var vnode := body.get_node_or_null("frag_%d" % fid)
	if vnode != null:
		vnode.queue_free()
	var snode := body.get_node_or_null("shp_%d" % fid)
	if snode != null:
		snode.queue_free()
	(brec["frag_ids"] as Array).erase(fid)
	body.frag_ids.erase(fid)
	(brec["samples_by_frag"] as Dictionary).erase(fid)
	body.mass = maxf(body.mass - float(_frags[fid]["mass"]), 1.0)
	_samples_rebuild(body)
	return true

func piece_has_frags(body: CollapseBody) -> bool:
	var brec: Dictionary = _recs.get(body, {})
	return not brec.is_empty() and not (brec["frag_ids"] as Array).is_empty()

# ---------- 穿透审计原料 ----------

## 全部复合体的单元碰撞盒（世界系）：供 penetration_audit 做
## OBB 两两穿透深度。body_key 为可读的组名+序号。
func collect_unit_boxes() -> Array:
	var out: Array = []
	var idx := 0
	for body in bodies:
		if not is_instance_valid(body) or not (body is CollapseBody):
			continue
		var cb := body as CollapseBody
		if bool(cb.get_meta("consumed", false)):
			continue
		for ch in cb.get_children():
			if not (ch is CollisionShape3D):
				continue
			var cs := ch as CollisionShape3D
			if not (cs.shape is BoxShape3D):
				continue
			var gx := cb.global_transform * cs.transform
			out.append({"key": "%s#%d" % [cb.group_id, idx],
				"body": cb.group_id + "@" + str(cb.get_instance_id()),
				"family": String(cb.get_meta("audit_family",
					cb.group_id + "@" + str(cb.get_instance_id()))),
				"center": gx.origin,
				"half": (cs.shape as BoxShape3D).size * 0.5,
				"basis": gx.basis.orthonormalized()})
			idx += 1
	return out

# ---------- 焊接合并实现（第十四轮） ----------

func _uf_find(parent: Array, i: int) -> int:
	var r := i
	while int(parent[r]) != r:
		r = int(parent[r])
	var j := i
	while int(parent[j]) != r:
		var nxt := int(parent[j])
		parent[j] = r
		j = nxt
	return r

func _m2_tier_params(tier: String) -> Dictionary:
	var d: Dictionary = _m2.get(tier, {})
	return {"rest_ticks": int(d.get("rest_ticks", 0)),
		"max_members": maxi(int(d.get("max_members", 96)), 1),
		"max_span_m": float(d.get("max_span_m", 14.0))}

func _m2_shard_tier(b: Node3D) -> String:
	if _m2_has_focus:
		return "near" if b.global_position.distance_to(_m2_focus) \
			<= float(_m2.get("focus_distance_m", 45.0)) else "far"
	return String(_m2.get("tier", "far"))

func _aabb_of_fid_xf(fid: int, xf: Transform3D) -> AABB:
	var rec: Dictionary = _frags[fid]
	var mn := Vector3(1e18, 1e18, 1e18)
	var mx := Vector3(-1e18, -1e18, -1e18)
	for cr in rec["corners_rel"]:
		var p: Vector3 = xf * (cr as Vector3)
		mn = mn.min(p)
		mx = mx.max(p)
	return AABB(mn, mx - mn)

func _shard_world_aabb(b: RigidBody3D) -> AABB:
	var fid := int((_shard_set[b] as Dictionary)["fid"])
	return _aabb_of_fid_xf(fid, b.global_transform)

## 候选收集（两条焊接路径共用）：landed、非挂起、已过本档
## rest_ticks 的碎片。AABB 按 body 缓存（landed 后位置静
## 止、安全网抬升才失效），免每 pass 对全部候选重算角点变换。
func _weld_collect(tick: int) -> Array:
	var cand: Array = []
	for b in _shard_set.keys():
		if not is_instance_valid(b):
			continue
		var e: Dictionary = _shard_set[b]
		if bool(e.get("held", false)):
			continue
		var st: Dictionary = _landed_state.get(b, {})
		if not bool(st.get("landed", false)):
			continue
		var tier := _m2_shard_tier(b as Node3D)
		var tp := _m2_tier_params(tier)
		if tick - int(_landed_since.get(b, tick)) < int(tp["rest_ticks"]):
			continue
		var rb := b as RigidBody3D
		var cached: Dictionary = _aabb_cache.get(b, {})
		var ab: AABB
		if not cached.is_empty() and (cached["pos"] as Vector3) \
				.distance_squared_to(rb.global_position) < 0.0004:
			ab = cached["aabb"]
		else:
			ab = _shard_world_aabb(rb)
			_aabb_cache[b] = {"pos": rb.global_position, "aabb": ab}
		cand.append({"body": b, "fid": int(e["fid"]), "tier": tier,
			"aabb": ab})
	cand.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return int(x["fid"]) < int(y["fid"]))
	return cand

## 分组（两条路径共用）：接触图连通分量（世界 AABB 外扩
## 0.06m 相交判邻接、并查集；配对只在同 5m 桶或相邻桶内
## 做，免 O(n²) 全配对）→ 逐分量贪心分块，产出 chunk 描述
## [{bodies, target, tier}]（target 为既有簇或空字典=新建）。
## 本函数不执行焊接——立即路径与分帧队列路径共用同一分组
## 口径，保证两路的簇构成只差执行时刻、不差分组规则。
func _weld_group(cand: Array) -> Array:
	var n := cand.size()
	var parent: Array = []
	parent.resize(n)
	for i in n:
		parent[i] = i
	var buckets: Dictionary = {}
	for i in n:
		var c := (cand[i]["aabb"] as AABB).get_center()
		var cell := Vector3i(floori(c.x / 5.0), floori(c.y / 5.0),
			floori(c.z / 5.0))
		if not buckets.has(cell):
			buckets[cell] = []
		(buckets[cell] as Array).append(i)
	for cell in buckets.keys():
		var idxs: Array = []
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for dz in range(-1, 2):
					var nb: Array = buckets.get(
						cell + Vector3i(dx, dy, dz), [])
					idxs.append_array(nb)
		for i in buckets[cell]:
			for j in idxs:
				if int(j) <= int(i):
					continue
				if (cand[i]["aabb"] as AABB).grow(0.06).intersects(
						cand[j]["aabb"] as AABB):
					var ri := _uf_find(parent, int(i))
					var rj := _uf_find(parent, int(j))
					if ri != rj:
						parent[maxi(ri, rj)] = mini(ri, rj)
	var comps: Dictionary = {}
	for i in n:
		var r := _uf_find(parent, i)
		if not comps.has(r):
			comps[r] = []
		(comps[r] as Array).append(i)
	var comp_list: Array = comps.values()
	comp_list.sort_custom(func(x: Array, y: Array) -> bool:
		return int(cand[int(x[0])]["fid"]) < int(cand[int(y[0])]["fid"]))
	var out: Array = []
	for comp in comp_list:
		out.append_array(_weld_chunk_component(cand, comp as Array))
	return out

## 立即路径（第十四轮原口径，weld_budget_per_tick 缺省/为 0
## 时走此路、行为逐字不变）：分组后同 pass 全部焊完并上传。
func _weld_pass(tick: int) -> void:
	var cand := _weld_collect(tick)
	if cand.is_empty():
		return
	for d in _weld_group(cand):
		_weld_exec_chunk(d)
	# 本 pass 结束统一上传脏簇（一簇每 pass 至多重建一次网格
	# 资源；顶点变换是增量追加、见 _weld_append_member）
	for cl in _weld_dirty.keys():
		if _wclusters.has(cl):
			_weld_upload(cl)
	_weld_dirty.clear()

func _weld_exec_chunk(d: Dictionary) -> void:
	var target: Dictionary = d["target"]
	if target.is_empty() or not _wclusters.has(target):
		target = _weld_new_cluster(String(d["tier"]))
	for b in d["bodies"]:
		_weld_add_shard(target, b as RigidBody3D)
	target["dirty"] = true
	_weld_dirty[target] = true

func _weld_budget() -> int:
	return int(_m2.get("weld_budget_per_tick", 0))

## 分帧摊销 · 规划（第十七轮；weld_budget_per_tick > 0 时启
## 用）：每 10 tick 一轮——候选池增量维护（新合资格碎片入
## 池），分组只对「新鲜碎片的相邻桶邻域 ∪ 每 30 轮一次的
## 全池清扫」做（增量扫描：静止老池不再每轮全量重组），产
## 出的 chunk 逐片入队等待执行。判定与成员账（分组归属、
## 簇上限口径）在规划时刻即定，执行只许延迟表示完成。
func _weld_plan(tick: int) -> void:
	_weld_plan_count += 1
	perf_stats["weld_plan_passes"] = \
		int(perf_stats["weld_plan_passes"]) + 1
	var cand := _weld_collect(tick)
	var by_body: Dictionary = {}
	var fresh: Array = []
	for c in cand:
		by_body[c["body"]] = c
		if not _weld_pool.has(c["body"]) \
				and not _weld_in_queue.has(c["body"]):
			_weld_pool[c["body"]] = tick
			fresh.append(c)
	# 池内失效清理（已焊他路/已释放/暂不合格）：掉出者下次
	# 合资格时以新鲜身份重新入池，不丢账。
	for b in _weld_pool.keys():
		if not is_instance_valid(b) or not by_body.has(b):
			_weld_pool.erase(b)
	perf_stats["weld_pool_peak"] = maxi(
		int(perf_stats["weld_pool_peak"]), _weld_pool.size())
	var sweep := _weld_plan_count % 30 == 29
	if fresh.is_empty() and not sweep:
		return
	var active: Array = []
	if sweep:
		for b in _weld_pool.keys():
			if by_body.has(b):
				active.append(by_body[b])
	else:
		var cells: Dictionary = {}
		for c in fresh:
			var ctr := (c["aabb"] as AABB).get_center()
			cells[Vector3i(floori(ctr.x / 5.0), floori(ctr.y / 5.0),
				floori(ctr.z / 5.0))] = true
		for b in _weld_pool.keys():
			var c: Variant = by_body.get(b)
			if c == null:
				continue
			var ctr := (c["aabb"] as AABB).get_center()
			var cell := Vector3i(floori(ctr.x / 5.0),
				floori(ctr.y / 5.0), floori(ctr.z / 5.0))
			var near := false
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					for dz in range(-1, 2):
						if cells.has(cell + Vector3i(dx, dy, dz)):
							near = true
			if near:
				active.append(c)
	if active.is_empty():
		return
	active.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return int(x["fid"]) < int(y["fid"]))
	perf_stats["weld_plan_active_total"] = \
		int(perf_stats["weld_plan_active_total"]) + active.size()
	for d in _weld_group(active):
		# chunk 目标解析：吸收既有簇时 target 即该簇；需新建
		# 时以整数 chunk id 为键登记（占位空字典内容全等、不
		# 能作键——两个不同 chunk 的 {} 会撞键合并到同一簇）。
		_weld_chunk_seq += 1
		var cid := _weld_chunk_seq
		if not (d["target"] as Dictionary).is_empty():
			cid = -1  # 吸收：条目直持簇字典，不走待定表
		for b in d["bodies"]:
			_weld_pool.erase(b)
			_weld_in_queue[b] = true
			_weld_queue.append({"body": b, "target": d["target"],
				"tier": String(d["tier"]), "tick": tick,
				"chunk": cid})
			perf_stats["weld_queue_enqueued"] = \
				int(perf_stats["weld_queue_enqueued"]) + 1
	# 待定目标表修剪：只保留仍在队列中的 chunk id。
	var live: Dictionary = {}
	for e in _weld_queue:
		var c := int((e as Dictionary).get("chunk", -1))
		if c > 0:
			live[c] = true
	for cid_v in _weld_pending_targets.keys():
		if not live.has(cid_v):
			_weld_pending_targets.erase(cid_v)
	perf_stats["weld_queue_backlog_max"] = maxi(
		int(perf_stats["weld_queue_backlog_max"]), _weld_queue.size())

## 分帧摊销 · 执行：每 tick 至多 weld_budget_per_tick 个成
## 员焊接（追加顶点缓冲）；簇网格上传节流为同簇 ≥5 tick 一
## 次、队列排空时强制全传。排队期间被安全网托起/重新运动
## 的体回池待下轮规划（不焊空中体）。
func _weld_execute(tick: int) -> void:
	var budget := _weld_budget()
	var done := 0
	var touched: Dictionary = {}
	while not _weld_queue.is_empty():
		if budget > 0 and done >= budget:
			break
		var e: Dictionary = _weld_queue.pop_front()
		var bv: Variant = e["body"]
		_weld_in_queue.erase(bv)
		if not is_instance_valid(bv) or not _shard_set.has(bv):
			continue
		var rb := bv as RigidBody3D
		if rb.linear_velocity.length() > 0.5 or not is_landed(rb):
			_weld_pool[bv] = tick
			continue
		var target: Dictionary = e["target"]
		if target.is_empty() or not _wclusters.has(target):
			# 同 chunk 的首个条目建簇、后续条目按 chunk id 复
			# 用（条目跨 tick 执行时也成立）；簇中途死亡则重建。
			var cid := int(e.get("chunk", -1))
			var mapped: Variant = _weld_pending_targets.get(cid)
			if cid > 0 and mapped != null and _wclusters.has(mapped):
				target = mapped
			else:
				target = _weld_new_cluster(String(e["tier"]))
				if cid > 0:
					_weld_pending_targets[cid] = target
		_weld_add_shard(target, rb)
		touched[target] = true
		done += 1
		perf_stats["weld_queue_executed"] = \
			int(perf_stats["weld_queue_executed"]) + 1
		perf_stats["weld_queue_wait_max"] = maxi(
			int(perf_stats["weld_queue_wait_max"]),
			tick - int(e["tick"]))
	for cl in touched.keys():
		cl["dirty"] = true
		_weld_dirty[cl] = true
	# 脏集每 tick 重建而非逐键 erase：簇字典作键后内容仍会
	# 增员突变、哈希随之改变，erase 按旧哈希必然落空（实测
	# 脏簇永不移除、每 tick 全量重传 ~199 次/tick）。重建在
	# 插入时刻以当前内容定哈希，未到期簇留待下 tick。
	var pending: Dictionary = {}
	for cl in _weld_dirty.keys():
		if not _wclusters.has(cl):
			continue
		var last := int(cl.get("last_upload_tick", -100000))
		if _weld_queue.is_empty() or tick - last >= 5:
			_weld_upload(cl)
			cl["last_upload_tick"] = tick
		else:
			pending[cl] = true
	_weld_dirty = pending
	perf_stats["weld_queue_backlog_max"] = maxi(
		int(perf_stats["weld_queue_backlog_max"]), _weld_queue.size())

func _weld_chunk_component(cand: Array, comp: Array) -> Array:
	# 分量档位：任一成员为 near 则整分量走 near（更保守）
	var tier := "far"
	for ci in comp:
		if String(cand[int(ci)]["tier"]) == "near":
			tier = "near"
	var tp := _m2_tier_params(tier)
	var max_members := int(tp["max_members"])
	var max_span := float(tp["max_span_m"])
	# 与既有簇相邻 → 优先并入最早的那个簇
	var touched: Dictionary = {}
	for cl in _wclusters:
		var hit := false
		for ci in comp:
			if (cl["aabb"] as AABB).grow(0.06).intersects(
					cand[int(ci)]["aabb"] as AABB):
				hit = true
				break
		if hit:
			touched = cl
			break
	# 按 fid 顺序贪心分块：首块进 touched 簇（计入其既有成员
	# 数与 AABB），装不下（成员数/跨度超限）时该片起新块去新
	# 簇——不许因「单片也要有去处」而强塞进已满的 touched 簇
	# （第十四轮实测教训：单片分量逐 pass +1 把上限绕穿、长
	# 出 214 片的巨簇）。单片自身超跨时自成一簇。
	var chunks: Array = []          # [{list, to_touched}]
	var cur: Array = []
	var cur_aabb := AABB()
	var cur_has := false
	var cur_to_touched := not touched.is_empty()
	var base_count := 0
	if cur_to_touched:
		base_count = (touched["members"] as Dictionary).size()
		cur_aabb = touched["aabb"]
		cur_has = true
	for ci in comp:
		var a: AABB = cand[int(ci)]["aabb"]
		var merged := a if not cur_has else cur_aabb.merge(a)
		var over_count := base_count + cur.size() + 1 > max_members
		var over_span := cur_has and merged.size.length() > max_span
		if over_count or over_span:
			if not cur.is_empty():
				chunks.append({"list": cur,
					"to_touched": cur_to_touched})
				cur = []
			# 后续块一律去新簇（base/跨度从本片重新计）
			base_count = 0
			cur_has = false
			cur_to_touched = false
			merged = a
		cur.append(ci)
		cur_aabb = merged
		cur_has = true
	if not cur.is_empty():
		chunks.append({"list": cur, "to_touched": cur_to_touched})
	# 产出 chunk 描述（不执行）：target 为既有簇或空字典
	# （执行时新建）；bodies 为按 fid 序的碎片体清单。
	var out: Array = []
	for ch in chunks:
		var bodies: Array = []
		for ci in ch["list"]:
			bodies.append(cand[int(ci)]["body"])
		out.append({"bodies": bodies,
			"target": touched if bool(ch["to_touched"]) else {},
			"tier": tier})
	return out

func _weld_new_cluster(tier: String) -> Dictionary:
	var body := StaticBody3D.new()
	body.name = "WeldCluster_%d" % _wcluster_seq
	_wcluster_seq += 1
	body.collision_layer = 1
	body.collision_mask = 0
	body.physics_material_override = _phys_mat()
	_parent.add_child(body)
	# 与阶段七簇同约定：簇的世界变换钉成恒等，子节点局部变
	# 换即世界变换（街区多实例下塔根带偏移、此约定保证一致）
	body.global_transform = Transform3D.IDENTITY
	var mi := MeshInstance3D.new()
	mi.name = "weld_mesh"
	body.add_child(mi)
	var cl := {"body": body, "mesh_node": mi, "members": {},
		"shapes": {}, "member_aabbs": {}, "aabb": AABB(),
		"has_aabb": false, "tier": tier, "cooldown_until": -1,
		"buffers": {}, "dirty": false}
	_wclusters.append(cl)
	for ob in bodies:
		if ob is CollapseBody and is_instance_valid(ob):
			body.add_collision_exception_with(ob as PhysicsBody3D)
			(ob as PhysicsBody3D).add_collision_exception_with(body)
	return cl

func _weld_add_shard(cl: Dictionary, b: RigidBody3D) -> void:
	var e: Dictionary = _shard_set[b]
	var fid := int(e["fid"])
	var xf := b.global_transform
	var body := cl["body"] as StaticBody3D
	for k in b.get_children():
		if k is CollisionShape3D:
			b.remove_child(k)
			body.add_child(k)
			(k as Node3D).transform = xf
			(cl["shapes"] as Dictionary)[fid] = k
		elif k is MeshInstance3D:
			b.remove_child(k)
			k.queue_free()
	(cl["members"] as Dictionary)[fid] = xf
	_weld_append_member(cl, fid)
	var ab := _aabb_of_fid_xf(fid, xf)
	(cl["member_aabbs"] as Dictionary)[fid] = ab
	if bool(cl["has_aabb"]):
		cl["aabb"] = (cl["aabb"] as AABB).merge(ab)
	else:
		cl["aabb"] = ab
		cl["has_aabb"] = true
	var rec: Dictionary = _frags[fid]
	rec["carrier"] = body
	rec["merged"] = true
	rec["merged_xf"] = xf
	rec["visual"] = cl["mesh_node"]
	if bool(e.get("counted", false)):
		_shard_active -= 1
	_shard_set.erase(b)
	_landed_state.erase(b)
	_landed_since.erase(b)
	_aabb_cache.erase(b)
	bodies.erase(b)
	perf_stats["weld_merges"] = int(perf_stats["weld_merges"]) + 1
	perf_stats["merged_shards"] = int(perf_stats["merged_shards"]) + 1
	b.queue_free()

## 把一个成员的网格（按材质分组）增量追加进簇的顶点缓冲：
## 只变换该成员自己的顶点（全量重烘焙的成本教训见 §6.7：
## 街区塌落期每 10 tick 对整簇重变换是脚本侧主要开销）。
## 通道口径（第十七轮补全）：VERTEX/NORMAL/INDEX 之外，同
## 步搬运成员自带的 TEX_UV 与 COLOR（第十四轮只带前三者、
## 带贴图材质会丢 UV）。同组内成员通道有无不一致时按缺失
## 补齐（UV 补零、COLOR 补白）保持数组等长；UV 不随变换改
## 值（贴图坐标与几何变换无关）。切线（TANGENT）仍不带：
## 源网格无法线贴图、引擎可由 UV/法线在着色时求导，本项
## 留账。本项目墙/板源网格本身无 UV（只有柱 BoxMesh 带），
## 搬运对无 UV 成员即补零、与第十四轮视觉等价。
func _weld_append_member(cl: Dictionary, fid: int) -> void:
	var buffers: Dictionary = cl["buffers"]
	var rec: Dictionary = _frags[fid]
	var mesh: Mesh = rec["mesh"]
	var xf: Transform3D = cl["members"][fid]
	var basis := xf.basis
	for s in mesh.get_surface_count():
		var mat: Material = mesh.surface_get_material(s)
		if not buffers.has(mat):
			buffers[mat] = {"v": PackedVector3Array(),
				"n": PackedVector3Array(),
				"i": PackedInt32Array(), "vc": 0,
				"uv": PackedVector2Array(), "has_uv": false,
				"col": PackedColorArray(), "has_col": false}
		var g: Dictionary = buffers[mat]
		var arrs := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrs[Mesh.ARRAY_NORMAL]
		# 可选通道槽可能为 Nil，须先以无类型承接
		var idx := PackedInt32Array()
		var idx_var: Variant = arrs[Mesh.ARRAY_INDEX]
		if idx_var != null:
			idx = idx_var
		var uvs := PackedVector2Array()
		var uv_var: Variant = arrs[Mesh.ARRAY_TEX_UV]
		if uv_var != null:
			uvs = uv_var
		var cols := PackedColorArray()
		var col_var: Variant = arrs[Mesh.ARRAY_COLOR]
		if col_var != null:
			cols = col_var
		var gv: PackedVector3Array = g["v"]
		var gn: PackedVector3Array = g["n"]
		var gi: PackedInt32Array = g["i"]
		var guv: PackedVector2Array = g["uv"]
		var gcol: PackedColorArray = g["col"]
		var base := int(g["vc"])
		var nv := verts.size()
		for vi in nv:
			gv.append(xf * verts[vi])
			gn.append((basis * norms[vi]).normalized())
		# UV：本成员带且与顶点等长才搬运；组内通道有无切换
		# 时给既有/新顶点补零，保持与顶点数组等长。
		if uvs.size() == nv and nv > 0:
			if not bool(g["has_uv"]):
				for _z in base:
					guv.append(Vector2.ZERO)
				g["has_uv"] = true
			guv.append_array(uvs)
			perf_stats["weld_uv_members"] = \
				int(perf_stats["weld_uv_members"]) + 1
		elif bool(g["has_uv"]):
			for _z in nv:
				guv.append(Vector2.ZERO)
		# COLOR：同口径（缺失补白，与引擎缺省顶点色一致）。
		if cols.size() == nv and nv > 0:
			if not bool(g["has_col"]):
				for _z in base:
					gcol.append(Color.WHITE)
				g["has_col"] = true
			gcol.append_array(cols)
		elif bool(g["has_col"]):
			for _z in nv:
				gcol.append(Color.WHITE)
		if idx.is_empty():
			for vi in nv:
				gi.append(base + vi)
		else:
			for ii in idx:
				gi.append(base + int(ii))
		g["v"] = gv
		g["n"] = gn
		g["i"] = gi
		g["uv"] = guv
		g["col"] = gcol
		g["vc"] = base + nv

## 从缓冲上传为 ArrayMesh 并赋给簇网格节点（先建后换：新
## 网格建好才赋值，节点不销毁、可见表示不中断）。
func _weld_upload(cl: Dictionary) -> void:
	cl["dirty"] = false
	var buffers: Dictionary = cl["buffers"]
	if buffers.is_empty():
		return
	var am := ArrayMesh.new()
	var mats: Array = buffers.keys()
	mats.sort_custom(func(x: Material, y: Material) -> bool:
		return x.get_instance_id() < y.get_instance_id())
	for mat in mats:
		var g: Dictionary = buffers[mat]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = g["v"]
		arr[Mesh.ARRAY_NORMAL] = g["n"]
		arr[Mesh.ARRAY_INDEX] = g["i"]
		if bool(g.get("has_uv", false)):
			arr[Mesh.ARRAY_TEX_UV] = g["uv"]
		if bool(g.get("has_col", false)):
			arr[Mesh.ARRAY_COLOR] = g["col"]
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		if mat != null:
			am.surface_set_material(am.get_surface_count() - 1, mat)
	var mi := cl["mesh_node"] as MeshInstance3D
	mi.mesh = am
	mi.custom_aabb = (cl["aabb"] as AABB).grow(0.5)
	perf_stats["weld_rebuilds"] = int(perf_stats["weld_rebuilds"]) + 1

## 成员被放回（再裂）后缓冲无法增量删除：按剩余成员全量
## 重建缓冲并立即上传（低频路径，成本可接受）；簇空则销毁。
func _weld_rebake(cl: Dictionary) -> void:
	var members: Dictionary = cl["members"]
	if members.is_empty():
		_wclusters.erase(cl)
		(cl["body"] as Node).queue_free()
		return
	# 再裂重烘焙保持立即执行（低频路径），成员数计入摊销账
	# 供对照（不占 weld_budget_per_tick 队列预算）。
	perf_stats["weld_rebake_members"] = \
		int(perf_stats["weld_rebake_members"]) + members.size()
	cl["buffers"] = {}
	var fids: Array = members.keys()
	fids.sort()
	for fid in fids:
		_weld_append_member(cl, int(fid))
	_weld_upload(cl)

func _weld_recompute_aabb(cl: Dictionary) -> void:
	var first := true
	for fid in (cl["member_aabbs"] as Dictionary).keys():
		var ab: AABB = cl["member_aabbs"][fid]
		if first:
			cl["aabb"] = ab
			first = false
		else:
			cl["aabb"] = (cl["aabb"] as AABB).merge(ab)
	cl["has_aabb"] = not first

## 再裂入口：冲击点 point、放回半径 radius、冲击速度 vel。
## 簇 AABB 与冲击点距离 ≤0.5m 才受理（防擦边误触）；成员原
## 点在半径内者放回独立刚体，继承 vel 的 impulse_frac 份额
## 加径向散射；余部重建。返回放回成员数。
func apply_impact(point: Vector3, radius: float, vel: Vector3) -> int:
	if not _m2_on:
		return 0
	var rb: Dictionary = _m2.get("rebreak", {})
	var frac := float(rb.get("impulse_frac", 0.45))
	var total := 0
	for cl in _wclusters.duplicate():
		if _perf_tick < int(cl["cooldown_until"]):
			continue
		var aabb: AABB = cl["aabb"]
		var cp := Vector3(
			clampf(point.x, aabb.position.x, aabb.end.x),
			clampf(point.y, aabb.position.y, aabb.end.y),
			clampf(point.z, aabb.position.z, aabb.end.z))
		if cp.distance_to(point) > 0.5:
			continue
		var rel: Array = []
		for fid in (cl["members"] as Dictionary).keys():
			var xf: Transform3D = cl["members"][fid]
			if xf.origin.distance_to(point) <= radius:
				rel.append(int(fid))
		if rel.is_empty():
			continue
		rel.sort()
		for fid in rel:
			_weld_release(cl, fid, point, vel, frac)
		cl["cooldown_until"] = _perf_tick \
			+ int(rb.get("cooldown_ticks", 15))
		perf_stats["rebreak_events"] = int(perf_stats["rebreak_events"]) + 1
		perf_stats["rebreak_released"] = int(perf_stats["rebreak_released"]) \
			+ rel.size()
		total += rel.size()
		_weld_rebake(cl)
	return total

func _weld_release(cl: Dictionary, fid: int, point: Vector3,
		vel: Vector3, frac: float) -> void:
	var xf: Transform3D = cl["members"][fid]
	var shape: Object = (cl["shapes"] as Dictionary).get(fid)
	if shape != null and is_instance_valid(shape):
		(cl["body"] as Node).remove_child(shape as Node)
		(shape as Node).queue_free()
	(cl["shapes"] as Dictionary).erase(fid)
	(cl["members"] as Dictionary).erase(fid)
	(cl["member_aabbs"] as Dictionary).erase(fid)
	_weld_recompute_aabb(cl)
	var rec: Dictionary = _frags[fid]
	# 先断开与焊接网格的引用再生成刚体：_detach_frag_visual
	# 会销毁 rec["visual"]，而它此刻指向全簇共享的焊接节点
	rec["visual"] = null
	rec["carrier"] = null
	rec["merged"] = false
	rec.erase("merged_xf")
	var away := xf.origin - point
	away.y = 0.0
	if away.length() < 0.05:
		var ga := float(fid) * 2.39996
		away = Vector3(cos(ga), 0.0, sin(ga))
	away = away.normalized()
	var v := vel * frac + away * (vel.length() * frac * 0.3)
	var nb := spawn_shard(fid, xf, v, Vector3.ZERO)
	# 出生宽限：碎片在源簇体积内生成、与簇内静态邻片形状互
	# 嵌，无例外时求解器以穿透修正把它高速弹射（实测可穿地
	# 18m）。给 grace_ticks 内对源簇的碰撞例外、到期恢复——
	# 与阶段四「碎片在段体 AABB 内出生」的例外同口径。
	if nb != null:
		var rb2: Dictionary = _m2.get("rebreak", {})
		nb.add_collision_exception_with(cl["body"] as PhysicsBody3D)
		_cluster_grace[nb] = {"cluster": cl["body"],
			"until": _perf_tick + int(rb2.get("grace_ticks", 45))}

## 冲击检测：只认「大件」——管理器内块体（CollapseBody、
## 取最低采样点）与登记的外部冲击体，速度超阈且进入簇邻
## 域才受理。普通单片碎片不作冲击源：规格口径是「大件高
## 速撞击簇」，若碎片雨也能触发，塌落期堆体会被自身落屑
## 反复搅动（街区实测：合并-再裂循环百余次、安全网风暴）。
func _m2_detect_impacts() -> void:
	if _wclusters.is_empty():
		return
	var rb: Dictionary = _m2.get("rebreak", {})
	var thr := float(rb.get("speed_mps", 6.0))
	var rad := float(rb.get("radius_m", 2.2))
	for body in bodies:
		if not is_instance_valid(body):
			continue
		if not (body is CollapseBody):
			continue
		var r := body as RigidBody3D
		if r.freeze or r.linear_velocity.length() < thr:
			continue
		apply_impact(body_lowest_point(r as CollapseBody), rad,
			r.linear_velocity)
	for imp in _impactors:
		var ib: Variant = (imp as Dictionary)["body"]
		if ib == null or not is_instance_valid(ib):
			continue
		var r := ib as RigidBody3D
		if r.linear_velocity.length() >= thr:
			apply_impact(r.global_position
				+ Vector3(0.0, -float((imp as Dictionary)["drop"]), 0.0),
				rad, r.linear_velocity)

## 外部查询：当前焊接簇清单（成员数/质心/AABB/档位）。
func weld_clusters_info() -> Array:
	var out: Array = []
	for cl in _wclusters:
		var members: Dictionary = cl["members"]
		var c := Vector3.ZERO
		for fid in members.keys():
			c += (members[fid] as Transform3D).origin
		if not members.is_empty():
			c /= float(members.size())
		out.append({"members": members.size(), "centroid": c,
			"aabb": cl["aabb"], "tier": String(cl["tier"])})
	return out
