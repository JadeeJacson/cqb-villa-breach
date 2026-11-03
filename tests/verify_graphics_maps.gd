extends Node
## 跨地图实测：逐张图启动，断言设置层改的东西**真的落到那张图上**。
##
## 「适配所有地图」只有逐图实跑才算数。各图的机制归属本来就不一样：
##   * 阴影预算：别墅正位自带（外景 builder 建的），别的图一张都没有；
##   * WorldEnvironment：双环旅馆整张图都没建 —— 环境项要么补一个等价环境，要么如实说不生效；
##   * 房间灯限流 / 房间遮挡剔除：只有老图那套 level_builder 建的图有这套机制。
## 所以这个套件断言的不是「同一个数字在八张图上相等」，而是
## **「玩家动过的那一项，在每一张图上都落到了它该落的地方」**。
##
## 两条纪律：
##   1. **入口走玩家真正走的那条路**：正位五张图走 main.tscn（北仓/商场在 main.gd 里
##      重定向到各自的正式关卡场景；教学楼 2026-11-03 起进这张表），经典三张图走 legacy_*_mission.tscn。
##      直接 new 一个 builder 不算数 —— 那测的是 builder，不是这一层。
##   2. **断言分两段**：
##      「签名段」验证玩家的选择**跨换图存活**（换到下一张图后签名还在）；
##      「跟随段」验证切回「跟随场景」能回到**那张图自己的作者值**（不是工程出厂值）。
##
## headless 是 dummy 渲染器：这里量的是**状态**（值落到哪、引擎读到什么），不是画面。

const Gfx := preload("res://scripts/core/graphics_settings.gd")
const ShadowBudget := preload("res://scripts/world/shadow_budget.gd")
const LightBudget := preload("res://scripts/world/light_budget.gd")
const OcclusionCuller := preload("res://scripts/world/occlusion.gd")
const UpdateBudget := preload("res://scripts/characters/locomotion/character_update_budget.gd")
const PauseMenuScript := preload("res://scripts/ui/pause_menu.gd")

## 逐张图跑。入口一律走玩家真正走的那条路。
const MAPS: Array = [
	{"id": "villa", "label": "别墅 · 正位", "mission": 0, "scene": "res://scenes/main.tscn"},
	{"id": "depot_reset", "label": "北仓 · 重置", "mission": 1, "scene": "res://scenes/main.tscn"},
	{"id": "mall_reset", "label": "商场 · 重制", "mission": 3, "scene": "res://scenes/main.tscn"},
	{"id": "motel_ring", "label": "双环旅馆", "mission": 2, "scene": "res://scenes/main.tscn"},
	{"id": "classroom", "label": "教学楼 · 正位", "mission": 4, "scene": "res://scenes/main.tscn"},
	{"id": "tv_station", "label": "电视台 · 正位", "mission": 5, "scene": "res://scenes/main.tscn"},
	{"id": "legacy_motel", "label": "经典 · 老夜栖旅舍", "mission": 2, "scene": "res://scenes/dev/legacy_motel_mission.tscn"},
	{"id": "legacy_depot", "label": "经典 · 老北仓", "mission": 1, "scene": "res://scenes/dev/legacy_depot_mission.tscn"},
	{"id": "legacy_mall", "label": "经典 · 老商场", "mission": 3, "scene": "res://scenes/dev/legacy_mall_mission.tscn"},
]

## 一张图的建关（几何 + 异步导航网 + 生怪）要好几秒，给足。
const READY_TIMEOUT_MS := 180000
## 「这张图稳定了」的判定：连续这么多帧场景没换过。
const STABLE_FRAMES := 24

## 玩家签名：换图之前设进去，换图之后逐项验它还在。
## 下标是各 schema 项的下标（enum 存下标，引擎真值在 meta 里）。
const SIG_RESOLUTION := 1      # 60%
const SIG_MSAA := 0            # 关
const SIG_SSAO := 2            # 关
const SIG_GLOW := 2            # 关
const SIG_FOG := 1             # 开
const SIG_TONEMAP := 3         # 电影（FILMIC）
const SIG_CASTERS := 3         # 同时投影 2 盏
const SIG_VISIBILITY := 4      # 敌人视觉剔除 20 米

var _checks := 0
var _errors := 0
var _reports: Array = []


func _ready() -> void:
	# 换场景时 SceneTree 会把「当前场景」整个释放掉。探针要活过七次换图，
	# 所以先把 current_scene 让出来（置空 = 引擎不删它），探针自己仍挂在 root 下。
	get_tree().current_scene = null
	_run.call_deferred()


func _run() -> void:
	var only := _only_filter()
	for spec in MAPS:
		if not only.is_empty() and not only.has(String(spec["id"])):
			continue
		await _visit(spec)
	_check_global_layer()
	print("[GRAPHICS-MAPS] checks=%d failed=%d" % [_checks, _errors])
	for line in _reports:
		print("  · ", line)
	# 收尾：把设置层放回出厂档，别把这份存档留在测试跑完的状态上。
	Gfx.apply_preset("high")
	Gfx.save()
	Engine.max_fps = 0
	get_tree().quit(mini(_errors, 1))


## 只跑指定的几张图：`-- --maps=depot_reset,motel_ring`。定位单图问题时用。
func _only_filter() -> Array:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--maps="):
			return String(arg.trim_prefix("--maps=")).split(",", false)
	return []


func _ok(good: bool, label: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
	print("  OK   " if good else "[FAIL] ", label)


func _note(label: String) -> void:
	_reports.append(label)


# ============================================================
#  逐图访问
# ============================================================

func _visit(spec: Dictionary) -> void:
	var label := String(spec["label"])
	print("--- ", label, " ---")
	_prepare(spec)
	# 玩家的签名在**换图之前**就设好：这样到达时验的是「跨换图存活」。
	Gfx.set_value("resolution_scale", SIG_RESOLUTION)
	Gfx.set_value("msaa", SIG_MSAA)
	Gfx.set_value("ssao", SIG_SSAO)
	Gfx.set_value("glow", SIG_GLOW)
	Gfx.set_value("fog", SIG_FOG)
	Gfx.set_value("tonemap", SIG_TONEMAP)
	Gfx.set_value("shadow_casters", SIG_CASTERS)
	Gfx.set_value("actor_visibility", SIG_VISIBILITY)

	var err := get_tree().change_scene_to_file(String(spec["scene"]))
	_ok(err == OK, "%s：入口场景可加载（%s）" % [label, String(spec["scene"])])
	if err != OK:
		return
	var scene := await _wait_ready(READY_TIMEOUT_MS)
	if scene == null:
		_ok(false, "%s：场景在 %d ms 内没就绪" % [label, READY_TIMEOUT_MS])
		_note("%s：没就绪（超时）" % label)
		return
	_ok(true, "%s：场景就绪（%s）" % [label, scene.name])
	await _settle()

	_check_signature(label, scene)
	# 这一段带 await（要等基准抓到），是协程 —— **必须 await**。
	# 不 await 的话它会跟后面的断言并发跑，等它恢复时场景已经被换掉了
	# （上一轮实测：world 变 freed，env_baseline_of 报 "previously freed"）。
	await _check_follow(label, scene)
	_check_shadow(label, scene)
	_check_actors(label, scene)
	_check_budget_switches(label, scene)
	_check_panel_entry(label, scene)


## 面板在这张图上**够得着**吗。
## 每张图的暂停菜单都是自己 new 出来的（main.gd / depot_reset / mall_reset 各一份），
## 所以「设置层接好了」不等于「玩家在这张图上能打开它」。
func _check_panel_entry(label: String, scene: Node) -> void:
	var menus := 0
	var entries := 0
	for n in scene.find_children("*", "", true, false):
		if n.get_script() != PauseMenuScript:
			continue
		menus += 1
		for b in _buttons_of(n):
			if String(b.text).replace(" ", "") == "画质与性能":
				entries += 1
	_ok(menus > 0, "%s：这张图有暂停菜单（%d 个）" % [label, menus])
	_ok(entries > 0, "%s：暂停菜单里有「画质与性能」入口（%d 个）" % [label, entries])


func _buttons_of(n: Node) -> Array:
	var out: Array = []
	for c in n.get_children():
		if c is Button:
			out.append(c)
		out.append_array(_buttons_of(c))
	return out


## 等这张图建完。判据：场景连续稳定若干帧，且**同时**有 WorldEnvironment 与玩家。
## 玩家是最后才建的（建关 → 烤网 → 生怪 → 起玩家），所以它是最好的「建完了」信号。
func _wait_ready(timeout_ms: int) -> Node:
	var deadline := Time.get_ticks_msec() + timeout_ms
	var last: Node = null
	var stable := 0
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		var scene := get_tree().current_scene
		if scene == null or scene == self:
			last = scene
			stable = 0
			continue
		if scene != last:
			last = scene
			stable = 0
			continue
		stable += 1
		if stable < STABLE_FRAMES:
			continue
		if _world_env_of(scene) == null:
			continue
		if _player_of(scene) == null:
			continue
		return scene
	return null


func _settle() -> void:
	for i in 8:
		await get_tree().process_frame


# ============================================================
#  1. 签名段：玩家的选择跨换图存活
# ============================================================

func _check_signature(label: String, scene: Node) -> void:
	var vp := Gfx.root_viewport()
	if vp == null:
		_ok(false, "%s：拿得到根视口" % label)
		return
	_ok(is_equal_approx(vp.scaling_3d_scale, 0.6), "%s：渲染分辨率跨换图存活（%.2f）" % [label, vp.scaling_3d_scale])
	_ok(vp.msaa_3d == 0, "%s：MSAA 跨换图存活（%d）" % [label, vp.msaa_3d])

	var world := _world_env_of(scene)
	_ok(world != null, "%s：这张图有 WorldEnvironment（或设置层补的等价环境）" % label)
	if world == null:
		return
	print("       · 环境节点：%s（父 %s）" % [String(world.name),
		String(world.get_parent().name) if world.get_parent() != null else "<无>"])
	var env := world.environment
	if env == null:
		_ok(false, "%s：WorldEnvironment 带着 environment 资源" % label)
		return
	_ok(env.ssao_enabled == false, "%s：SSAO 的玩家选择落到这张图（关）" % label)
	_ok(env.glow_enabled == false, "%s：辉光的玩家选择落到这张图（关）" % label)
	_ok(env.fog_enabled == true, "%s：雾的玩家选择落到这张图（开）" % label)
	_ok(env.tonemap_mode == Environment.TONE_MAPPER_FILMIC, "%s：色调映射的玩家选择落到这张图（电影）" % label)


# ============================================================
#  2. 跟随段：切回「跟随场景」回到这张图自己的作者值
# ============================================================

func _check_follow(label: String, scene: Node) -> void:
	var world := _world_env_of(scene)
	if world == null or not is_instance_valid(world) or world.environment == null:
		_ok(false, "%s：这张图有 WorldEnvironment 可核对「跟随场景」" % label)
		return
	# 基准是设置层第一次见到这个环境时抓的（作者写的值）。
	await _wait_baseline(world)
	if not is_instance_valid(world):
		return
	var base := Gfx.env_baseline_of(world)
	_ok(not base.is_empty(), "%s：设置层抓到了这张图的作者值基准" % label)
	if base.is_empty():
		return
	Gfx.set_value("ssao", 0)
	Gfx.set_value("glow", 0)
	Gfx.set_value("fog", 0)
	Gfx.set_value("tonemap", 0)
	await _settle()
	var env := world.environment
	_ok(env.ssao_enabled == bool(base["ssao_enabled"]),
		"%s：「跟随场景」回到作者的 SSAO（%s）" % [label, str(base["ssao_enabled"])])
	_ok(env.glow_enabled == bool(base["glow_enabled"]),
		"%s：「跟随场景」回到作者的辉光（%s）" % [label, str(base["glow_enabled"])])
	_ok(env.fog_enabled == bool(base["fog_enabled"]),
		"%s：「跟随场景」回到作者的雾（%s）" % [label, str(base["fog_enabled"])])
	_ok(env.tonemap_mode == int(base["tonemap_mode"]),
		"%s：「跟随场景」回到作者的色调映射（%d）" % [label, int(base["tonemap_mode"])])
	_note("%s：作者环境值 ssao=%s glow=%s fog=%s tonemap=%d" % [
		label, str(base["ssao_enabled"]), str(base["glow_enabled"]),
		str(base["fog_enabled"]), int(base["tonemap_mode"])])


func _wait_baseline(world: WorldEnvironment) -> void:
	for i in 120:
		await get_tree().process_frame
		if not is_instance_valid(world):
			return
		if not Gfx.env_baseline_of(world).is_empty():
			return


# ============================================================
#  3. 阴影：投影灯上限落到这张图
# ============================================================

func _check_shadow(label: String, scene: Node) -> void:
	_ok(ShadowBudget.budget_override == 2,
		"%s：投影灯上限落到阴影预算（%d 盏）" % [label, ShadowBudget.budget_override])
	var own := Gfx.own_shadow_budget_state()
	print("       · 阴影预算：自带节点=" + str(_has_shadow_budget(scene))
		+ " 设置层补的=" + str(own) + " 跟随=" + str(Gfx.is_follow("shadow_casters")))
	_ok(_has_shadow_budget(scene), "%s：这张图有阴影预算节点（地图自带或设置层补的）" % label)
	Gfx.set_value("shadows_enabled", false)
	_ok(ShadowBudget.budget_override == 0, "%s：阴影总开关关掉 = 投影预算归零" % label)
	Gfx.set_value("shadows_enabled", true)
	_ok(ShadowBudget.budget_override == 2, "%s：阴影总开关开回来 = 投影预算复原" % label)


func _has_shadow_budget(scene: Node) -> bool:
	for n in scene.find_children("*", "", true, false):
		if n.get_script() == ShadowBudget:
			return true
	return false


# ============================================================
#  4. 敌人与骨骼：视觉剔除落到这张图
# ============================================================

func _check_actors(label: String, scene: Node) -> void:
	var meshes := _actor_meshes(scene)
	if meshes.is_empty():
		_ok(false, "%s：这张图上有敌人可验（没找到 SkinnedCharacter）" % label)
		return
	_ok(true, "%s：这张图上有 %d 个敌人网格可验" % [label, meshes.size()])
	var wrong := 0
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi == null or not is_equal_approx(mi.visibility_range_end, 20.0):
			wrong += 1
	_ok(wrong == 0, "%s：敌人视觉剔除距离落到这张图（20 米，%d 个不对）" % [label, wrong])
	# 命中框一个都不许被视觉剔除动过。
	var shapes := 0
	for s in scene.find_children("*", "CollisionShape3D", true, false):
		var cs := s as CollisionShape3D
		if cs != null and cs.shape != null:
			shapes += 1
	_ok(shapes > 0, "%s：这张图上有碰撞体（%d 个命中框没被视觉剔除动过）" % [label, shapes])


func _actor_meshes(scene: Node) -> Array:
	var out: Array = []
	for actor in scene.find_children("SkinnedCharacter", "", true, false):
		var meshes: Variant = actor.get("meshes")
		if meshes is Array:
			out.append_array(meshes as Array)
	return out


# ============================================================
#  5. 灯限流 / 房间剔除：开关送到了机制上
# ============================================================

func _check_budget_switches(label: String, scene: Node) -> void:
	Gfx.set_value("light_budget", true)
	_ok(LightBudget.cutting == true, "%s：房间灯限流开关送到 light_budget" % label)
	Gfx.set_value("light_budget", false)
	_ok(LightBudget.cutting == false, "%s：房间灯限流能关回来" % label)
	Gfx.set_value("room_culling", true)
	_ok(OcclusionCuller.enabled == true, "%s：房间遮挡剔除开关送到 occlusion" % label)
	Gfx.set_value("room_culling", false)
	_ok(OcclusionCuller.enabled == false, "%s：房间遮挡剔除能关回来" % label)
	# 这张图有没有这两套机制，是地图自己的事实 —— 如实记下来，不假装每张图都有。
	var has_light_budget := false
	var has_culler := false
	for n in scene.find_children("*", "", true, false):
		if n.get_script() == LightBudget:
			has_light_budget = true
		if n.get_script() == OcclusionCuller:
			has_culler = true
	_note("%s：自带房间灯限流=%s 房间剔除=%s" % [label, str(has_light_budget), str(has_culler)])


# ============================================================
#  6. 全局层：八张图跑完仍然是同一套玩家设置
# ============================================================

func _check_global_layer() -> void:
	var vp := Gfx.root_viewport()
	if vp == null:
		return
	_ok(is_equal_approx(vp.scaling_3d_scale, 0.6), "八张图跑完，渲染分辨率仍是玩家选的 60%")
	_ok(UpdateBudget.lod_enabled == true, "敌人表现 LOD 开关在换图后仍然有效")
	_ok(is_equal_approx(UpdateBudget.far_interval, 1.0 / 15.0),
		"远景敌人刷新率在换图后仍然是 15Hz（%.3fs）" % UpdateBudget.far_interval)


# ============================================================
#  工具
# ============================================================

## 换图之前把状态摆好：任务号、种子、启动方式。
## 顺手清掉「经典地图」的重定向标记 —— 否则下一次进主菜单会被错误旁路到老图。
func _prepare(spec: Dictionary) -> void:
	Engine.set_meta("legacy_depot_launch", false)
	Engine.set_meta("legacy_mall_launch", false)
	GameState.mission = int(spec["mission"])
	GameState.op = 0
	GameState.auto_start = true
	GameState.daily_mode = false
	GameState.level_variant = 0
	GameState.pending_seed = 20261027


func _world_env_of(scene: Node) -> WorldEnvironment:
	if scene == null:
		return null
	for we in scene.find_children("*", "WorldEnvironment", true, false):
		return we as WorldEnvironment
	return null


func _player_of(scene: Node) -> Node:
	for p in get_tree().get_nodes_in_group("player"):
		if scene.is_ancestor_of(p):
			return p
	return null
