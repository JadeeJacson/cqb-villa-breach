extends SceneTree
const Foliage := preload("res://scripts/world/mall_reset/mall_planter_foliage.gd")
const Dressing := preload("res://scripts/world/mall_reset/mall_reset_dressing.gd")
class TestDressing extends Dressing:
	func sign_at(parent: Node3D, text: String, at: Vector3, yaw: float = 0.0) -> Label3D:
		var label := Label3D.new()
		label.text = text
		parent.add_child(label)
		label.position = at
		label.rotation.y = yaw
		return label
# Use the real full floor plan and production dressing placement methods,
# while substituting unrelated private model assets. All planters still
# instantiate the original imported GLTF and the real source measurement.
class LayoutDressing extends TestDressing:
	var planter_calls := 0
	func model(parent: Node3D, key: String, at: Vector3, yaw: float = 0.0, solid: bool = false) -> Node3D:
		if key in Foliage.KEYS:
			planter_calls += 1
			return super.model(parent,key,at,yaw,solid)
		var placeholder := Node3D.new()
		parent.add_child(placeholder)
		placeholder.position = at
		placeholder.rotation.y = yaw
		return placeholder

var checks := 0
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("MALL_FOLIAGE_FAIL ",label)
func collision_signature(parent: Node3D) -> Array:
	var rows := []
	for child: CollisionShape3D in parent.find_children("*","CollisionShape3D",true,false):
		rows.append([str(child.global_transform),str(child.shape.get_debug_mesh().get_aabb())])
	return rows
func run() -> void:
	var a := Node3D.new()
	var b := Node3D.new()
	root.add_child(a)
	root.add_child(b)
	var old := Dressing.new()
	var current := Dressing.new()
	current.use_rooted_foliage = true
	for dress in [old,current]:
		var world := a if dress == old else b
		dress.model(world,"planter_ceramic_real",Vector3(1,0,2),.3,true)
		dress.model(world,"rectangular_planter_trough_real",Vector3(8,4.2,2),PI*.5,true)
		dress.model(world,"rectangular_planter_trough_real",Vector3(20,0,3),0,true)
	check(current.planter_sources.size()==2 and current.planter_bounds_rejected==0,"actual glTF roots measured")
	check("planter_ceramic_real" not in Foliage.KEYS,"existing ceramic plant must not be doubled")
	check(current.planter_sources[0].bounds.size.is_equal_approx(Vector3(.92,.32,.32)),"actual trough source envelope")
	var before := collision_signature(a)
	check(before.size()>0 and before == collision_signature(b),"original planter shapes unchanged before foliage")
	var plan := Foliage.plan(b.global_transform,current.planter_sources)
	check(plan == Foliage.plan(b.global_transform,current.planter_sources),"local deterministic plan")
	check(plan.pots==2 and plan.leaves==42 and plan.soil==2,"actual pot count and bounded leaves")
	var roots := 0
	for group: Dictionary in plan.groups.values():
		for part in group.parts:
			if group.kind != "leaf": continue
			var root_position: Vector3 = part.transform.origin
			var matched := false
			for source in current.planter_sources:
				var local: Vector3 = source.transform.affine_inverse()*root_position
				var bounds: AABB = source.bounds
				if local.x>=bounds.position.x and local.x<=bounds.end.x and local.z>=bounds.position.z and local.z<=bounds.end.z and is_equal_approx(local.y,bounds.end.y-.04):
					matched = true
					break
			check(matched,"leaf root inside actual planter lip")
			roots += 1
	check(roots==42,"every leaf root audited")
	var added := Foliage.install(b,current.planter_sources)
	check(added.pots==2 and added.leaves==42 and added.soil==2,"actual nodes built")
	check(added.batches==4 and added.leaf_triangles==40,"two shared batches per occupied cell; bounded mesh")
	check(before==collision_signature(b),"foliage never joins collision builder")
	var holder := b.get_node("MallRootedFoliage")
	check(holder.get_child_count()==added.batches,"explicit batch count")
	for child in holder.get_children():
		check(child is MultiMeshInstance3D and child.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and child.multimesh.instance_count>0,"batched opaque foliage/soil with no shadow pass")
	var many: Array[Dictionary] = []
	for i in Foliage.MAX_POTS+2: many.append(current.planter_sources[0])
	var capped := Foliage.plan(Transform3D.IDENTITY,many)
	check(capped.pots==Foliage.MAX_POTS and capped.skipped==2,"whole-map hard budget")
	# Real level: remove the old unrelated floating spheres only in M5.
	var level: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/mall_reset/mall_reset.level.json"))
	var elevations := {}
	for floor in level.floors: elevations[floor.id]=floor.elevation
	var old_details := Node3D.new()
	var new_details := Node3D.new()
	root.add_child(old_details)
	root.add_child(new_details)
	for i in 2:
		var dressing := TestDressing.new()
		dressing.use_finish_v2 = true
		dressing.use_rooted_foliage = i==1
		var target := old_details if i==0 else new_details
		dressing._identity(target,level,elevations)
		dressing._finish_interiors(target,level,elevations)
	var old_count := old_details.find_children("*","MeshInstance3D",true,false).size()
	var new_count := new_details.find_children("*","MeshInstance3D",true,false).size()
	check(old_count-new_count==80,"remove exactly 80 untethered sphere decorations")
	check(old_details.find_children("*","Label3D",true,false).size()==new_details.find_children("*","Label3D",true,false).size(),"M4 signage preserved")
	var full := LayoutDressing.new()
	full.use_finish_v2 = true
	full.use_rooted_foliage = true
	full.use_local_fixtures = true
	var layout_world := Node3D.new()
	root.add_child(layout_world)
	var whole: Dictionary = full.build(layout_world,level).rooted_foliage
	check(whole.pots == full.planter_calls and whole.rejected_bounds == 0 and whole.skipped == 0,"all real layout planter calls matched and within budget")
	check(whole.leaves <= whole.pots*Foliage.MAX_LEAVES_PER_POT,"whole layout leaf limit")
	check(layout_world.get_node("MallRootedFoliage").get_child_count() == whole.batches,"whole layout batch count")
	print("MALL_FOLIAGE_ACTUAL_LAYOUT ",JSON.stringify(whole))
	layout_world.free()
	var previous := OS.get_environment("CQB_MALL_ROOTED_FOLIAGE")
	OS.set_environment("CQB_MALL_ROOTED_FOLIAGE","0")
	check(not Foliage.enabled(),"M4 fallback")
	OS.set_environment("CQB_MALL_ROOTED_FOLIAGE","1")
	check(Foliage.enabled(),"M5 enabled")
	if previous.is_empty(): OS.unset_environment("CQB_MALL_ROOTED_FOLIAGE")
	else: OS.set_environment("CQB_MALL_ROOTED_FOLIAGE",previous)
	print("MALL_FOLIAGE_CONTRACT checks=%d failures=%d sample=%s decorations=%d->%d" % [checks,failures,JSON.stringify(added),old_count,new_count])
	a.free()
	b.free()
	old_details.free()
	new_details.free()
	quit(0 if failures==0 else 1)
