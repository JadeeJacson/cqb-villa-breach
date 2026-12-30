extends Node
## 画质与性能设置层回归：表、预设、落地、存档、面板，五条腿都要钉住。
##
## 重点不是「面板能打开」，而是这三条：
##   1. **默认档逐字等于本层落地前的观感**（出厂值不许被悄悄改掉）。
##   2. **每一项都能被玩家改到**（遍历 schema 逐项改一遍 —— 少一项就红）。
##   3. **敌人相关旋钮不碰判定**：只改 MeshInstance3D 的可见范围与骨骼推进节奏，
##      碰撞体与命中框一个都不许动。
##
## headless 是 dummy 渲染器：这里量的是**状态**（值落到哪、引擎读到什么），
## 不是画面。观感仍要实机看。

const Ui := preload("res://scripts/ui/ui_kit.gd")
const Gfx := preload("res://scripts/core/graphics_settings.gd")
const GraphicsPanel := preload("res://scripts/ui/graphics_panel.gd")
const ShadowBudget := preload("res://scripts/world/shadow_budget.gd")
const LightBudget := preload("res://scripts/world/light_budget.gd")
const OcclusionCuller := preload("res://scripts/world/occlusion.gd")
const UpdateBudget := preload("res://scripts/characters/locomotion/character_update_budget.gd")
const PostFX := preload("res://scripts/ui/post_fx.gd")

var _checks := 0
var _errors := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_schema()
	_check_presets()
	_check_default_baseline()
	await _check_runtime()
	await _check_environment()
	await _check_actors()
	await _check_persistence()
	await _check_panel()
	# 收尾：把设置层放回出厂档，别把这份存档留在测试跑完的状态上。
	Gfx.apply_preset("high")
	Engine.max_fps = 0
	print("[GRAPHICS-SETTINGS] checks=%d failed=%d" % [_checks, _errors])
	get_tree().quit(mini(_errors, 1))


func _ok(good: bool, label: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
	print("  OK   " if good else "[FAIL] ", label)


func _settle() -> void:
	for i in 6:
		await get_tree().process_frame


# ============================================================
#  1. 设置表本身
# ============================================================

func _check_schema() -> void:
	_ok(Gfx.PRESETS.size() == 5, "预设档位 5 档（极致性能/低画质/中/高/最高画质）+ 自定义共 6 档")
	var names: Array[String] = []
	for p in Gfx.PRESETS:
		names.append(String(p["name"]))
	_ok(names == ["极致性能", "低画质", "中", "高", "最高画质"], "六档的名字与顺序照约定（%s）" % ", ".join(names))
	var groups: Array[String] = []
	for g in Gfx.GROUPS:
		groups.append(String(g["id"]))
	_ok(groups == ["display", "render", "shadow", "env", "perf", "actor"], "分组齐：显示/渲染/阴影/环境/性能/敌人与骨骼")
	# 键唯一 + 每项都有名字与说明
	var seen := {}
	var dup := 0
	var missing := 0
	for entry in Gfx.SCHEMA:
		var key := String(entry["key"])
		if seen.has(key):
			dup += 1
		seen[key] = true
		if String(entry.get("name", "")).is_empty() or String(entry.get("hint", "")).is_empty():
			missing += 1
	_ok(dup == 0, "设置键没有重复（重复 %d 个）" % dup)
	_ok(missing == 0, "每一项都有名字与说明（缺 %d 项）" % missing)
	# enum 的选项与引擎真值一一对应
	var bad_enum := 0
	var bad_follow := 0
	for entry in Gfx.SCHEMA:
		if String(entry.get("type", "")) != "enum":
			continue
		var options: Array = entry.get("options", [])
		var meta: Array = entry.get("meta", [])
		if options.size() != meta.size() or options.is_empty():
			bad_enum += 1
			continue
		# 「跟随」项：第一档必须写着「跟随」，且真值是 FOLLOW 哨兵
		if String(options[0]).begins_with("跟随"):
			if int(meta[0]) != Gfx.FOLLOW:
				bad_follow += 1
	_ok(bad_enum == 0, "每个 enum 的选项数与引擎真值数一致（%d 项对不上）" % bad_enum)
	_ok(bad_follow == 0, "「跟随」档位一律映射到 FOLLOW 哨兵（%d 项对不上）" % bad_follow)


# ============================================================
#  2. 预设：每一项都得有值
# ============================================================

func _check_presets() -> void:
	for p in Gfx.PRESETS:
		var table: Dictionary = p["values"]
		var holes: Array[String] = []
		for entry in Gfx.SCHEMA:
			var key := String(entry["key"])
			if not table.has(key):
				holes.append(key)
		_ok(holes.is_empty(), "预设「%s」覆盖全部 %d 项设置（缺 %d）" % [
			String(p["name"]), Gfx.SCHEMA.size(), holes.size()])
	# 每一档的取值都必须在合法区间里（越界值在面板里会显示错）
	var out_of_range := 0
	for p in Gfx.PRESETS:
		for entry in Gfx.SCHEMA:
			var key := String(entry["key"])
			if not (p["values"] as Dictionary).has(key):
				continue
			var raw: Variant = (p["values"] as Dictionary)[key]
			match String(entry.get("type", "")):
				"enum":
					var meta: Array = entry.get("meta", [])
					if int(raw) < 0 or int(raw) >= meta.size():
						out_of_range += 1
				"bool":
					if not (raw is bool):
						out_of_range += 1
	_ok(out_of_range == 0, "预设里没有越界取值（%d 个）" % out_of_range)


# ============================================================
#  3. 默认档 = 本层落地前的出厂观感
# ============================================================

func _check_default_baseline() -> void:
	Gfx.apply_preset("high")
	_ok(Gfx.preset_id == "high", "默认档是「高」")
	_ok(int(Gfx.value_of("resolution_scale")) == 5, "默认渲染分辨率 100%")
	_ok(int(Gfx.value_of("msaa")) == 2, "默认 MSAA 4×（与 project.godot 的 msaa_3d=2 一致）")
	_ok(int(Gfx.value_of("anisotropic")) == 3, "默认各向异性 8×（与 project.godot 的 level=8 一致）")
	_ok(int(Gfx.value_of("shadow_atlas")) == 2, "默认阴影贴图 4096")
	_ok(int(Gfx.value_of("shadow_casters")) == 0, "默认投影灯数「跟随场景」（每张图保持今天的样子）")
	_ok(Gfx.is_follow("shadow_casters"), "默认档的投影灯数确实停在「跟随场景」这一档")
	_ok(bool(Gfx.value_of("shadows_enabled")) == true, "默认阴影开着")
	_ok(int(Gfx.value_of("actor_far_rate")) == 1, "默认远景刷新率 15Hz（与 character_update_budget 的远景档一致）")
	_ok(bool(Gfx.value_of("actor_lod")) == true, "默认敌人表现 LOD 开着")
	_ok(bool(Gfx.value_of("occlusion_culling")) == true, "默认引擎遮挡剔除开着（main.gd 原先写死 true）")
	_ok(bool(Gfx.value_of("room_culling")) == false, "默认房间遮挡剔除关着（制作人判关过）")
	_ok(bool(Gfx.value_of("light_budget")) == false, "默认房间灯限流关着（制作人判关过）")
	# 环境效果默认一律「跟随场景」：别墅与老图的作者值不许被这一层改写
	var follow_env := 0
	for key in ["ssao", "glow", "glow_intensity", "fog", "fog_density", "tonemap"]:
		if int(Gfx.value_of(key)) != 0:
			follow_env += 1
	_ok(follow_env == 0, "默认档的环境效果全部「跟随场景」（%d 项被写死）" % follow_env)
	_ok(Gfx.schema_of("ssao_quality").is_empty(),
		"没有引擎落点的项不摆上面板（SSAO 质量：4.7 的 Environment 已无此属性）")
	_ok(Gfx.meta_of("vrs").size() == 2, "VRS 只有「关闭 / 开启」两档（4.7 的 Viewport.vrs_mode 只有 Disabled/Texture/XR）")
	_ok(int(Gfx.value_of("shadow_filter")) == 0, "默认软阴影过滤「跟随项目」")
	_ok(int(Gfx.value_of("directional_shadow_filter")) == 0, "默认平行光阴影「跟随项目」")


# ============================================================
#  4. 运行时落地
# ============================================================

func _check_runtime() -> void:
	var vp := Gfx.root_viewport()
	_ok(vp != null, "拿得到根视口")
	if vp == null:
		return
	Gfx.set_value("resolution_scale", 0)
	_ok(is_equal_approx(vp.scaling_3d_scale, 0.5), "渲染分辨率落到视口（%.2f）" % vp.scaling_3d_scale)
	Gfx.set_value("upscale_filter", 2)
	_ok(vp.scaling_3d_mode == 2, "放大算法落到视口（FSR 2）")
	Gfx.set_value("max_fps", 1)
	_ok(Engine.max_fps == 60, "帧率上限落到引擎（%d）" % Engine.max_fps)
	Gfx.set_value("msaa", 3)
	_ok(vp.msaa_3d == 3, "MSAA 落到视口（8×）")
	Gfx.set_value("shadow_atlas", 3)
	_ok(vp.positional_shadow_atlas_size == 8192, "阴影贴图尺寸落到视口（%d）" % vp.positional_shadow_atlas_size)
	# shadow_casters 的下标整体后移一位（0 = 跟随场景）：下标 3 = 2 盏
	Gfx.set_value("shadow_casters", 3)
	_ok(ShadowBudget.budget_override == 2, "投影灯上限落到阴影预算（%d）" % ShadowBudget.budget_override)
	Gfx.set_value("shadows_enabled", false)
	_ok(ShadowBudget.budget_override == 0, "阴影总开关关掉 = 投影预算归零")
	Gfx.set_value("shadows_enabled", true)
	# 阴影总开关要**真的**全关，包括平行光 —— 月光影不在 shadow_budget 的账里
	# （单级联，预算化等于户外影子整体消失），所以这一项得亲自管它。
	var sun := DirectionalLight3D.new()
	sun.name = "测试月光"
	sun.shadow_enabled = true
	add_child(sun)
	await _settle()
	Gfx.set_value("shadows_enabled", false)
	_ok(sun.shadow_enabled == false, "阴影总开关关掉 = 平行光的月光影也停")
	Gfx.set_value("shadows_enabled", true)
	_ok(sun.shadow_enabled == true, "阴影总开关开回来 = 平行光投影复原")
	sun.queue_free()
	await get_tree().process_frame
	Gfx.set_value("light_budget", true)
	_ok(LightBudget.cutting == true, "房间灯限流开关落到 light_budget")
	Gfx.set_value("light_budget", false)
	Gfx.set_value("room_culling", true)
	_ok(OcclusionCuller.enabled == true, "房间遮挡剔除开关落到 occlusion")
	Gfx.set_value("room_culling", false)
	Gfx.set_value("occlusion_culling", false)
	_ok(vp.use_occlusion_culling == false, "引擎遮挡剔除开关落到视口")
	Gfx.set_value("occlusion_culling", true)
	_ok(vp.use_occlusion_culling == true, "引擎遮挡剔除能开回来")
	# 这三项以前是「面板上有、引擎里没落点」的：逐个钉住。
	Gfx.set_value("fxaa", true)
	_ok(vp.screen_space_aa == Viewport.SCREEN_SPACE_AA_FXAA,
		"FXAA 落到视口（%d）" % vp.screen_space_aa)
	Gfx.set_value("fxaa", false)
	_ok(vp.screen_space_aa == Viewport.SCREEN_SPACE_AA_DISABLED, "FXAA 能关回来")
	Gfx.set_value("vrs", 1)
	_ok(vp.vrs_mode == 1, "VRS 落到视口（%d）" % vp.vrs_mode)
	Gfx.set_value("vrs", 0)
	_ok(vp.vrs_mode == 0, "VRS 能关回来")
	Gfx.set_value("low_processor_mode", true)
	_ok(OS.is_in_low_processor_usage_mode(), "低处理器模式落到 OS")
	Gfx.set_value("low_processor_mode", false)
	_ok(not OS.is_in_low_processor_usage_mode(), "低处理器模式能关回来")
	Gfx.set_value("post_grain", 0)
	_ok(is_equal_approx(PostFX.grain_amount, 0.0), "胶片颗粒落到 PostFX")
	Gfx.set_value("post_vignette", 1)
	_ok(is_equal_approx(PostFX.vignette_amount, 0.17), "暗角落到 PostFX")

	# 每一项都能被玩家改到 —— 这是「所有设置都让玩家可以调整」的守卫。
	var stuck: Array[String] = []
	for entry in Gfx.SCHEMA:
		var key := String(entry["key"])
		var before: Variant = Gfx.value_of(key)
		var candidate: Variant = before
		match String(entry.get("type", "")):
			"bool":
				candidate = not bool(before)
			"enum":
				var meta: Array = entry.get("meta", [])
				candidate = (int(before) + 1) % meta.size()
			_:
				candidate = before
		Gfx.set_value(key, candidate)
		var after: Variant = Gfx.value_of(key)
		if String(entry.get("type", "")) == "enum" and int(before) == int(after):
			stuck.append(key)
		elif String(entry.get("type", "")) == "bool" and bool(before) == bool(after):
			stuck.append(key)
	_ok(stuck.is_empty(), "schema 里每一项玩家都改得动（%d 项改不动）" % stuck.size())
	Gfx.apply_preset("high")


# ============================================================
#  5. 环境效果：「跟随场景」要能回到作者写的值
# ============================================================

func _check_environment() -> void:
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	var env := Environment.new()
	env.ssao_enabled = true
	env.glow_enabled = true
	env.glow_intensity = 0.32
	env.fog_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	world.environment = env
	add_child(world)
	await _settle()

	Gfx.set_value("ssao", 0)   # 跟随场景
	Gfx.set_value("glow", 0)
	Gfx.set_value("fog", 0)
	Gfx.set_value("tonemap", 0)
	Gfx.apply_scene()
	_ok(env.ssao_enabled == true, "「跟随场景」保留作者的 SSAO（开）")
	_ok(env.glow_enabled == true, "「跟随场景」保留作者的辉光（开）")
	_ok(is_equal_approx(env.glow_intensity, 0.32), "「跟随场景」保留作者的辉光强度 0.32")
	_ok(env.fog_enabled == false, "「跟随场景」保留作者的雾（关）")
	_ok(env.tonemap_mode == Environment.TONE_MAPPER_ACES, "「跟随场景」保留作者的色调映射")

	Gfx.set_value("ssao", 2)
	Gfx.set_value("glow", 2)
	Gfx.set_value("fog", 1)
	Gfx.set_value("tonemap", 3)   # 电影（FILMIC）
	Gfx.apply_scene()
	_ok(env.ssao_enabled == false, "SSAO 可以被玩家关掉")
	_ok(env.glow_enabled == false, "辉光可以被玩家关掉")
	_ok(env.fog_enabled == true, "雾可以被玩家打开")
	_ok(env.tonemap_mode == Environment.TONE_MAPPER_FILMIC, "色调映射可以被玩家改掉")

	Gfx.set_value("ssao", 0)
	Gfx.set_value("glow", 0)
	Gfx.set_value("fog", 0)
	Gfx.set_value("tonemap", 0)
	Gfx.apply_scene()
	_ok(env.ssao_enabled == true, "切回「跟随场景」能恢复作者的 SSAO")
	_ok(env.glow_enabled == true, "切回「跟随场景」能恢复作者的辉光")
	_ok(env.fog_enabled == false, "切回「跟随场景」能恢复作者的雾")
	_ok(env.tonemap_mode == Environment.TONE_MAPPER_ACES, "切回「跟随场景」能恢复作者的色调映射")
	world.queue_free()
	await get_tree().process_frame


# ============================================================
#  6. 敌人与骨骼：只动视觉，不动判定
# ============================================================

func _check_actors() -> void:
	Gfx.set_value("actor_lod", false)
	_ok(UpdateBudget.lod_enabled == false, "敌人表现 LOD 开关落到 character_update_budget")
	Gfx.set_value("actor_lod", true)
	Gfx.set_value("actor_far_rate", 2)   # 10 Hz
	_ok(is_equal_approx(UpdateBudget.far_interval, 1.0 / 10.0), "远景刷新率落到骨骼推进预算（%.3fs）" % UpdateBudget.far_interval)
	Gfx.set_value("actor_far_rate", 1)
	_ok(is_equal_approx(UpdateBudget.far_interval, 1.0 / 15.0), "远景刷新率能回到 15Hz")

	# 视觉剔除只改 MeshInstance3D：碰撞体、命中框、AI 一概不动。
	var holder := Node3D.new()
	add_child(holder)
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	holder.add_child(mesh)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	body.add_child(shape)
	holder.add_child(body)
	await _settle()
	Gfx.set_value("actor_visibility", 3)   # 30 米
	Gfx.apply_actor_visual_range([mesh])
	_ok(is_equal_approx(mesh.visibility_range_end, 30.0), "敌人视觉剔除距离落到网格（%.0f 米）" % mesh.visibility_range_end)
	_ok(shape.shape is BoxShape3D, "命中/碰撞体没被视觉剔除动过")
	Gfx.set_value("actor_visibility", 0)
	Gfx.apply_actor_visual_range([mesh])
	_ok(is_equal_approx(mesh.visibility_range_end, 0.0), "「不剔除」把可见范围还原成 0")
	holder.queue_free()
	await get_tree().process_frame


# ============================================================
#  7. 存档
# ============================================================

func _check_persistence() -> void:
	Gfx.apply_preset("high")
	Gfx.set_value("resolution_scale", 2)
	_ok(Gfx.preset_id == "custom", "改过一项之后档位落回「自定义」")
	Gfx.save()
	Gfx.values.clear()
	Gfx.load_settings()
	_ok(int(Gfx.value_of("resolution_scale")) == 2, "存盘再读档，值还在")
	_ok(Gfx.preset_id == "custom", "读档后档名仍由真值反推（自定义）")
	# 老存档（缺新键）：缺的那几项要有出厂值，不能是空
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "preset", "high")
	cfg.set_value("graphics", "msaa", 1)
	cfg.save(Gfx.PATH)
	Gfx.values.clear()
	Gfx.load_settings()
	_ok(int(Gfx.value_of("msaa")) == 1, "老存档里有的项照读")
	_ok(int(Gfx.value_of("resolution_scale")) == 5, "老存档里没有的项回落出厂值（分辨率 100%）")
	_ok(int(Gfx.value_of("anisotropic")) == 3, "老存档里没有的项回落出厂值（各向异性 8×）")
	Gfx.apply_preset("high")
	Gfx.save()


# ============================================================
#  8. 面板：控件齐、排版干净、预设能切
# ============================================================

func _check_panel() -> void:
	var panel := GraphicsPanel.new()
	add_child(panel)
	panel.open_panel()
	await _settle()

	_ok(panel.visible, "面板能打开")
	var controls := 0
	for c in _all_controls(panel):
		if c is OptionButton or c is CheckButton:
			controls += 1
	var first_group := Gfx.group_entries("display").size()
	_ok(controls == first_group, "当前分组的每一项都有一个控件（%d/%d）" % [controls, first_group])

	# 六组逐个量一遍排版（每组换一次内容）
	var dirty := 0
	for g in Gfx.GROUPS:
		panel._pick_group(String(g["id"]))
		await _settle()
		var bad := Ui.audit(panel)
		for line in bad:
			print("       · ", line)
		if not bad.is_empty():
			dirty += 1
	_ok(dirty == 0, "六个分组的排版都是 0 条违规（%d 组不干净）" % dirty)

	# 预设按钮：点一下，值要真的换掉
	Gfx.set_value("msaa", 0)
	panel._pick_preset("ultra")
	await _settle()
	_ok(int(Gfx.value_of("msaa")) == 3, "点「最高画质」预设后 MSAA 变成 8×")
	_ok(int(Gfx.value_of("shadow_atlas")) == 3, "点「最高画质」预设后阴影贴图变成 8192")
	# 与玩家的控件信号走同一条路：改一项、再改回，按钮和底栏都应即时跟上。
	panel._pick_group("display")
	var named: Button = panel._preset_row.find_child("B:预设-ultra".validate_node_name(), false, false)
	var custom: Button = panel._preset_row.find_child("B:预设-custom".validate_node_name(), false, false)
	_ok(panel._status.text == "当前档：最高画质　·　预设", "具名预设不会被底栏标为自定义")
	var selector: OptionButton = panel._rows.find_child("C:resolution_scale".validate_node_name(), true, false)
	_ok(selector != null and named != null and custom != null, "能找到分辨率、最高画质和自定义控件")
	if selector != null and named != null and custom != null:
		var original := selector.selected
		var changed := (original + 1) % selector.item_count
		selector.select(changed)
		selector.item_selected.emit(changed)
		_ok(Gfx.preset_id == "custom" and custom.disabled and
			custom.get_theme_color("font_disabled_color") == Ui.AMBER and
			named.get_theme_color("font_color") != Ui.AMBER,
			"单项变动后：上次预设取消高亮；只读的自定义标记点亮")
		_ok(panel._status.text == "当前档：自定义", "自定义底栏只写一次档名")
		_ok(panel._rows.find_child("C:resolution_scale".validate_node_name(), true, false) == selector,
			"刷新档位标记不重建正在操作的控件")
		selector.select(original)
		selector.item_selected.emit(original)
		_ok(Gfx.preset_id == "ultra" and named.get_theme_color("font_color") == Ui.AMBER and
			custom.get_theme_color("font_disabled_color") != Ui.AMBER and
			panel._status.text == "当前档：最高画质　·　预设",
			"改回原值时恢复对应预设的底栏和高亮")
	panel._pick_preset("high")
	await _settle()
	_ok(int(Gfx.value_of("msaa")) == 2, "点回「高」预设后 MSAA 回到 4×")
	_ok(panel._status.text == "当前档：高　·　出厂默认", "默认档继续注明出厂默认")
	panel._pick_group("render")
	var toggle: CheckButton = panel._rows.find_child("C:taa".validate_node_name(), true, false)
	_ok(toggle != null, "能找到时间抗锯齿开关")
	if toggle != null and custom != null:
		var initial_toggle := toggle.button_pressed
		toggle.button_pressed = not initial_toggle
		_ok(Gfx.preset_id == "custom" and custom.get_theme_color("font_disabled_color") == Ui.AMBER,
			"布尔开关与下拉框一样会点亮自定义标记")
		toggle.button_pressed = initial_toggle
		_ok(Gfx.preset_id == "high" and panel._status.text.ends_with("出厂默认"),
			"复原开关后重新识别为出厂预设")
	panel.close_panel()
	await get_tree().process_frame


func _all_controls(n: Node) -> Array:
	var out: Array = []
	for c in n.get_children():
		if c is Control:
			out.append(c)
		out.append_array(_all_controls(c))
	return out
