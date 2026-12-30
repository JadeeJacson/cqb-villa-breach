extends SceneTree
## 《零号频道》M4 视觉审图捕获：演播厅三态（正/侧）、英雄屏投影卡、
## 服装库双人影（正/侧）、楼顶定格（正/侧）、主播近景（正/侧）、
## 化妆间镜面人影轮廓。取景统一走玩家相机（同 finale_capture 口径）。
## 跑法（需图形渲染，勿 --headless）：
##   CZ_CAPTURE_DIR=<工程外目录> xvfb-run godot --path . --script res://tests/horror/m4_capture.gd

func _shoot(output: String, name: String) -> void:
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output + "/" + name)
	print("[CZ-CAPTURE] ", name)

func _new_mode() -> Node:
	var mode = load("res://scenes/horror/channel_zero.tscn").instantiate()
	root.add_child(mode)
	var waited := 0
	while not mode.level_ready and waited < 3600:
		await process_frame
		waited += 1
	return mode

func _aim_player(p: Object, target: Vector3) -> void:
	var eye: Vector3 = p.global_position + Vector3(0, 1.6, 0)
	var d := target - eye
	p.set("_yaw", atan2(-d.x, -d.z))
	p.set("_pitch", asin(clampf(d.y / maxf(d.length(), 0.01), -1.0, 1.0)))
	p.set("_recoil_yaw", 0.0)
	p.set("_recoil_pitch", 0.0)

func _place(mode: Node, pos: Vector3, target: Vector3) -> void:
	mode.player.global_position = pos
	for i in 15:
		await process_frame
	_aim_player(mode.player, target)
	for i in 6:
		await process_frame

func run() -> void:
	var output := OS.get_environment("CZ_CAPTURE_DIR")
	if output.is_empty() or output.begins_with(ProjectSettings.globalize_path("res://")) or DisplayServer.get_name() == "headless":
		push_error("Set CZ_CAPTURE_DIR outside project; use a graphical renderer.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(960, 540)

	var mode = await _new_mode()
	if not mode.level_ready:
		push_error("horror level not ready: " + String(mode.build_error))
		quit(1)
		return
	var led: Vector3 = mode._prop_global_pos("studio.led_wall_curved1")
	# ---- 演播厅三态：正面（房中看 LED 墙）/ 侧面（斜对墙面） ----
	for state in ["normal", "blackout", "broadcast"]:
		mode.apply_lighting_state(state)
		await _place(mode, Vector3(28.6, 3.45, 20.6), led + Vector3(0, 0.6, 0))
		await _shoot(output, "studio_%s_front.png" % state)
		await _place(mode, Vector3(25.2, 3.45, 13.6), led + Vector3(0, 0.4, 0))
		await _shoot(output, "studio_%s_side.png" % state)
	print("[CZ-CAPTURE] studio states done, led=", led)
	# ---- 英雄屏投影卡（预告态）：退到卡前 3.5m，取景带上基座与光锥 ----
	mode.apply_lighting_state("broadcast")
	mode.screens.submit_herald("studio", {"figure": "anchor"})
	mode.update_hero_cards()
	var card: Node3D = mode.get("_hero_cards")["scr_studio_wall"]["node"]
	await _place(mode, card.global_position + Vector3(-3.4, -0.2, 2.2), card.global_position + Vector3(0, -0.7, 0))
	await _shoot(output, "hero_card_herald.png")
	print("[CZ-CAPTURE] hero card state=", mode.hero_card_state("scr_studio_wall"), " card_pos=", card.global_position)
	mode.apply_lighting_state("normal")
	# ---- 化妆间镜面（新剪影贴图，冻结计时保帧） ----
	mode.player.global_position = Vector3(17.5, 6.85, 7.8)
	for i in 20:
		await process_frame
	mode.show_mirror_figure()
	mode.set("_mirror_timer", 999.0)
	var mirror_pos: Vector3 = mode._prop_global_pos("makeup.mirror_round_lit1")
	_aim_player(mode.player, mirror_pos + Vector3(0, 0.1, 0))
	for i in 6:
		await process_frame
	await _shoot(output, "makeup_mirror.png")
	print("[CZ-CAPTURE] mirror_on=", mode.mirror_figure_on, " mirror_pos=", mirror_pos)
	# ---- 服装库双人影：正/侧 ----
	var doll: Vector3 = mode._prop_global_pos("wardrobe.mannequin1")
	await _place(mode, Vector3(7.0, 6.85, 16.8), doll + Vector3(0, 0.5, 0))
	await _shoot(output, "wardrobe_front.png")
	await _place(mode, Vector3(11.6, 6.85, 21.6), doll + Vector3(0, 0.5, 0))
	await _shoot(output, "wardrobe_side.png")
	print("[CZ-CAPTURE] wardrobe figures=", mode.figure_present("mannequin_1"), "/", mode.figure_present("mannequin_2"))
	# ---- 楼顶定格：正/侧 ----
	for t in ["tape_mother", "tape_hdd", "tape_image"]:
		mode.progression.achieve(t)
	mode.current_chapter = "finale"
	var dish: Vector3 = mode._prop_global_pos("roof.satellite_dish1")
	await _place(mode, Vector3(14.0, 10.25, 17.0), dish + Vector3(0, 0.5, 0))
	await _shoot(output, "roof_front.png")
	var stand_pos := dish
	if mode.figure_present("final_stand"):
		stand_pos = (mode.get("_figures")["final_stand"]["node"] as Node3D).global_position
	await _place(mode, stand_pos + Vector3(3.4, 0.1, 2.6), stand_pos + Vector3(0, 1.0, 0))
	await _shoot(output, "roof_side.png")
	print("[CZ-CAPTURE] roof stand=", mode.figure_present("final_stand"), " stand_pos=", stand_pos)
	mode.queue_free()
	for i in 10:
		await process_frame

	# ---- 实例 2：主播近景正/侧 ----
	var mode2 = await _new_mode()
	mode2.player.global_position = Vector3(0.6, 0.03, 28.0)
	for i in 10:
		await process_frame
	mode2.debug_force_herald("street")
	var waited2 := 0
	while mode2.stalker.state != HorrorStalker.HUNTING and waited2 < 2400:
		await process_frame
		waited2 += 1
	var spos: Vector3 = mode2.stalker.global_position
	mode2.player.flashlight_on = true
	await _place(mode2, spos + Vector3(2.3, 0.05, 0.7), spos + Vector3(0, 1.15, 0))
	await _shoot(output, "stalker_front.png")
	await _place(mode2, spos + Vector3(0.7, 0.05, 2.3), spos + Vector3(0, 1.15, 0))
	await _shoot(output, "stalker_side.png")
	print("[CZ-CAPTURE] stalker state=", mode2.stalker.state, " pos=", spos, " waited=", waited2)
	quit(0)

func _initialize() -> void:
	call_deferred("run")
