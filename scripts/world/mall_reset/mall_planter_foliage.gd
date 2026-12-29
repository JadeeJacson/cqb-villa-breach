extends RefCounted
## Low-cost, opaque rooted green plants for the actual existing pot assets.
## Never adds colliders or expands the original physical planter bounds.
## Ceramic planter GLTF already includes a complete plant. Its top AABB is
## foliage, not a rim; native source/offline inspection confirmed it.
const KEYS := ["rectangular_planter_trough_real"]
const VERSION := "mall-rooted-foliage-v1"
const MAX_POTS := 160
const MAX_LEAVES_PER_POT := 24

static func enabled() -> bool:
	return OS.get_environment("CQB_MALL_ROOTED_FOLIAGE") != "0"

static func source(instance: Node3D, key: String) -> Dictionary:
	if key not in KEYS: return {}
	var visuals: Array[Node] = instance.find_children("*","MeshInstance3D",true,false)
	if instance is MeshInstance3D: visuals.append(instance)
	var bounds := AABB()
	var found := false
	for child in visuals:
		var mesh := child as MeshInstance3D
		if mesh.mesh == null: continue
		var part: AABB = (instance.global_transform.affine_inverse()*mesh.global_transform)*mesh.mesh.get_aabb()
		bounds = bounds.merge(part) if found else part
		found = true
	# This is a small decorative pot, not an arbitrary object replacement.
	if not found or bounds.size.x < .12 or bounds.size.x > 1.2 or bounds.size.y < .18 or bounds.size.y > .7 or bounds.size.z < .12 or bounds.size.z > .6:
		return {}
	return {"key":key,"transform":instance.global_transform,"bounds":bounds}

static func leaf_mesh() -> ArrayMesh:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGMENTS := 10
	# A tapered, gently arched leaf with a central vein ridge. One opaque
	# mesh reused for all leaves; no transparent cards or texture downloads.
	for i in SEGMENTS:
		for side in 2:
			var points := [Vector2i(i,side),Vector2i(i+1,side),Vector2i(i+1,side+1),
				Vector2i(i,side),Vector2i(i+1,side+1),Vector2i(i,side+1)]
			for point: Vector2i in points:
				var t := float(point.x)/SEGMENTS
				var cross := float(point.y-1)
				var width := .007+.18*pow(maxf(sin(PI*t),0.0),.8)
				var lift := .52*sin(t*PI*.77)+.08*t
				var ridge := .055*sin(PI*t)
				var color := Color("#386043").lerp(Color("#668b46"),t)
				if point.y == 1: color = color.lightened(.09)
				else: color = color.darkened(.12)
				builder.set_color(color)
				builder.set_uv(Vector2(float(point.y)*.5,t))
				builder.add_vertex(Vector3(cross*width,lift+ridge*(1.0-absf(cross)),-t))
	builder.index()
	builder.generate_normals()
	return builder.commit()

static func _cell(point: Vector3) -> Vector3i:
	return Vector3i(floori(point.x/16.0),floori((point.y+3.6)/4.2),floori(point.z/16.0))

static func plan(world_transform: Transform3D, sources: Array[Dictionary]) -> Dictionary:
	var groups := {}
	var selected := 0
	var leaves := 0
	var soils := 0
	for info: Dictionary in sources:
		if selected >= MAX_POTS: break
		var key: String = info.key
		if key not in KEYS: continue
		var bounds: AABB = info.bounds
		var at: Transform3D = world_transform.affine_inverse()*info.transform
		var center := bounds.get_center()
		var top := bounds.end.y
		var cell := _cell(at.origin)
		var soil_size := Vector3(bounds.size.x*.85,.035,bounds.size.z*.78)
		var soil_origin := Vector3(center.x,top-.0525,center.z)
		var soil_transform := at*Transform3D(Basis.from_scale(soil_size),soil_origin)
		_add(groups,cell,"soil",soil_transform,Color.WHITE)
		soils += 1
		# Per-pot local seed: does not consume global randomness or change gameplay.
		var random := RandomNumberGenerator.new()
		random.seed = str([key,at.origin]).hash()
		var cluster_count := 3
		var leaf_count := 7
		for cluster in cluster_count:
			var root_x := center.x + (cluster-1)*bounds.size.x*.29
			var root_position := Vector3(root_x,top-.040,center.z)
			for leaf in leaf_count:
				var angle := TAU*float(leaf)/leaf_count+random.randf_range(-.18,.18)
				var length := random.randf_range(.14,.22)
				var height := random.randf_range(.20,.34)
				var width := random.randf_range(.17,.25)
				var basis := Basis(Vector3.UP,angle)*Basis.from_scale(Vector3(width,height,length))
				var tint := Color(random.randf_range(.82,1.0),random.randf_range(.85,1.0),random.randf_range(.78,.96))
				_add(groups,cell,"leaf",at*Transform3D(basis,root_position),tint)
				leaves += 1
		selected += 1
	return {"groups":groups,"pots":selected,"leaves":leaves,"soil":soils,"skipped":sources.size()-selected}

static func _add(groups: Dictionary, cell: Vector3i, kind: String, transform: Transform3D, color: Color) -> void:
	var key := str(cell)+":"+kind
	if not groups.has(key): groups[key] = {"kind":kind,"parts":[]}
	groups[key].parts.append({"transform":transform,"color":color})

static func install(world: Node3D, sources: Array[Dictionary]) -> Dictionary:
	var layout := plan(world.global_transform,sources)
	if layout.pots == 0:
		return {"profile":VERSION,"pots":0,"leaves":0,"soil":0,"skipped":layout.skipped,"batches":0,"leaf_triangles":0}
	var leaf := leaf_mesh()
	var foliage_material := StandardMaterial3D.new()
	foliage_material.vertex_color_use_as_albedo = true
	foliage_material.vertex_color_is_srgb = true
	foliage_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	foliage_material.roughness = .91
	foliage_material.metallic = 0.0
	var soil_material := StandardMaterial3D.new()
	soil_material.albedo_color = Color("#5c4a39")
	soil_material.roughness = 1.0
	var trough_soil := BoxMesh.new()
	trough_soil.size = Vector3.ONE
	var mesh_by_kind := {"leaf":leaf,"soil":trough_soil}
	var holder := Node3D.new()
	holder.name = "MallRootedFoliage"
	world.add_child(holder)
	var batches := 0
	for group: Dictionary in layout.groups.values():
		var parts: Array = group.parts
		var kind: String = group.kind
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = kind == "leaf"
		multi.mesh = mesh_by_kind[kind]
		multi.instance_count = parts.size()
		for i in parts.size():
			multi.set_instance_transform(i,parts[i].transform)
			if multi.use_colors: multi.set_instance_color(i,parts[i].color)
		var instance := MultiMeshInstance3D.new()
		instance.name = "Greenery_%d_%s" % [batches,kind]
		instance.multimesh = multi
		instance.material_override = foliage_material if kind == "leaf" else soil_material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(instance)
		batches += 1
	return {"profile":VERSION,"pots":layout.pots,"leaves":layout.leaves,"soil":layout.soil,"skipped":layout.skipped,"batches":batches,"leaf_triangles":int(leaf.surface_get_array_index_len(0)/3)}
