extends SceneTree
const Builder := preload("res://scripts/world/mall_reset/site/site_builder.gd")
const Dressing := preload("res://scripts/world/mall_reset/mall_reset_dressing.gd")
const Profile := preload("res://scripts/world/mall_reset/mall_visual_profile.gd")
const Surfaces := preload("res://scripts/world/materials/realistic_surfaces.gd")
const DATA := "res://data/levels/mall_reset/mall_reset."
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("MALL_PBR_FAIL ", label)
func _initialize() -> void:
	call_deferred("run")
func _baseline() -> Dictionary:
	var materials := {}
	for key in ["wall_ext","wall_int","slab","roof","rail","stair","frame","glass","door"]:
		materials[key] = StandardMaterial3D.new()
	return materials
func _builder(world: Node3D, enhanced: bool) -> Dictionary:
	var builder := Builder.new()
	builder.build_on_ready = false
	builder.geometry_path = DATA + "geometry.json"
	builder.materials = _baseline()
	var glass: Material = builder.materials.glass
	var door: Material = builder.materials.door
	if enhanced: Profile.install_structure(builder.materials)
	world.add_child(builder)
	var counts := builder.build()
	check(builder.materials.glass == glass and builder.materials.door == door,"glass/door material unchanged")
	return {"builder":builder,"counts":counts}
func _geometry_snapshot(node: Node, out: Array) -> void:
	var name_ := str(node.name) if not str(node.name).begins_with("@") else node.get_class()
	if node is CollisionShape3D:
		var shape: Shape3D = node.shape
		var size: Variant = shape.size if shape is BoxShape3D else shape.get_class()
		out.append(["collision",name_,str(node.global_transform),str(size)])
	elif node is MeshInstance3D:
		out.append(["mesh",name_,str(node.global_transform),str(node.mesh.get_aabb())])
	elif node is MultiMeshInstance3D:
		var transforms: Array = []
		for index in node.multimesh.instance_count:
			transforms.append(str(node.global_transform * node.multimesh.get_instance_transform(index)))
		out.append(["multi",name_,node.multimesh.instance_count,str(node.multimesh.mesh.get_aabb()),transforms])
	for child in node.get_children():
		_geometry_snapshot(child,out)
func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var original := _builder(world,false)
	var baseline: Array = []
	_geometry_snapshot(original.builder,baseline)
	original.builder.free()
	var enhanced := _builder(world,true)
	var upgraded: Array = []
	_geometry_snapshot(enhanced.builder,upgraded)
	check(original.counts == enhanced.counts,"real mall wall/slab/door/stair/window counts preserved")
	for sample_index in mini(baseline.size(),upgraded.size()):
		if baseline[sample_index]!=upgraded[sample_index]:
			print("FIRST DIFF ",baseline[sample_index]," -> ",upgraded[sample_index]); break
	check(baseline == upgraded,"all exported visual/physics geometry names/transforms/AABBs unchanged")
	check(enhanced.counts.walls == 352 and enhanced.counts.slabs == 141 and enhanced.counts.stairs == 6 and enhanced.counts.windows == 8 and enhanced.counts.doors == 78,"real four-floor source fixture")
	var material: ShaderMaterial = enhanced.builder.materials.slab
	check(material.shader == Surfaces.ARCH_SHADER,"actual slab uses architectural shader")
	check(material.get_shader_parameter("surface_kind") == 1,"slab underside/upper mode")
	check(enhanced.builder.materials.roof.get_shader_parameter("surface_kind") == 2,"roof distinct")
	check(enhanced.builder.materials.wall_int.get_shader_parameter("surface_kind") == 0,"walls distinct")
	check(enhanced.builder.materials.wall_int == enhanced.builder.materials.wall_ext,"shared wall material")
	check(enhanced.builder.materials.stair == material,"shared stair/slab shader material")
	check(enhanced.builder.materials.rail == enhanced.builder.materials.frame,"shared steel rails/frame")
	check(material.get_shader_parameter("floor_albedo") == Surfaces.texture_set("tile")[0],"real retail tile source wired")
	check(material.get_shader_parameter("service_albedo") == Surfaces.texture_set("service_tile")[0],"service floor texture wired")
	check(material.get_shader_parameter("plaster_normal") == Surfaces.texture_set("plaster")[1],"ceiling/wall normal wired")
	var assets := 0
	for key in Surfaces.SETS:
		for texture in Surfaces.texture_set(key):
			check(texture != null and texture.get_width() >= 512,"texture loaded " + key)
			assets += 1
	check(assets == 24,"fixed texture count")
	var original_dressing := Dressing.new()
	var enhanced_dressing := Dressing.new()
	enhanced_dressing.use_realistic_materials = true
	for key in ["metal","metal_dark","black","white","beige","wood_light","wood_dark","fabric_dark","cardboard","red"]:
		var mat := enhanced_dressing.material(key)
		check(mat.albedo_texture != null and mat.normal_enabled and mat.roughness_texture != null,"mapped fixture " + key)
		check(mat == enhanced_dressing.material(key),"cached shared instance " + key)
		check(original_dressing.material(key).albedo_texture == null,"rollback material " + key)
	check(enhanced_dressing.material("glass").transparency == original_dressing.material("glass").transparency,"fixture glass visibility unchanged")
	var level: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA + "level.json"))
	var probes := Profile.install_probes(world,level)
	check(probes == 4 and Profile.install_probes(world,level) == 4,"bounded idempotent per-floor probes")
	for probe in world.get_node("MallPbrProbes").get_children():
		check(probe.update_mode == ReflectionProbe.UPDATE_ONCE and not probe.enable_shadows and probe.box_projection,"static probe budget")
	var env := Environment.new()
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	Profile.tune_environment(env)
	check(not env.ssr_enabled and not env.sdfgi_enabled,"does not override user expensive settings")
	# Real retail catalog sample: verify same compound collision and batching counts on both looks.
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Dressing.ROOT + "retail.json")).kinds
	var snapshots: Array = []
	for dressing in [original_dressing,enhanced_dressing]:
		dressing.catalog = catalog
		var parent := Node3D.new()
		world.add_child(parent)
		dressing.retail(parent,"gondola_shelf",Vector3.ZERO)
		dressing.retail(parent,"gondola_shelf",Vector3(1.5,0,0))
		# The dummy renderer returns identity for MultiMesh transform reads.
		# Preserve a separate CPU-side record from the actual batching input
		# before the original nodes are freed. Renderer buffer verification
		# requires a real rendering backend.
		var groups: Dictionary = {}
		dressing._collect_batches(parent,groups)
		var batch_plan: Array = []
		for rows: Array in groups.values():
			var matrices: Array = []
			for mi: MeshInstance3D in rows:
				matrices.append(str(parent.global_transform.affine_inverse()*mi.global_transform))
			batch_plan.append([str(rows[0].mesh.get_aabb()),matrices])
		var batches: int = dressing.batch_primitives(parent)
		var snapshot: Array = []
		_geometry_snapshot(parent,snapshot)
		snapshots.append({"geometry":snapshot,"batch_plan":batch_plan,"batches":batches,"instances":dressing.instances,"meshes":dressing.meshes,"bodies":dressing.bodies,"savings":dressing.compound_savings})
		parent.free()
	print("FIXTURE_BATCHES baseline=",snapshots[0].batches," pbr=",snapshots[1].batches," geometry_records=",snapshots[0].geometry.size())
	for sample_index in mini(snapshots[0].geometry.size(),snapshots[1].geometry.size()):
		if snapshots[0].geometry[sample_index]!=snapshots[1].geometry[sample_index]:
			print("FIXTURE FIRST DIFF ",snapshots[0].geometry[sample_index], " -> ",snapshots[1].geometry[sample_index]); break
	check(snapshots[0].batch_plan == snapshots[1].batch_plan,"actual pre-batching fixture transforms and groups unchanged")
	check(snapshots[0] == snapshots[1],"fixture geometry and MultiMesh batch counts unchanged")
	print("MALL_PBR_CONTRACT checks=%d failures=%d structure=%s textures=%d probes=%d" % [checks,failures,JSON.stringify(enhanced.counts),assets,probes])
	world.free()
	quit(0 if failures == 0 else 1)
