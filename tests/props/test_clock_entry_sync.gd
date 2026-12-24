extends SceneTree
## Exercise the exact decorative clock constructors, not stand-in hand nodes.
const Wall := preload("res://scripts/props/prop_wall.gd")
const Finish := preload("res://scripts/props/archive_clock_finish.gd")
const Clock := preload("res://scripts/props/prop_clock_fx.gd")
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
	print("OK " if ok else "CLOCK_ENTRY_FAIL ", label)

func angle_gap(a: float, b: float) -> float:
	return absf(wrapf(rad_to_deg(a - b), -180.0, 180.0))

func pose(fx: Clock) -> Vector3:
	return Vector3(fx.second.rotation.z, fx.minute.rotation.z, fx.hour.rotation.z)

func pose_at(fx: Clock, t: float) -> Vector3:
	var minute := fx.start_min + t / 60.0
	return Vector3(
		-fposmod(fx._second_position(t), 60.0) * TAU / 60.0,
		-fposmod(minute, 60.0) * TAU / 60.0,
		-fposmod(minute / 60.0, 12.0) * TAU / 12.0)

func immediate_match(fx: Clock, t0: float, t1: float) -> bool:
	var actual := pose(fx)
	# The function may enter during the forward/rebound phase. Sample the
	# bounded real interval rather than assuming a whole-second pose.
	var samples := maxi(1, ceili((t1 - t0) * 1000.0))
	for k in range(samples + 1):
		var expected := pose_at(fx, lerpf(t0, t1, float(k) / samples) * fx.rate)
		if angle_gap(expected.x, actual.x) < 0.14 and angle_gap(expected.y, actual.y) < 0.001 and angle_gap(expected.z, actual.z) < 0.001:
			return true
	return false

func seconds() -> float:
	return float(Time.get_ticks_msec()) / 1000.0

func _run() -> void:
	# Wait until a new decorative clock at 10:09:00 cannot coincidentally match.
	while seconds() < 2.30:
		await process_frame
	var early := Wall.clock_wall({"seed": 181})
	var fx := early.get_node("ClockFx") as Clock
	check(angle_gap(pose(fx).x, pose_at(fx, 0.0).x) < .002 and angle_gap(pose(fx).y, pose_at(fx, 0.0).y) < .002, "detached art retains deterministic authored pose")
	var t0 := seconds()
	root.add_child(early)
	var t1 := seconds()
	fx.set_process(false)
	check(immediate_match(fx, t0, t1), "first tree entry: wall-clock pose from current shared time before any process frame")
	print("CLOCK_FIRST_ENTER time=", t0, " actual_second_deg=", fposmod(-rad_to_deg(fx.second.rotation.z), 360.0))

	var mount := Node3D.new()
	root.add_child(mount)
	t0 = seconds()
	var art := Finish.build(mount, Vector3.ZERO, .1665)
	t1 = seconds()
	var direct := mount.get_node("ClockFx") as Clock
	direct.set_process(false)
	check(immediate_match(direct, t0, t1), "builder called on an already-live wall cannot overwrite current sample with time zero")
	check(art.get_node("Hands/Hour") == direct.hour and art.get_node("Hands/Second") == direct.second, "real layered artwork drives its own pointers")
	while seconds() < t1 + 1.3:
		await process_frame
	var later := Wall.clock_wall({"seed": 204, "r": .2})
	var later_fx := later.get_node("ClockFx") as Clock
	later_fx.rate = .5
	t0 = seconds()
	root.add_child(later)
	t1 = seconds()
	later_fx.set_process(false)
	check(immediate_match(later_fx, t0, t1), "entry honors the configured decorative animation rate")
	fx._apply_time(4.20)
	check(angle_gap(fx.second.rotation.z, -deg_to_rad(24)) < .002, "manual exact pose still supported")
	root.remove_child(early)
	t0 = seconds()
	root.add_child(early)
	t1 = seconds()
	check(immediate_match(fx, t0, t1), "re-entered ornament resamples without waiting for process or relying on one-shot ready")
	check(not fx.is_processing(), "manual process-disable state unchanged after re-entry")
	fx.set_process(true)
	await process_frame
	await process_frame
	check(immediate_match(fx, seconds() - .10, seconds()), "ongoing animation agrees with same shared monotonic time")
	early.free()
	mount.free()
	later.free()
	print("[CLOCK-ENTRY-SYNC] checks=%d failed=%d" % [checks, failed])
	quit(1 if failed else 0)
