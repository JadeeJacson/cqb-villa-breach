extends SceneTree
## 《零号频道》M3 进度凭证捕获：化妆间镜面人影 / 服装库双人影 /
## 楼顶 cut 结局 / carry 结局（演播厅嘉宾椅定格）。
## 取景统一走玩家相机（传送 + _yaw/_pitch 瞄准，与 stalker_smoke 同法；
## 自由相机在摆件密集房间里首拍两帧都嵌进了家具，故不用）。
## 跑法（需图形渲染，勿 --headless）：
##   CZ_CAPTURE_DIR=<工程外目录> xvfb-run godot --path . --script res://tests/horror/finale_capture.gd
## 产物：g_makeup_mirror.png / h_wardrobe_figures.png / i_roof_cut.png / j_studio_carry.png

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

## 把玩家视角对正目标点（Player 的 _yaw/_pitch 在物理帧落到相机，同 stalker_smoke）。
func _aim_player(p: Object, target: Vector3) -> void:
	var eye: Vector3 = p.global_position + Vector3(0, 1.6, 0)
	var d := target - eye
	p.set("_yaw", atan2(-d.x, -d.z))
	p.set("_pitch", asin(clampf(d.y / maxf(d.length(), 0.01), -1.0, 1.0)))
	p.set("_recoil_yaw", 0.0)
	p.set("_recoil_pitch", 0.0)

func run() -> void:
	var output := OS.get_environment("CZ_CAPTURE_DIR")
	if output.is_empty() or output.begins_with(ProjectSettings.globalize_path("res://")) or DisplayServer.get_name() == "headless":
		push_error("Set CZ_CAPTURE_DIR outside project; use a graphical renderer.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(960, 540)

	# ---- 实例 1：3F（镜面/服装库）+ 楼顶 cut ----
	var mode = await _new_mode()
	if not mode.level_ready:
		push_error("horror level not ready: " + String(mode.build_error))
		quit(1)
		return
	# 化妆间镜面：进房触发事件后，重挂一次人影材质并冻结计时
	#（软渲染帧率低，2.5 秒窗在等帧时就过期了——首拍实测）
	mode.player.global_position = Vector3(17.5, 6.85, 7.8)
	for i in 20:
		await process_frame
	mode.show_mirror_figure()
	mode.set("_mirror_timer", 999.0)
	var mirror_pos: Vector3 = mode._prop_global_pos("makeup.mirror_round_lit1")
	_aim_player(mode.player, mirror_pos + Vector3(0, 0.1, 0))
	for i in 6:
		await process_frame
	await _shoot(output, "g_makeup_mirror.png")
	print("[CZ-CAPTURE] mirror_on=", mode.mirror_figure_on, " meshes=", mode.mirror_mesh_count(), " mirror_pos=", mirror_pos)
	# 服装库双人影：人台在房北侧（z≈21.3），站到南侧拉开 4.5m 再看
	#（首拍站在 1.1m 处只剩贴脸的家具几何）
	mode.player.global_position = Vector3(7.0, 6.85, 16.8)
	for i in 20:
		await process_frame
	var doll: Vector3 = mode._prop_global_pos("wardrobe.mannequin1")
	_aim_player(mode.player, doll + Vector3(0, 0.5, 0))
	for i in 6:
		await process_frame
	await _shoot(output, "h_wardrobe_figures.png")
	print("[CZ-CAPTURE] wardrobe figures=", mode.figure_present("mannequin_1"), "/", mode.figure_present("mannequin_2"), " doll_pos=", doll)
	# 楼顶 cut：补齐三盘主线磁带的进程真值后上楼，朝天线方向切断
	for t in ["tape_mother", "tape_hdd", "tape_image"]:
		mode.progression.achieve(t)
	mode.current_chapter = "finale"
	mode.player.global_position = Vector3(14.0, 10.25, 17.0)
	for i in 20:
		await process_frame
	var dish: Vector3 = mode._prop_global_pos("roof.satellite_dish1")
	_aim_player(mode.player, dish + Vector3(0, 0.5, 0))
	for i in 6:
		await process_frame
	mode.interact("roof_cut")
	for i in 10:
		await process_frame
	await _shoot(output, "i_roof_cut.png")
	print("[CZ-CAPTURE] ending=", mode.ending, " lighting=", mode.lighting_state, " dish_pos=", dish)
	mode.queue_free()
	for i in 10:
		await process_frame

	# ---- 实例 2：carry 结局（演播厅嘉宾椅定格） ----
	var mode2 = await _new_mode()
	for t in ["tape_mother", "tape_hdd", "tape_image"]:
		mode2.progression.achieve(t)
	mode2.current_chapter = "finale"
	mode2.player.global_position = Vector3(17.5, 10.25, 13.5)
	for i in 20:
		await process_frame
	mode2.interact("roof_carry")
	for i in 10:
		await process_frame
	# 回演播厅看定格：玩家落位演播厅中部，瞄嘉宾椅人影
	mode2.player.global_position = Vector3(29.0, 3.45, 20.3)
	for i in 15:
		await process_frame
	if mode2.figure_present("ending_guest"):
		var guest: Node3D = mode2.get("_figures")["ending_guest"]["node"]
		_aim_player(mode2.player, guest.global_position + Vector3(0, 0.9, 0))
		for i in 6:
			await process_frame
	await _shoot(output, "j_studio_carry.png")
	print("[CZ-CAPTURE] ending=", mode2.ending, " guest=", mode2.figure_present("ending_guest"), " lighting=", mode2.lighting_state)
	quit(0)

func _initialize() -> void:
	call_deferred("run")
