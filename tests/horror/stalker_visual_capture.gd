extends SceneTree
## 《零号频道》M2.5 主播造型做精·多角度审图捕获：大堂空地把主播用 gaze 冻住，
## 自由相机拍正面 / 侧面 / 背面 / 脸部近景四张 + 消散中一帧（横向撕裂）。
## 跑法（需图形渲染，勿 --headless）：
##   CZ_CAPTURE_DIR=<工程外目录> xvfb-run godot --path . --script res://tests/horror/stalker_visual_capture.gd
## 产物：a_front.png / b_side.png / c_back.png / d_face.png / e_disperse.png

var _mode: Node

func _shot(cam: Camera3D, at: Vector3, look: Vector3, path: String) -> void:
	cam.global_position = at
	cam.look_at(look, Vector3.UP)
	cam.current = true
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("[STALKER-VISUAL] saved ", path)

func run() -> void:
	var output := OS.get_environment("CZ_CAPTURE_DIR")
	if output.is_empty() or output.begins_with(ProjectSettings.globalize_path("res://")) or DisplayServer.get_name() == "headless":
		push_error("Set CZ_CAPTURE_DIR outside project; use a graphical renderer.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(960, 540)
	_mode = load("res://scenes/horror/channel_zero.tscn").instantiate()
	root.add_child(_mode)
	var waited := 0
	while not _mode.level_ready and waited < 3600:
		await process_frame
		waited += 1
	if not _mode.level_ready:
		push_error("horror level not ready: " + String(_mode.build_error))
		quit(1)
		return
	# 玩家钉在大堂里当「凝视源」：关物理/输入后直接摆位姿，gaze 由 mode 按
	# 玩家相机判定（手电开 + 直视 + 无遮挡 → 主播 FROZEN 静止，方便四面拍）。
	var anchor := Vector3(5.0, 0.0, 17.25)  # 大堂中心空地
	var p = _mode.player
	if is_instance_valid(p):
		p.set_physics_process(false)
		p.set_process_input(false)
		p.global_position = anchor + Vector3(0, 0.05, 3.4)
		p.rotation.y = 0.0  # 朝 -Z，正对主播
		p.cam.rotation.x = -0.12
		p.flashlight_on = true
	_mode.debug_force_herald("lobby")
	var hunt := 0
	while _mode.stalker.state != "HUNTING" and _mode.stalker.state != "FROZEN" and hunt < 3600:
		await physics_frame
		hunt += 1
	var st = _mode.stalker
	st.global_position = anchor
	st.rotation.y = PI  # 正面朝 +Z（玩家/正面机位侧）
	for i in 30:
		await physics_frame
	print("[STALKER-VISUAL] stalker state=", st.state, " pos=", st.global_position)
	var cam := Camera3D.new()
	cam.fov = 55.0
	cam.cull_mask &= ~(1 << 9)  # 视图模型层（玩家相机同款剔除）：不关会被玩家头上的 VM 枪臂糊脸
	root.add_child(cam)
	var chest := anchor + Vector3(0, 1.1, 0)
	var only_disperse := OS.get_environment("CZ_ONLY") == "disperse"
	if not only_disperse:
		st.global_position = anchor
		st.rotation.y = PI
		await _shot(cam, anchor + Vector3(0, 1.5, 3.2), chest, output + "/a_front.png")
		st.global_position = anchor
		st.rotation.y = PI
		await _shot(cam, anchor + Vector3(3.2, 1.5, 0), chest, output + "/b_side.png")
		st.global_position = anchor
		st.rotation.y = PI
		await _shot(cam, anchor + Vector3(0, 1.5, -3.2), chest, output + "/c_back.png")
		st.global_position = anchor
		st.rotation.y = PI
		await _shot(cam, anchor + Vector3(0.45, 1.74, 1.05), anchor + Vector3(0, 1.76, 0), output + "/d_face.png")
	# 消散中一帧（摆拍口径）：三发命中转 DISPERSED 后关掉 mode 的物理推进，
	# 把 state_timer 钉在 0.25（明灭亮相位、撕裂进程过半）手动调一次
	# _flicker_visual 再拍——实时轮询在软渲染下帧率太低，0.6s 窗口抓不稳。
	st.global_position = anchor
	st.rotation.y = PI
	st.register_hit()
	st.register_hit()
	st.register_hit()
	_mode.set_physics_process(false)
	st.state_timer = 0.25
	st._flicker_visual()
	cam.global_position = anchor + Vector3(0, 1.5, 3.2)
	cam.look_at(chest, Vector3.UP)
	cam.current = true
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output + "/e_disperse.png")
	print("[STALKER-VISUAL] saved ", output + "/e_disperse.png", " state=", st.state, " timer=", st.state_timer, " visible=", st.visible)
	quit(0)

func _initialize() -> void:
	call_deferred("run")
