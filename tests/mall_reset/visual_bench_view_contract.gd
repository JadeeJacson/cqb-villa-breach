extends SceneTree
const Plan := preload("res://tests/mall_reset/visual_bench_views.gd")
const Bench := preload("res://tests/mall_reset/visual_bench.gd")
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("MALL_VISUAL_PLAN_FAIL ",label)
func _initialize() -> void:
	var level: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/mall_reset/mall_reset.level.json"))
	var views := Plan.rooms(level)
	check(views.size()==3,"three actual room views")
	var actual_ids: Array = []
	for view in views:
		actual_ids.append(view.id)
		var matching := false
		for room: Dictionary in level.rooms:
			if room.id != view.id: continue
			var b: Array = room.bounds
			for point: Vector3 in [view.eye,view.target]:
				check(point.x > b[0] and point.x < b[1] and point.z > b[2] and point.z < b[3],"camera point belongs to authored room "+view.id)
			matching = true
		check(matching,"actual room present")
		check(view.eye.distance_to(view.target) > 1.0,"nondegenerate view")
	check(actual_ids == Plan.IDS,"fixed view order and identity")
	var missing := level.duplicate(true)
	missing.rooms = missing.rooms.filter(func(r):return r.id != "1f.lobby")
	check(Plan.rooms(missing).size()==2,"missing room is detectable")
	check(Plan.rooms({}).is_empty(),"missing floor is detectable")
	var bench := Bench.new()
	check(bench.inside("/tmp/run/appdata/Godot/user","/tmp/run"),"isolated user path accepted")
	check(not bench.inside("/tmp/run-other/Godot/user","/tmp/run"),"prefix sibling rejected")
	check(not bench.inside("/tmp/run/../real","/tmp/run"),"parent escape rejected")
	bench.free()
	print("MALL_VISUAL_PLAN_CONTRACT checks=%d failures=%d" % [checks,failures])
	quit(0 if failures==0 else 1)
