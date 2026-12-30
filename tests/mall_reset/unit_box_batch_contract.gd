extends SceneTree
const Dressing := preload("res://scripts/world/mall_reset/mall_reset_dressing.gd")

# Real four-floor level and retail catalogue, actual production box placement.
# Private GLTFs are replaced only in this fixture; imported models are never
# batched by this code. Headless renderer cannot read back instance buffers.
class LayoutDressing extends Dressing:
	var evidence: Dictionary = {}
	var errors: Array[String] = []
	func model(parent: Node3D, key: String, at: Vector3, yaw: float = 0.0, solid: bool = false) -> Node3D:
		var placeholder := Node3D.new()
		parent.add_child(placeholder)
		placeholder.position = at
		placeholder.rotation.y = yaw
		return placeholder
	func sign_at(parent: Node3D, text: String, at: Vector3, yaw: float = 0.0) -> Label3D:
		var label := Label3D.new()
		label.text = text
		parent.add_child(label)
		label.position = at
		label.rotation.y = yaw
		return label
	func batch_primitives(root: Node3D) -> int:
		var old := {}
		var next := {}
		_collect_batches(root,old,false)
		_collect_batches(root,next,true)
		var baseline_ids := {}
		var planned_ids := {}
		var source_meshes := 0
		var eligible := 0
		var old_triangles := 0
		var new_triangles := 0
		var unit := BoxMesh.new()
		unit.size = Vector3.ONE
		for key in old:
			for mi: MeshInstance3D in old[key]:
				baseline_ids[mi.get_instance_id()] = true
				old_triangles += mi.mesh.get_faces().size()/3
				source_meshes += 1
		for key: String in next:
			var normalized := key.begins_with("unit:")
			var first: MeshInstance3D = next[key][0]
			for mi: MeshInstance3D in next[key]:
				if planned_ids.has(mi.get_instance_id()): errors.append("duplicate source")
				planned_ids[mi.get_instance_id()] = true
				if mi.material_override != first.material_override or _cell(mi) != _cell(first): errors.append("changed material or cell")
				new_triangles += (unit if normalized else mi.mesh).get_faces().size()/3
				if not normalized: continue
				eligible += 1
				var old_transform := root.global_transform.affine_inverse()*mi.global_transform
				var new_transform := _unit_transform(root,mi)
				var old_bounds: AABB = old_transform*mi.mesh.get_aabb()
				var new_bounds: AABB = new_transform*unit.get_aabb()
				if not old_bounds.is_equal_approx(new_bounds): errors.append("changed transformed bounds")
				for x in [-.5,.5]:
					for y in [-.5,.5]:
						for z in [-.5,.5]:
							var vertex := Vector3(x,y,z)
							if not (old_transform*(vertex*mi.mesh.size)).is_equal_approx(new_transform*vertex): errors.append("changed box corner")
				# Axis-aligned stock face normals transformed under rotation and
				# non-uniform size. World triplanar position and weights use these.
				for normal in [Vector3.RIGHT,Vector3.UP,Vector3.BACK]:
					var old_normal: Vector3 = (old_transform.basis.inverse().transposed()*normal).normalized()
					var new_normal: Vector3 = (new_transform.basis.inverse().transposed()*normal).normalized()
					if not old_normal.is_equal_approx(new_normal): errors.append("changed world face normal")
					# Forward+ MultiMesh source multiplies the model normal basis
					# by the instance matrix, then normalizes before interpolation.
					if not (old_transform.basis*normal).normalized().is_equal_approx((new_transform.basis*normal).normalized()): errors.append("changed Forward+ face normal direction")
		if baseline_ids != planned_ids: errors.append("changed source instance set")
		var before := {}
		for shape: CollisionShape3D in root.find_children("*","CollisionShape3D",true,false):
			before[shape] = [shape.global_transform,shape.shape]
		var draws := super.batch_primitives(root)
		for shape in before:
			if not is_instance_valid(shape) or not shape.global_transform.is_equal_approx(before[shape][0]) or shape.shape != before[shape][1]:
				errors.append("changed original collision")
		if root.find_children("*","CollisionShape3D",true,false).size() != before.size(): errors.append("changed collider count")
		var actual_groups := 0
		var actual_instances := 0
		for node: MultiMeshInstance3D in root.find_children("*","MultiMeshInstance3D",true,false):
			actual_groups += 1
			actual_instances += node.multimesh.instance_count
		if actual_instances != source_meshes or actual_groups != draws: errors.append("runtime group/instance mismatch")
		evidence = {"old_groups":old.size(),"new_groups":next.size(),"actual_groups":actual_groups,"source_meshes":source_meshes,"eligible":eligible,"old_triangles":old_triangles,"new_triangles":new_triangles,"colliders":before.size()}
		return draws

var checks := 0
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("MALL_UNIT_BOX_FAIL ",label)

func run() -> void:
	var level: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/mall_reset/mall_reset.level.json"))
	var a := Node3D.new()
	var b := Node3D.new()
	root.add_child(a)
	root.add_child(b)
	var old := LayoutDressing.new()
	var candidate := LayoutDressing.new()
	candidate.use_unit_box_batches = true
	for dress in [old,candidate]:
		dress.use_realistic_materials = true
		dress.use_finish_v2 = true
		dress.use_local_fixtures = true
		# Keep M5 removal active; GLTF placeholders cannot supply planter AABB.
		dress.use_rooted_foliage = true
		var result: Dictionary = dress.build(a if dress == old else b,level)
		check(dress.errors.is_empty(),"whole layout: "+str(dress.errors))
		check(result.primitive_batches==dress.evidence.actual_groups,"actual batching stage")
		if dress == candidate:
			check(result.unit_box_batches.exact_size_groups==dress.evidence.old_groups and result.unit_box_batches.groups==dress.evidence.new_groups,"runtime evidence")
		else:
			check(not result.has("unit_box_batches"),"historical result stays unchanged")
	check(old.evidence.source_meshes==candidate.evidence.source_meshes,"same source count")
	check(old.evidence.colliders==candidate.evidence.colliders,"same collision count")
	check(candidate.evidence.old_triangles==candidate.evidence.new_triangles,"triangle budget unchanged")
	check(candidate.evidence.eligible>0 and candidate.evidence.actual_groups<old.evidence.actual_groups,"fewer actual static groups")
	check(old.evidence.actual_groups==candidate.evidence.old_groups,"same exact-size baseline")
	print("MALL_UNIT_BOX_ACTUAL_LAYOUT ",JSON.stringify(candidate.evidence))
	# Fallback controls and a rotated, nonuniform sized box.
	var fixtures := Node3D.new()
	root.add_child(fixtures)
	var dress := Dressing.new()
	dress.use_realistic_materials = true
	dress.use_finish_v2 = true
	var good := dress.box(fixtures,Vector3(.35,2.1,.7),Vector3(2,1,3),"white")
	good.rotation.y = .72
	check(good.material_override.normal_texture!=null and Dressing.unit_box_eligible(good),"actual world triplanar PBR eligible")
	check((good.transform*good.mesh.get_aabb()).is_equal_approx(Dressing._unit_transform(fixtures,good)*AABB(Vector3(-.5,-.5,-.5),Vector3.ONE)),"rotated box bounds")
	var local := dress.box(fixtures,Vector3(.2,.3,.4),Vector3.ZERO,"white")
	local.material_override = local.material_override.duplicate()
	local.material_override.uv1_world_triplanar = false
	check(not Dressing.unit_box_eligible(local),"local UV fallback")
	var special := dress.box(fixtures,Vector3(1,2,3),Vector3.ZERO,"white")
	special.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	check(not Dressing.unit_box_eligible(special),"shadow state fallback")
	special.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	special.mesh.subdivide_width = 1
	check(not Dressing.unit_box_eligible(special),"subdivision fallback")
	var scaled := dress.box(fixtures,Vector3(1,2,3),Vector3.ZERO,"white")
	scaled.scale = Vector3(1,2,1)
	check(not Dressing.unit_box_eligible(scaled),"existing scale fallback")
	var clear := dress.box(fixtures,Vector3(1,2,3),Vector3.ZERO,"glass")
	clear.material_override = clear.material_override.duplicate()
	clear.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	check(not Dressing.unit_box_eligible(clear),"transparent material fallback")
	OS.set_environment("CQB_MALL_UNIT_BOX_BATCHES","0")
	check(not Dressing.unit_box_batches_enabled(),"M6 fallback")
	OS.set_environment("CQB_MALL_UNIT_BOX_BATCHES","1")
	check(Dressing.unit_box_batches_enabled(),"M7 enabled")
	a.free()
	b.free()
	fixtures.free()
	print("MALL_UNIT_BOX_CONTRACT checks=%d failures=%d" % [checks,failures])
	quit(0 if failures==0 else 1)

