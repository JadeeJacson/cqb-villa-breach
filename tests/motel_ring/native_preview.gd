extends SceneTree
## Isolated native preview tests, not the repository-wide compile/gameplay gates.
var results: Array = []
var report := {"scope":"Godot 4.7.2 isolated furnished preview; not production Player, Buddy, combat, Windows or repository compile suite", "checks":[],"not_run":["production Player/Buddy","combat/mission/extraction","Windows/RTX4060","full-repository compile/ui suites"]}
var scene: Node3D
var nav_region: NavigationRegion3D
var nav_map: RID
func test(label: String, ok: bool, details: Variant = null) -> void:
	results.append({"name":label,"ok":ok,"details":details})
func _initialize() -> void:call_deferred("run")
func run() -> void:
	var contract_path := "res://scripts/world/level_definition.gd"
	if "--isolated-contract" in OS.get_cmdline_user_args():contract_path = "res://qa_support/level_definition.gd"
	var contract = load(contract_path)
	var parsed: Dictionary = contract.read("res://data/levels/motel_ring/motel.level.json")
	test("native_LevelDefinition_parser",parsed.ok,parsed.errors)
	scene = load("res://scenes/dev/motel_ring_preview.tscn").instantiate()
	root.add_child(scene)
	for i in 5:await physics_frame
	test("all_props_instantiated",scene.build_counts.get("props",{}).get("total",0)==JSON.parse_string(FileAccess.get_file_as_string(scene.props.props_path)).props.size() and scene.build_counts.get("props",{}).get("failed",1)==0,scene.build_counts)
	test("no_missing_model_fallbacks",MotelRingPropFactory.failures.is_empty(),MotelRingPropFactory.failures)
	var facility_failures: Array = []
	var records: Array = JSON.parse_string(FileAccess.get_file_as_string(scene.props.props_path)).props
	for room in scene.level.rooms:
		if room.purpose=="guest_room":
			var beds := records.filter(func(x):return x.room==room.id and x.kind in ["bed_frame_oak_real","bed_single"])
			if beds.size()!=1:facility_failures.append(room.id+": bed count")
		if room.purpose=="bathroom":
			for kind in ["toilet","washbasin","motel_shower","mirror_bath"]:
				if records.filter(func(x):return x.room==room.id and x.kind==kind).size()!=1:facility_failures.append(room.id+": "+kind)
	test("each_guest_unit_has_bed_and_complete_wetroom",facility_failures.is_empty(),facility_failures)
	var capsule := CapsuleShape3D.new()
	capsule.radius = .34
	capsule.height = 1.8
	var blocked: Array = []
	for a in scene.level.anchors:
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = capsule
		q.transform.origin = Vector3(a.position[0],a.position[1]+.915,a.position[2])
		q.collision_mask = 1
		if not scene.get_world_3d().direct_space_state.intersect_shape(q).is_empty():blocked.append(a.id)
	test("exact_anchor_capsules_static_clear",blocked.is_empty(),blocked)
	# Native navigation uses the actual published CQB profile, no nav-radius reduction.
	var prof: Dictionary = scene.level.profile
	var nm := NavigationMesh.new()
	nm.agent_radius = prof.nav_radius
	nm.agent_height = prof.nav_height
	nm.agent_max_climb = prof.max_climb
	nm.agent_max_slope = prof.max_slope
	nm.cell_size = prof.cell_size
	nm.cell_height = prof.cell_height
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm,src,scene)
	NavigationServer3D.bake_from_source_geometry_data(nm,src)
	nav_map = NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(nav_map,prof.cell_size)
	NavigationServer3D.map_set_cell_height(nav_map,prof.cell_height)
	NavigationServer3D.map_set_edge_connection_margin(nav_map,.25)
	NavigationServer3D.map_set_active(nav_map,true)
	nav_region = NavigationRegion3D.new()
	nav_region.enabled = false
	nav_region.set_navigation_map(nav_map)
	nav_region.navigation_mesh = nm
	scene.add_child(nav_region)
	var previous := NavigationServer3D.map_get_iteration_id(nav_map)
	nav_region.enabled = true
	for i in 120:
		await physics_frame
		await process_frame
		if NavigationServer3D.map_get_iteration_id(nav_map)>previous and NavigationServer3D.map_get_closest_point_owner(nav_map,Vector3(0,0,18))==nav_region.get_rid():break
	var ready := NavigationServer3D.map_get_closest_point_owner(nav_map,Vector3(0,0,18))==nav_region.get_rid() and NavigationServer3D.map_get_iteration_id(nav_map)>previous and NavigationServer3D.map_get_regions(nav_map).has(nav_region.get_rid()) and NavigationServer3D.region_get_map(nav_region.get_rid())==nav_map
	test("owned_native_region_synchronized",ready,{"polygons":nm.get_polygon_count(),"iteration":NavigationServer3D.map_get_iteration_id(nav_map)})
	var route_results: Array = []
	for p in scene.level.portals:
		if p.kind!="stairs":continue
		var a := v(p.start)
		var b := v(p.end)
		var ca := NavigationServer3D.map_get_closest_point(nav_map,a)
		var cb := NavigationServer3D.map_get_closest_point(nav_map,b)
		var path := NavigationServer3D.map_get_path(nav_map,a,b,true)
		var ok := ca.distance_to(a)<=.26 and cb.distance_to(b)<=.26 and path.size()>1 and path[-1].distance_to(b)<=.26
		route_results.append({"id":p.id,"ok":ok,"start_snap_m":ca.distance_to(a),"end_snap_m":cb.distance_to(b),"path_points":path.size()})
	test("native_stair_paths_bounded_snap",route_results.all(func(x):return x.ok),route_results)
	# Every semantic zone needs a native reachable standing point on its own floor.
	# Search only inside the room and cap both horizontal and vertical snapping.
	var standing: Array = []
	var origin := Vector3(-2,0,18)
	for room in scene.level.rooms:
		var bounds: Array = room.bounds
		var y := 0.0 if room.floor=="f1" else 3.3
		var found := false
		var found_point := Vector3.ZERO
		var x: float = bounds[0]+.5
		while x < bounds[1]-.45 and not found:
			var z: float = bounds[2]+.5
			while z < bounds[3]-.45 and not found:
				var query_point := Vector3(x,y,z)
				var candidate := NavigationServer3D.map_get_closest_point(nav_map,query_point)
				var horizontal := Vector2(candidate.x-x,candidate.z-z).length()
				if horizontal <= .2 and abs(candidate.y-y)<=.26 and candidate.x>bounds[0]+.375 and candidate.x<bounds[1]-.375 and candidate.z>bounds[2]+.375 and candidate.z<bounds[3]-.375:
					var query := PhysicsShapeQueryParameters3D.new()
					query.shape = capsule
					query.transform.origin = Vector3(candidate.x,y+.915,candidate.z)
					query.collision_mask = 1
					if scene.get_world_3d().direct_space_state.intersect_shape(query).is_empty():
						var room_path := NavigationServer3D.map_get_path(nav_map,origin,candidate,true)
						found = room_path.size()>1 and room_path[-1].distance_to(candidate)<.05
						if found:found_point = candidate
				z += .3
			x += .3
		standing.append({"room":room.id,"ok":found,"point":arr(found_point)})
	test("all_82_zones_native_standing_path_from_entry",standing.size()==82 and standing.all(func(x):return x.ok),standing)
	var endpoint_checks: Array = []
	for portal in scene.level.portals:
		for key in ["start","end"]:
			var point := v(portal[key])
			var closest := NavigationServer3D.map_get_closest_point(nav_map,point)
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = capsule
			query.transform.origin = point+Vector3.UP*.915
			query.collision_mask = 1
			var clear := scene.get_world_3d().direct_space_state.intersect_shape(query).is_empty()
			endpoint_checks.append({"portal":portal.id,"endpoint":key,"ok":clear and closest.distance_to(point)<=.26,"snap_m":closest.distance_to(point),"static_clear":clear})
	test("all_published_portal_feet_bounded_native_and_capsule",endpoint_checks.all(func(x):return x.ok),endpoint_checks)
	# Native kinematic ascent/descent of both authored slopes, not production Player.
	var traversals: Array = []
	for st in scene.geo.stairs:
		var run: Array = st.run
		var along_z: bool = String(st.ascend).ends_with("z")
		var direction := Vector3(0,0,-1) if along_z else Vector3(-1,0,0)
		var center := Vector3((run[0]+run[1])*.5,0,(run[2]+run[3])*.5)
		var half: float = (run[3]-run[2])*.5 if along_z else (run[1]-run[0])*.5
		var low := center-direction*(half+.6)
		var high := center+direction*(half+.7)
		low.y = st.y0
		high.y = st.y1
		for ascending in [true,false]:
			var start := low if ascending else high
			var finish := high if ascending else low
			scene.explorer.position = start+Vector3.UP*.04
			scene.explorer.velocity = Vector3.ZERO
			for step in 600:
				await physics_frame
				var delta := 1.0/60
				var flat: Vector3 = finish-scene.explorer.position
				flat.y = 0
				var velocity: Vector3 = flat.normalized()*2.0 if flat.length()>.07 else Vector3.ZERO
				scene.explorer.velocity.x = velocity.x
				scene.explorer.velocity.z = velocity.z
				scene.explorer.velocity.y -= 20*delta
				scene.explorer.move_and_slide()
				if flat.length()<.09 and abs(scene.explorer.position.y-finish.y)<.15:break
			var collisions: Array = []
			for ci in scene.explorer.get_slide_collision_count():
				var hit: KinematicCollision3D = scene.explorer.get_slide_collision(ci)
				var collider: CollisionObject3D = hit.get_collider()
				var owner_id := collider.shape_find_owner(hit.get_collider_shape_index())
				var shape_owner: Object = collider.shape_owner_get_owner(owner_id)
				collisions.append({"normal":arr(hit.get_normal()),"shape":str(shape_owner.name)})
			var err: float = scene.explorer.position.distance_to(finish)
			traversals.append({"id":st.id,"direction":"up" if ascending else "down","ok":err<.25,"foot_error_m":err,"end":arr(scene.explorer.position),"collisions":collisions})
	test("preview_capsule_both_stairs_up_down",traversals.all(func(x):return x.ok),traversals)
	# All doors must be physically able to reach their target with the explorer removed.
	scene.explorer.position = Vector3(0,10,20)
	var doors: Array = scene.structure.get_node("Doors").get_children()
	for door in doors:door.set_open(true)
	for i in 70:await physics_frame
	var door_checks: Array = []
	for door in doors:door_checks.append({"id":door.door_id,"ok":abs(door._angle-door.open_degrees)<.1,"angle":door._angle})
	test("all_doors_open_without_obstruction",door_checks.all(func(x):return x.ok),door_checks)
	# Negative control: a real layer-2 body in a leaf sweep must stop that leaf.
	var guarded: MotelRingSiteDoor = doors[0]
	guarded.set_open(false)
	for i in 70:await physics_frame
	var blocker := StaticBody3D.new()
	blocker.collision_layer = 2
	var blocker_shape := CollisionShape3D.new()
	var blocker_box := BoxShape3D.new()
	blocker_box.size = Vector3(.28,1.6,.28)
	blocker_shape.shape = blocker_box
	blocker.add_child(blocker_shape)
	scene.add_child(blocker)
	var half_leaf := (guarded._leaf.get_child(1) as CollisionShape3D).position
	blocker.global_position = guarded.global_transform * (Basis(Vector3.UP,deg_to_rad(45)*guarded._swing_sign)*half_leaf)
	for i in 3:await physics_frame
	guarded.set_open(true)
	for i in 70:await physics_frame
	test("door_sweep_body_blocker_negative_control",guarded._angle<70,{"stopped_angle":guarded._angle})
	blocker.queue_free()
	for i in 3:await physics_frame
	for i in 70:await physics_frame
	test("door_resumes_after_blocker_removed",abs(guarded._angle-guarded.open_degrees)<.1,{"angle":guarded._angle})
	report.checks = results
	report["failures"] = results.filter(func(x):return not x.ok).size()
	report["engine"] = Engine.get_version_info().string
	var path := "user://motel-ring-native.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):path = arg.substr(9)
	var f := FileAccess.open(path,FileAccess.WRITE)
	f.store_string(JSON.stringify(report,"  ")+"\n")
	print("MOTEL_NATIVE_QA ",JSON.stringify({"checks":results.size(),"failures":report.failures,"report":path}))
	nav_region.queue_free()
	await process_frame
	NavigationServer3D.free_rid(nav_map)
	scene.queue_free()
	await process_frame
	quit(0 if report.failures==0 else 1)
func v(a: Array) -> Vector3:return Vector3(a[0],a[1],a[2])
func arr(p: Vector3) -> Array:return [p.x,p.y,p.z]
