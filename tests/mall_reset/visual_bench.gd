extends Node3D
## Visual-only benchmark. Uses the actual production mall runtime's existing
## inspection mode. Does not spawn actors, invoke gameplay, or change settings on disk.
const ViewPlan := preload("res://tests/mall_reset/visual_bench_views.gd")
const RUNTIME_PATH := "res://scripts/world/mall_reset/mall_reset_runtime.gd"
const COLUMNS := ["frame_wall_ms","process_monitor_ms","physics_monitor_ms","draw_calls","primitives","rendered_objects"]
var _failed := false

func fail(reason: String) -> void:
	if _failed: return
	_failed = true
	printerr("MALL_VISUAL_BENCH_FAILED ",reason)
	get_tree().quit(2)

func _ready() -> void:
	call_deferred("run")

func inside(user_path: String, expected_root: String) -> bool:
	var path := user_path.replace("\\","/").simplify_path().trim_suffix("/")
	var parent := expected_root.replace("\\","/").simplify_path().trim_suffix("/")
	if OS.get_name() == "Windows":
		path = path.to_lower()
		parent = parent.to_lower()
	return not parent.is_empty() and (path == parent or path.begins_with(parent+"/"))

func options() -> Dictionary:
	var result := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bench-") and arg.contains("="):
			var pos := arg.find("=")
			result[arg.substr(8,pos-8)] = arg.substr(pos+1)
	return result

func run() -> void:
	# Must fail before loading production runtime in the dummy renderer,
	# rather than producing plausible-looking but invalid frame statistics.
	if DisplayServer.get_name() == "headless":
		fail("native displayed Forward+ renderer required; headless is not a benchmark")
		return
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		fail("Forward+ renderer required")
		return
	var version := Engine.get_version_info()
	if version.major != 4 or version.minor != 7 or version.patch != 2:
		fail("Godot 4.7.2 required")
		return
	var args := options()
	var arm: String = args.get("arm","")
	var directory: String = args.get("output","")
	var expected_user: String = args.get("user-root","")
	var expected_size := Vector2i(int(args.get("width","0")),int(args.get("height","0")))
	var warmup := float(args.get("warmup","0"))
	var sample_seconds := float(args.get("sample","0"))
	if arm not in ["legacy","m1","m2","m4","m5","m6","m7"] or not directory.is_absolute_path() or not expected_user.is_absolute_path() or not inside(OS.get_user_data_dir(),expected_user) or warmup < 2.0 or sample_seconds < 5.0 or expected_size.x <= 0 or expected_size.y <= 0:
		fail("invalid options or user:// not isolated; launch with tools/mall_visual_bench/run.py")
		return
	if not DirAccess.dir_exists_absolute(directory):
		fail("output directory missing")
		return
	if FileAccess.file_exists(directory.path_join("result.json")):
		fail("refusing to overwrite a previous result")
		return
	var expected_legacy := "1" if arm == "legacy" else "0"
	var expected_m1 := "1" if arm == "m1" else "0"
	var expected_finish := "1" if arm in ["m4","m5","m6","m7"] else "0"
	var expected_foliage := "1" if arm in ["m5","m6","m7"] else "0"
	var expected_wall := "1" if arm in ["m6","m7"] else "0"
	var expected_batch := "1" if arm == "m7" else "0"
	if OS.get_environment("CQB_MALL_LEGACY_LOOK") != expected_legacy or OS.get_environment("CQB_MALL_M1_LIGHTING") != expected_m1 or OS.get_environment("CQB_MALL_FINISH_V2") != expected_finish or OS.get_environment("CQB_MALL_ROOTED_FOLIAGE") != expected_foliage or OS.get_environment("CQB_MALL_COMMERCIAL_WALLS") != expected_wall or OS.get_environment("CQB_MALL_UNIT_BOX_BATCHES") != expected_batch:
		fail("profile flags do not match arm")
		return

	# Use the actual GraphicsSettings high preset in memory. Its public
	# apply_preset() saves to disk, so set the schema values and apply_all().
	var settings_node := get_node_or_null("/root/GraphicsSettings")
	if settings_node == null:
		fail("production GraphicsSettings autoload missing")
		return
	var graphics = settings_node.get_script()
	graphics.values = graphics.preset_by_id("high")["values"].duplicate(true)
	graphics.values["vsync"] = 0
	graphics.values["max_fps"] = 5 # high schema: option index 5 = unlimited
	graphics.values["low_processor_mode"] = false
	graphics.preset_id = "custom"
	graphics.apply_all()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(expected_size)
	var runtime_script = load(RUNTIME_PATH)
	if runtime_script == null or not runtime_script.can_instantiate():
		fail("actual mall runtime could not load")
		return
	var mall = runtime_script.new()
	mall.name = "MallRuntimeInspection"
	mall.spawn_actors = false
	mall.spawn_hostiles = false
	mall.dress_map = true
	mall.realistic_visuals = true
	mall.use_game_settings = false
	mall.in_menu = false
	mall.persist_records = false
	add_child(mall)
	# The inspection scene still creates production menu controls. Disable their
	# input immediately so F6/F9 cannot start/restart a real session in this tool.
	if mall.interface != null:
		mall.interface.process_mode = Node.PROCESS_MODE_DISABLED
		mall.interface.set_process_unhandled_input(false)
		mall.interface.hide()
	var probe: Node = mall.get_node_or_null("PerfProbe")
	if probe != null:
		probe.process_mode = Node.PROCESS_MODE_DISABLED
		probe.set_process_unhandled_key_input(false)
	var deadline := Time.get_ticks_msec()+180000
	while not mall.build_finished and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	if not mall.build_finished or not mall.failure.is_empty() or mall.world == null:
		fail("production mall build not ready: "+str(mall.failure))
		return
	if mall.player != null or mall.buddy != null or not mall.enemies.is_empty() or not mall.evidence.is_empty() or mall.persist_records:
		fail("inspection mode unexpectedly spawned gameplay")
		return
	var actual_profile: String = mall.stats.get("visual_profile","")
	var lights: Dictionary = mall.stats.get("fixture_lights",{})
	var fittings: Dictionary = mall.stats.get("fixture_fittings",{})
	var greenery: Dictionary = mall.stats.get("dressing",{}).get("rooted_foliage",{})
	var foliage_profile: String = mall.stats.get("foliage_profile","")
	var commercial: Dictionary = mall.stats.get("commercial_walls",{})
	var batches: Dictionary = mall.stats.get("dressing",{}).get("unit_box_batches",{})
	if (arm == "m7" and (batches.get("profile","") != "mall-unit-box-batches-v1" or batches.get("exact_size_groups",0) <= batches.get("groups",0) or batches.get("groups",0) <= 0 or batches.get("unit_instances",0) <= 0)) or (arm != "m7" and not batches.is_empty()):
		fail("runtime did not actually build requested batch profile")
		return
	if (arm in ["m6","m7"] and (commercial.get("profile","") != "mall-commercial-walls-v1" or commercial.get("walls",0) <= 0)) or (arm not in ["m6","m7"] and not commercial.is_empty()):
		fail("runtime did not build requested wall profile")
		return
	if foliage_profile != ("mall-rooted-foliage-v1" if arm in ["m5","m6","m7"] else "legacy-spheres") or (arm in ["m5","m6","m7"] and greenery.get("pots",0) <= 0) or (arm not in ["m5","m6","m7"] and not greenery.is_empty()):
		fail("runtime did not actually build requested foliage profile")
		return
	var expected_profile := "legacy" if arm == "legacy" else ("mall-pbr-v2" if arm in ["m4","m5","m6","m7"] else "mall-pbr-v1")
	var local_lights := arm in ["m2","m4","m5","m6","m7"]
	if actual_profile != expected_profile or lights.get("spot",-1) != (7 if local_lights else 0) or fittings.get("rooms",0) != (7 if local_lights else 0):
		fail("runtime did not actually build the selected visual profile")
		return
	# Hide only the mall's gameplay UI; retain GraphicsSettings post effects.
	for layer in mall.find_children("*","CanvasLayer",true,false):
		layer.hide()
	mall.set_process(false)
	var viewpoints := ViewPlan.rooms(mall.level)
	if viewpoints.size() != ViewPlan.IDS.size():
		fail("actual room export does not match visual review plan")
		return
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.near = 0.05
	camera.far = 150.0
	add_child(camera)
	camera.current = true
	graphics.apply_all()
	await get_tree().process_frame
	if Engine.max_fps != 0 or DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		fail("frame cap or VSync remains active")
		return
	var results: Array = []
	for view in viewpoints:
		camera.position = view.eye
		camera.look_at(view.target)
		print("MALL_VISUAL_BENCH_VIEW ",arm," ",view.id)
		var warm_end := Time.get_ticks_usec()+int(warmup*1000000.0)
		while Time.get_ticks_usec()<warm_end:
			await get_tree().process_frame
		var start := Time.get_ticks_usec()
		var prev := start
		var rows: Array = []
		while prev-start < int(sample_seconds*1000000.0):
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			rows.append([float(now-prev)/1000.0,
				Performance.get_monitor(Performance.TIME_PROCESS)*1000.0,
				Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])
			prev = now
		if rows.size() < 20:
			fail("too few real rendered frame samples: "+view.id)
			return
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		if image == null or image.is_empty() or image.get_size() != expected_size:
			fail("missing screenshot or actual viewport differs from requested resolution: "+view.id)
			return
		var basename: String = String(view.id).replace(".","_")+".png"
		if image.save_png(directory.path_join(basename)) != OK:
			fail("screenshot write failed "+basename)
			return
		results.append({"id":view.id,"eye":[view.eye.x,view.eye.y,view.eye.z],"target":[view.target.x,view.target.y,view.target.z],"screenshot":basename,"elapsed_s":float(prev-start)/1000000.0,"frames":rows})
	var summary := {
		"schema":"mall-visual-bench-v1","arm":arm,"version":version.string,
		"version_hash":version["hash"],"renderer":RenderingServer.get_current_rendering_method(),
		"adapter":RenderingServer.get_video_adapter_name(),"vendor":RenderingServer.get_video_adapter_vendor(),
		"resolution":[expected_size.x,expected_size.y],
		"viewport_scale":get_viewport().scaling_3d_scale,
		"settings":graphics.values.duplicate(true),
		"engine_max_fps":Engine.max_fps,"vsync":DisplayServer.window_get_vsync_mode(),
		"user_dir":OS.get_user_data_dir(),"build_ms":mall.stats.get("build_ms",-1),
		"visual_profile":actual_profile,"lights":lights,"fittings":fittings,"foliage_profile":foliage_profile,"greenery":greenery,"commercial_walls":commercial,"unit_box_batches":batches,
		"warmup_s":warmup,"sample_s":sample_seconds,"columns":COLUMNS,"views":results,
		"gpu_frame_ms":null # No GPU timing query; wall time must never be called GPU time.
	}
	var out := FileAccess.open(directory.path_join("result.json"),FileAccess.WRITE)
	if out == null:
		fail("result.json open failed")
		return
	out.store_string(JSON.stringify(summary))
	out.close()
	print("MALL_VISUAL_BENCH_COMPLETE ",arm," views=",results.size())
	get_tree().quit(0)
