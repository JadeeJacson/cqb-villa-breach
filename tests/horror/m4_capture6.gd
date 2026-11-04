extends SceneTree
## 《零号频道》M4 审图补拍 6：主播台与 LED 墙之间的间隙视角，
## 专验英雄屏卡投影基座（常规视角被台体遮挡）。跑法同 m4_capture.gd。

func run() -> void:
	var output := OS.get_environment("CZ_CAPTURE_DIR")
	if output.is_empty() or output.begins_with(ProjectSettings.globalize_path("res://")) or DisplayServer.get_name() == "headless":
		push_error("Set CZ_CAPTURE_DIR outside project; use a graphical renderer.")
		quit(1)
		return
	root.size = Vector2i(960, 540)
	var mode = load("res://scenes/horror/channel_zero.tscn").instantiate()
	root.add_child(mode)
	var waited := 0
	while not mode.level_ready and waited < 3600:
		await process_frame
		waited += 1
	if not mode.level_ready:
		push_error("horror level not ready")
		quit(1)
		return
	mode.player.flashlight_on = true
	mode.stalker_banned = true
	mode.apply_lighting_state("broadcast")
	mode.screens.submit_herald("studio", {"figure": "anchor"})
	mode.update_hero_cards()
	var card: Node3D = mode.get("_hero_cards")["scr_studio_wall"]["node"]
	mode.player.global_position = Vector3(29.6, 3.45, 19.1)
	for i in 10:
		await process_frame
	var p: Object = mode.player
	var eye: Vector3 = p.global_position + Vector3(0, 1.6, 0)
	var target: Vector3 = card.global_position + Vector3(0, -0.75, 0)
	var d := target - eye
	p.set("_yaw", atan2(-d.x, -d.z))
	p.set("_pitch", asin(clampf(d.y / maxf(d.length(), 0.01), -1.0, 1.0)))
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output + "/hero_card_pedestal.png")
	print("[CZ-CAPTURE6] player=", mode.player.global_position, " room=", mode.current_room,
		" card=", card.global_position, " state=", mode.hero_card_state("scr_studio_wall"))
	quit(0)

func _initialize() -> void:
	call_deferred("run")
