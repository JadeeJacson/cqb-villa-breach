extends SceneTree
## 《零号频道》M1 进度凭证捕获：主播出生特写 + 玩家视角遭遇（接近→凝视凝滞→受击消散）帧序。
## 跑法（需图形渲染，勿 --headless）：
##   CZ_CAPTURE_DIR=<工程外目录> xvfb-run godot --path . --script res://tests/horror/stalker_capture.gd
## 产物：stalker_portrait.png + frames/f_%03d.png（外部拼 GIF）

func run() -> void:
	var output := OS.get_environment("CZ_CAPTURE_DIR")
	if output.is_empty() or output.begins_with(ProjectSettings.globalize_path("res://")) or DisplayServer.get_name() == "headless":
		push_error("Set CZ_CAPTURE_DIR outside project; use a graphical renderer.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output + "/frames")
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
	var player = mode.player
	player.set_physics_process(false)
	player.set_process_input(false)
	var stalker = mode.stalker
	print("[STALKER-CAPTURE] herald street -> ", mode.debug_force_herald("street"))
	# 等生成（7 秒预告走真实物理帧）
	var frames_waited := 0
	while stalker.state != "HUNTING" and frames_waited < 3600:
		await physics_frame
		frames_waited += 1
	if stalker.state != "HUNTING":
		push_error("stalker never hunted, state=" + stalker.state)
		quit(1)
		return
	print("[STALKER-CAPTURE] spawned room=", stalker.spawn_room, " pos=", stalker.global_position)
	# 特写：自由相机贴到主播前方 2.2m
	var cam := Camera3D.new()
	cam.fov = 55.0
	root.add_child(cam)
	var sp: Vector3 = stalker.global_position
	cam.global_position = sp + Vector3(2.1, 1.55, 2.1)
	cam.look_at(sp + Vector3(0, 1.05, 0), Vector3.UP)
	cam.current = true
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output + "/stalker_portrait.png")
	print("[STALKER-CAPTURE] portrait saved")
	cam.queue_free()
	# 玩家视角帧序：接近 → 凝滞 → 消散
	var idx := 0
	var frozen_frames := 0
	var dispersed_at := -1
	for step in 1500:
		await physics_frame
		if stalker.state == "FROZEN":
			frozen_frames += 1
			if frozen_frames == 90 and dispersed_at < 0:
				stalker.register_hit()
				stalker.register_hit()
				stalker.register_hit()
				dispersed_at = idx
				print("[STALKER-CAPTURE] hits x3 at frame ", idx, " state=", stalker.state)
		if step % 6 == 0:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(output + "/frames/f_%03d.png" % idx)
			idx += 1
		if dispersed_at >= 0 and idx > dispersed_at + 15:
			break
		if stalker.state == "COOLDOWN" and dispersed_at < 0:
			break
	print("[STALKER-CAPTURE] frames=", idx, " final_state=", stalker.state)
	quit(0)

func _initialize() -> void:
	call_deferred("run")
