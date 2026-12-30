extends SceneTree
## 《零号频道》M4 审图重拍 3：前两轮教训——①取景位必须落在已验证
## 地板上（演播厅/服装库东南角逻辑房界内无楼板，会坠街）；②预告会
## 引来真主播猎杀静止的取景玩家（抓获覆膜入镜），审图前先 ban。
## 本轮只补：演播厅三态侧面、英雄屏卡新构图、镜面新剪影贴图、
## 服装库双人影正/侧。人影由事件触发的断言在 finale_smoke ⑭ 已覆盖，
## 这里为审图直接调 mode 的生成口（同 guest_chair 既有审图法）。
## 跑法同 m4_capture.gd（CZ_CAPTURE_DIR + xvfb + opengl3，勿 --headless）。

func _shoot(output: String, name: String) -> void:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output + "/" + name)
	print("[CZ-CAPTURE3] ", name)

func _aim_player(p: Object, target: Vector3) -> void:
	var eye: Vector3 = p.global_position + Vector3(0, 1.6, 0)
	var d := target - eye
	p.set("_yaw", atan2(-d.x, -d.z))
	p.set("_pitch", asin(clampf(d.y / maxf(d.length(), 0.01), -1.0, 1.0)))
	p.set("_recoil_yaw", 0.0)
	p.set("_recoil_pitch", 0.0)

func _place(mode: Node, pos: Vector3, target: Vector3) -> void:
	mode.player.global_position = pos
	for i in 10:
		await process_frame
	_aim_player(mode.player, target)
	for i in 4:
		await process_frame
	print("[CZ-CAPTURE3] placed at ", mode.player.global_position, " room=", mode.current_room)

func run() -> void:
	var output := OS.get_environment("CZ_CAPTURE_DIR")
	if output.is_empty() or output.begins_with(ProjectSettings.globalize_path("res://")) or DisplayServer.get_name() == "headless":
		push_error("Set CZ_CAPTURE_DIR outside project; use a graphical renderer.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(960, 540)
	var mode = load("res://scenes/horror/channel_zero.tscn").instantiate()
	root.add_child(mode)
	var waited := 0
	while not mode.level_ready and waited < 3600:
		await process_frame
		waited += 1
	if not mode.level_ready:
		push_error("horror level not ready: " + String(mode.build_error))
		quit(1)
		return
	mode.player.flashlight_on = true
	mode.stalker_banned = true  # 审图期间禁生成：预告只上卡不上人（act4 同款开关）
	var led: Vector3 = mode._prop_global_pos("studio.led_wall_curved1")
	# 演播厅三态侧面：西南空地斜对墙面（与正面 NW 机位成对）
	for state in ["normal", "blackout", "broadcast"]:
		mode.apply_lighting_state(state)
		await _place(mode, Vector3(27.5, 3.45, 23.9), led + Vector3(0, 0.4, 0))
		await _shoot(output, "studio_%s_side.png" % state)
	# 英雄屏投影卡：北侧拉远，卡面+基座+光锥同框
	mode.apply_lighting_state("broadcast")
	mode.screens.submit_herald("studio", {"figure": "anchor"})
	mode.update_hero_cards()
	var card: Node3D = mode.get("_hero_cards")["scr_studio_wall"]["node"]
	await _place(mode, Vector3(28.4, 3.45, 15.0), card.global_position + Vector3(0, -0.35, 0))
	await _shoot(output, "hero_card_herald.png")
	print("[CZ-CAPTURE3] hero state=", mode.hero_card_state("scr_studio_wall"), " card=", card.global_position)
	mode.apply_lighting_state("normal")
	# 化妆间镜面（加强剪影后的贴图）：靠近些正对事件镜
	var mirror_pos: Vector3 = mode._prop_global_pos("makeup.mirror_round_lit1")
	await _place(mode, Vector3(17.6, 6.85, 8.9), mirror_pos + Vector3(0, 0.1, 0))
	mode.show_mirror_figure()
	mode.set("_mirror_timer", 999.0)
	_aim_player(mode.player, mirror_pos + Vector3(0, 0.1, 0))
	for i in 4:
		await process_frame
	await _shoot(output, "makeup_mirror.png")
	print("[CZ-CAPTURE3] mirror_on=", mode.mirror_figure_on)
	# 服装库双人影：直调生成口（事件触发断言在 finale_smoke）
	mode.current_chapter = "ch3"
	mode._spawn_shadow_figure({"figure": "mannequin_1"})
	mode._spawn_shadow_figure({"figure": "mannequin_2"})
	var doll: Vector3 = mode._prop_global_pos("wardrobe.mannequin1")
	await _place(mode, Vector3(6.6, 6.85, 16.2), doll + Vector3(0, 0.5, 0))
	await _shoot(output, "wardrobe_front.png")
	await _place(mode, Vector3(11.8, 6.85, 16.4), doll + Vector3(0, 0.5, 0))
	await _shoot(output, "wardrobe_side.png")
	print("[CZ-CAPTURE3] wardrobe figures=", mode.figure_present("mannequin_1"), "/", mode.figure_present("mannequin_2"))
	quit(0)

func _initialize() -> void:
	call_deferred("run")
