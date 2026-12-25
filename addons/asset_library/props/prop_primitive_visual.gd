extends RefCounted
## Primitive mesh creation/identity cache. Default immutable palette keeps
## the existing bounded warm cache. Custom scene palettes share meshes while
## instances are alive, but the global cache must not own their resources.
const CAPACITY := 256
static var _warm: Dictionary = {}
static var _live: Dictionary = {}

static func weak_custom_enabled() -> bool:
	return OS.get_environment("CQB_PROP_WEAK_VISUAL_CACHE") != "0"

static func clear() -> void:
	_warm.clear()
	_live.clear()

static func counts() -> Dictionary:
	var alive := 0
	for reference: WeakRef in _live.values():
		if reference.get_ref() != null:
			alive += 1
	return {"warm":_warm.size(),"live_keys":_live.size(),"live_meshes":alive}

static func _lookup(key: String, warm: bool) -> ArrayMesh:
	if warm:
		return _warm.get(key) as ArrayMesh
	var reference := _live.get(key) as WeakRef
	if reference == null:
		return null
	var mesh := reference.get_ref() as ArrayMesh
	if mesh == null:
		_live.erase(key)
	return mesh

static func _remember(key: String, mesh: ArrayMesh, warm: bool) -> void:
	if warm:
		if _warm.size() >= CAPACITY:
			_warm.erase(_warm.keys()[0])
		_warm[key] = mesh
		return
	# Dead entries hold only weak handles; remove them before evicting a
	# still-live key. No scan per instance in the common under-limit case.
	if _live.size() >= CAPACITY:
		for old_key in _live.keys():
			if _live[old_key].get_ref() == null:
				_live.erase(old_key)
		if _live.size() >= CAPACITY:
			_live.erase(_live.keys()[0])
	_live[key] = weakref(mesh)

static func _v3(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])

static func build(parts: Array, mats: Dictionary, default_mats: Dictionary) -> MeshInstance3D:
	if parts.is_empty():
		return null
	var identities: Array = []
	var uses_custom := false
	for part in parts:
		var role: String = part.get("mat", "plastic")
		var material = mats.get(role)
		identities.append(material.get_instance_id() if material is Resource else 0)
		if material != default_mats.get(role):
			uses_custom = true
	# Compare the actual material handles used by the parts, not the identity
	# of the palette dictionary. Unchanged roles in a custom palette still
	# use the old warm path and share meshes across visits.
	var warm := not uses_custom or not weak_custom_enabled()
	var cache_key := JSON.stringify(parts) + str(identities)
	var existing := _lookup(cache_key,warm)
	if existing != null:
		var cached := MeshInstance3D.new()
		cached.name = "Visual"
		cached.mesh = existing
		return cached
	var by_mat := {}
	for p in parts:
		var m: String = p.get("mat", "plastic")
		if not by_mat.has(m):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			by_mat[m] = st
		var st: SurfaceTool = by_mat[m]
		var prim: Mesh
		if p.has("box"):
			var bm := BoxMesh.new()
			bm.size = _v3(p.box)
			prim = bm
		else:
			var cm := CylinderMesh.new()
			cm.top_radius = p.cyl[0]
			cm.bottom_radius = p.cyl[0]
			cm.height = p.cyl[1]
			cm.radial_segments = 12
			cm.rings = 1
			prim = cm
		var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(float(p.get("rot_y", 0.0)))), _v3(p.pos))
		st.append_from(prim, 0, xf)
	var mesh := ArrayMesh.new()
	for m in by_mat:
		var st: SurfaceTool = by_mat[m]
		st.generate_normals()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mats.get(m))
	var mi := MeshInstance3D.new()
	mi.name = "Visual"
	mi.mesh = mesh
	_remember(cache_key,mesh,warm)
	return mi

