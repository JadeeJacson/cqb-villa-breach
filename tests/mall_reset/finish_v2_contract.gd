extends SceneTree
const Profile := preload("res://scripts/world/mall_reset/mall_visual_profile.gd")
const Dressing := preload("res://scripts/world/mall_reset/mall_reset_dressing.gd")
const Surfaces := preload("res://scripts/world/materials/realistic_surfaces.gd")
## Actual dressing source and level; substitute only the font-loading label
## constructor so this isolated contract needs no private font/GLTF files.
class TestDressing extends Dressing:
	func sign_at(parent: Node3D, text: String, at: Vector3, yaw: float = 0.0) -> Label3D:
		var label := Label3D.new()
		label.text = text
		parent.add_child(label)
		label.position = at
		label.rotation.y = yaw
		return label

var checks := 0
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("MALL_FINISH_V2_FAIL ",label)

func snapshot(world: Node3D) -> Dictionary:
	var meshes := []
	var labels := []
	var ribs := 0
	var rails := 0
	var real_tracks := 0
	for mesh: MeshInstance3D in world.find_children("*","MeshInstance3D",true,false):
		meshes.append(str(mesh.global_transform)+str(mesh.mesh.get_aabb()))
		if mesh.mesh is BoxMesh:
			var size: Vector3 = mesh.mesh.size
			if size.is_equal_approx(Vector3(.10,.20,4.8)):
				ribs += 1
			if is_equal_approx(size.x,.11) and is_equal_approx(size.y,.08):
				if is_equal_approx(size.z,5.4): real_tracks += 1
				else: rails += 1
	for label: Label3D in world.find_children("*","Label3D",true,false):
		labels.append(str(label.global_transform)+label.text)
	return {"meshes":meshes,"labels":labels,"ribs":ribs,"rails":rails,"tracks":real_tracks}

func run() -> void:
	var prior := OS.get_environment("CQB_MALL_FINISH_V2")
	OS.set_environment("CQB_MALL_FINISH_V2","0")
	check(not Profile.finish_v2_enabled(),"frozen M1/M2 can disable candidate")
	OS.set_environment("CQB_MALL_FINISH_V2","1")
	check(Profile.finish_v2_enabled(),"M4 opt-in")
	if prior.is_empty(): OS.unset_environment("CQB_MALL_FINISH_V2")
	else: OS.set_environment("CQB_MALL_FINISH_V2",prior)
	var old_structure := {}
	var new_structure := {}
	Profile.install_structure(old_structure,false)
	Profile.install_structure(new_structure,true)
	check(old_structure.slab.get_shader_parameter("finish_v2") == false,"old floor response frozen")
	check(new_structure.slab.get_shader_parameter("finish_v2") == true,"new floor response")
	check(new_structure.wall_int.get_shader_parameter("finish_v2") == false,"wall response unchanged")
	check(new_structure.slab.get_shader_parameter("floor_albedo") == old_structure.slab.get_shader_parameter("floor_albedo"),"same real floor scan")
	var legacy := TestDressing.new()
	var candidate := TestDressing.new()
	legacy.use_realistic_materials = true
	candidate.use_realistic_materials = true
	legacy.use_local_fixtures = true
	candidate.use_local_fixtures = true
	candidate.use_finish_v2 = true
	var old_dark := legacy.material("metal_dark")
	var new_dark := candidate.material("metal_dark")
	var ceiling := candidate.material("ceiling_panel")
	check(old_dark.metallic == 1.0 and old_dark.metallic_texture != null,"frozen M2 bare metal mapping")
	for material: StandardMaterial3D in [new_dark,ceiling]:
		check(material.metallic == 0.0 and material.metallic_texture == null,"painted coating is dielectric")
		check(material.albedo_texture == Surfaces.texture_set("plaster")[0] and material.normal_texture == Surfaces.texture_set("plaster")[1],"actual shared microtexture")
		check(material.roughness_texture == null and not material.ao_enabled and material.roughness >= .8,"uniform matte coating and fewer texture channels")
	check(ceiling != new_dark and ceiling.albedo_color != new_dark.albedo_color,"ceiling separated from shelf casing")
	var level: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/mall_reset/mall_reset.level.json"))
	var elevation := {}
	for floor: Dictionary in level.floors: elevation[floor.id] = floor.elevation
	var old_world := Node3D.new()
	var new_world := Node3D.new()
	root.add_child(old_world)
	root.add_child(new_world)
	legacy._identity(old_world,level,elevation)
	legacy._finish_interiors(old_world,level,elevation)
	candidate._identity(new_world,level,elevation)
	candidate._finish_interiors(new_world,level,elevation)
	var a := snapshot(old_world)
	var b := snapshot(new_world)
	check(a.ribs == 56 and b.ribs == 0,"all eight gallery groups lose only their seven decorative ribs")
	check(a.rails == 44 and b.rails == 0,"remove 44 empty ceiling rails")
	check(a.tracks == 32 and b.tracks == 32,"all 32 real shop tracks retained")
	check(a.meshes.size()-b.meshes.size() == 100,"100 purely visual bars removed")
	check(old_world.find_children("*","CollisionShape3D",true,false).is_empty() and new_world.find_children("*","CollisionShape3D",true,false).is_empty(),"decorative layer has no collision")
	var remaining: Array = a.meshes.duplicate()
	for line in b.meshes:
		var index := remaining.find(line)
		if index >= 0: remaining.remove_at(index)
	check(remaining.size()==100,"remaining geometry stays at original transforms")
	check(b.labels.size()==52 and a.labels.size()-b.labels.size()==50,"preserve 52 mounted store/board labels; remove 50 unbacked labels from identity/finish layer")
	var old_labels: Array = a.labels.duplicate()
	for line in b.labels:
		var index := old_labels.find(line)
		if index >= 0: old_labels.remove_at(index)
	check(old_labels.size()==50,"kept labels retain exact text/position")
	print("MALL_FINISH_V2_CONTRACT checks=%d failures=%d decorative_meshes=%d->%d labels=%d->%d" % [checks,failures,a.meshes.size(),b.meshes.size(),a.labels.size(),b.labels.size()])
	old_world.free()
	new_world.free()
	quit(0 if failures==0 else 1)
