extends SceneTree
## 《零号频道》M4 审图补拍 5（终轮）：①镜面覆盖 quad 剪影验证帧
## （近距 2.3m）；②英雄屏卡西侧斜机位（卡面+基座同框，前两轮分别
## 被主播台与吊灯面板挡）。跑法同 m4_capture.gd。

func _shoot(output: String, name: String) -> void:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output + "/" + name)
	print("[CZ-CAPTURE5] ", name)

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
	print("[CZ-CAPTURE5] placed at ", mode.player.global_position, " room=", mode.current_room)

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
	mode.stalker_banned = true
	var mirror_pos: Vector3 = mode._prop_global_pos("makeup.mirror_round_lit1")
	await _place(mode, Vector3(18.3, 6.85, 6.6), mirror_pos + Vector3(0, 0.1, 0))
	mode.show_mirror_figure()
	mode.set("_mirror_timer", 999.0)
	_aim_player(mode.player, mirror_pos + Vector3(0, 0.1, 0))
	for i in 4:
		await process_frame
	await _shoot(output, "makeup_mirror.png")
	print("[CZ-CAPTURE5] mirror_on=", mode.mirror_figure_on, " quads=", mode.get("_mirror_quads").size())
	mode.apply_lighting_state("broadcast")
	mode.screens.submit_herald("studio", {"figure": "anchor"})
	mode.update_hero_cards()
	var card: Node3D = mode.get("_hero_cards")["scr_studio_wall"]["node"]
	await _place(mode, Vector3(26.4, 3.45, 19.8), card.global_position + Vector3(0, -0.5, 0))
	await _shoot(output, "hero_card_herald.png")
	print("[CZ-CAPTURE5] hero state=", mode.hero_card_state("scr_studio_wall"))
	quit(0)

func _initialize() -> void:
	call_deferred("run")
