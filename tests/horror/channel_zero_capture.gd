extends SceneTree
## 《零号频道》M0 进度凭证捕获：同一大厅/走廊机位拍三态灯光（正常→午夜断电→复电广播）。
## 跑法（需图形渲染，勿 --headless）：
##   CZ_CAPTURE_DIR=<工程外目录> xvfb-run godot --path . --script res://tests/horror/channel_zero_capture.gd
## 产物：a_lobby_normal.png / b_lobby_blackout.png / c_corridor_broadcast.png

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
	cam.global_position = Vector3(5.0, 1.7, 21.0)
	cam.look_at(Vector3(5.0, 1.3, 13.0), Vector3.UP)
	cam.current = true
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output + "/a_lobby_normal.png")
	print("[CZ-CAPTURE] a_lobby_normal lighting=", mode.lighting_state)
	mode.interact("signin_sheet")
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output + "/b_lobby_blackout.png")
	print("[CZ-CAPTURE] b_lobby_blackout lighting=", mode.lighting_state, " subtitle=", mode.last_subtitle)
	mode.interact("power_f1_main")
	cam.global_position = Vector3(11.0, 1.7, 13.75)
	cam.look_at(Vector3(30.0, 1.3, 13.75), Vector3.UP)
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output + "/c_corridor_broadcast.png")
	print("[CZ-CAPTURE] c_corridor_broadcast lighting=", mode.lighting_state, " guard_unlocked=", mode.progression.gate_unlocked("gate_guard"))
	quit(0)

func _initialize() -> void:
	call_deferred("run")
