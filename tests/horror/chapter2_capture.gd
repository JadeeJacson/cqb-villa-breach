extends SceneTree
## 《零号频道》M2 进度凭证捕获：2F 演播厅同机位两态（broadcast 红 ON AIR / blackout
## 只剩屏幕光）+ 英雄屏预告卡一帧（导播间 monitor_wall 前）。
## 跑法（需图形渲染，勿 --headless）：
##   CZ_CAPTURE_DIR=<工程外目录> xvfb-run godot --path . --script res://tests/horror/chapter2_capture.gd
## 产物：d_studio_broadcast.png / e_studio_blackout.png / f_hero_card.png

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
	if is_instance_valid(mode.player):
		mode.player.set_physics_process(false)
		mode.player.set_process_input(false)
	var cam := Camera3D.new()
	cam.fov = 70.0
	root.add_child(cam)
	# 演播厅机位：从演播区西侧看向 LED 墙与主播台（两态同机位）
	mode.apply_lighting_state("broadcast")
	cam.global_position = Vector3(24.0, 5.4, 21.5)
	cam.look_at(Vector3(31.0, 4.6, 18.6), Vector3.UP)
	cam.current = true
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output + "/d_studio_broadcast.png")
	print("[CZ-CAPTURE] d_studio_broadcast lighting=", mode.lighting_state, " studio=", mode.room_light_sample("studio"))
	mode.apply_lighting_state("blackout")
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output + "/e_studio_blackout.png")
	print("[CZ-CAPTURE] e_studio_blackout lighting=", mode.lighting_state, " fixtures_on=", mode.fixtures_emissive_on)
	# 英雄屏预告卡：给导播间方向提交一条 2F 预告，卡片切 herald 态后拍导播墙
	mode.apply_lighting_state("broadcast")
	mode.screens.submit_herald("studio", {"figure": "anchor"})
	mode.update_hero_cards()
	cam.global_position = Vector3(18.3, 4.9, 18.6)
	cam.look_at(Vector3(18.3, 4.9, 21.8), Vector3.UP)
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output + "/f_hero_card.png")
	print("[CZ-CAPTURE] f_hero_card control_card=", mode.hero_card_state("scr_control_wall"), " studio_card=", mode.hero_card_state("scr_studio_wall"))
	quit(0)

func _initialize() -> void:
	call_deferred("run")
