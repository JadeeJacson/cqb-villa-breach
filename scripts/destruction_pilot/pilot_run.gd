extends Node

## R19 移植试点运行器：装配试点塔（cfg_use_eventbus），在与
## spike run=a 相同的 tick 经游戏 EventBus.explosion 广播同位
## 爆炸，证明游戏既有爆炸入口可直接驱动 collapse 系统。
## mode=bench：headless 轮询、采引擎物理监视器、终局打印账。
## mode=capture：逐帧抓图（xvfb 软渲染），兼采绘制调用数。
## 用法：
##   godot --headless --path . res://scripts/destruction_pilot/scenes/pilot_run.tscn -- mode=bench
##   xvfb-run -a godot --path . res://scripts/destruction_pilot/scenes/pilot_run.tscn \
##     --fixed-fps 30 -- mode=capture outdir=/tmp/pilot_frames frames=1050

const BLAST_POS := Vector3(-1.5, 1.2, 2.9)  # spike run=a 爆心（同构对照）
const BLAST_TICK := 240                      # spike T_BLAST

var _mode := "bench"
var _outdir := "/tmp/pilot_frames"
var _frames := 1050
var _drv: Node3D
var _tick := 0
var _blasted := false
var _phys_samples: Array = []
var _draw_samples: Array = []
var _t0 := 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", false, 1)
		if kv.size() == 2:
			match kv[0]:
				"mode":
					_mode = kv[1]
				"outdir":
					_outdir = kv[1]
				"frames":
					_frames = int(kv[1])
	_drv = load("res://scripts/destruction_pilot/scenes/pilot_tower.tscn").instantiate()
	add_child(_drv)
	_t0 = Time.get_ticks_usec()
	if _mode == "capture":
		DirAccess.make_dir_recursive_absolute(_outdir)
		_capture_loop()
	else:
		_bench_loop()

func _physics_process(_delta: float) -> void:
	_tick += 1
	if not _blasted and _tick >= BLAST_TICK:
		_blasted = true
		print("PILOTRUN emitting EventBus.explosion at ", BLAST_POS)
		EventBus.explosion.emit(BLAST_POS, false)

func _bench_loop() -> void:
	while not _drv.is_done():
		await get_tree().physics_frame
		_phys_samples.append(Performance.get_monitor(
			Performance.TIME_PHYSICS_PROCESS))
	_report("BENCH")

func _capture_loop() -> void:
	var frame := 0
	while frame < _frames and not _drv.is_done():
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(_outdir + "/frame_%04d.png" % frame)
		_draw_samples.append(Performance.get_monitor(
			Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		frame += 1
	print("PILOTCAPTURE frames=", frame)
	_report("CAPTURE")

func _report(tag: String) -> void:
	var wall_s := float(Time.get_ticks_usec() - _t0) / 1.0e6
	var stats: Dictionary = _drv.get_stats()
	_phys_samples.sort()
	var pavg := 0.0
	for v in _phys_samples:
		pavg += float(v)
	if not _phys_samples.is_empty():
		pavg /= _phys_samples.size()
	var pp95 := 0.0
	if not _phys_samples.is_empty():
		pp95 = float(_phys_samples[mini(int(_phys_samples.size() * 0.95),
			_phys_samples.size() - 1)])
	print("PILOT", tag, " wall_sec=", snappedf(wall_s, 0.01),
		" sim_sec=", snappedf(float(stats["ticks"]) / 60.0, 0.01),
		" avg_wall_per_step_ms=", snappedf(
			wall_s * 1000.0 / maxf(float(stats["ticks"]), 1.0), 0.001))
	print("PILOT", tag, " engine_physics_monitor avg_ms=",
		snappedf(pavg * 1000.0, 0.001), " p95_ms=",
		snappedf(pp95 * 1000.0, 0.001), " samples=", _phys_samples.size())
	if not _draw_samples.is_empty():
		var dmax := 0.0
		var dsum := 0.0
		for v in _draw_samples:
			dmax = maxf(dmax, float(v))
			dsum += float(v)
		print("PILOT", tag, " draw_calls avg=",
			snappedf(dsum / _draw_samples.size(), 1), " max=", int(dmax),
			" samples=", _draw_samples.size())
	print("PILOT", tag, " stats=", stats)
	get_tree().quit()
