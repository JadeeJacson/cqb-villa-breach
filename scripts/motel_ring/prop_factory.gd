class_name MotelRingPropFactory
extends RefCounted
## Scoped STATIC preview adapter of asset-library PropCatalog. Not its gameplay factory.
## Reuses compound primitive mesh/collision data and actual glTF; missing models fail closed.
const CATALOG: JSON = preload("res://assets/motel_ring/catalog.json")
static var _primitive_mesh_cache: Dictionary = {}
static var failures: Array[String] = []
static func material_defs() -> Dictionary:
	return CATALOG.data.get("material_defs", {})
static func create(kind: String, _params: Dictionary = {}, materials: Dictionary = {}) -> Node3D:
	if not CATALOG.data.kinds.has(kind):
		failures.append("unknown kind " + kind)
		return null
	var sp: Dictionary = CATALOG.data.kinds[kind]
	var mats: Dictionary = MotelRingMaterials.default() if materials.is_empty() else materials
	var root := StaticBody3D.new()
	root.collision_layer = 1
	root.collision_mask = 0
	root.set_meta("motel_kind", kind)
	var primitives: Array = []
	for p in sp.get("parts", []):
		if p.has("model"):
			if not ResourceLoader.exists(p.model):
				failures.append("missing model " + str(p.model))
				root.free()
				return null
			var packed := load(p.model) as PackedScene
			if packed == null:
				failures.append("invalid model " + str(p.model))
				root.free()
				return null
			var instance := packed.instantiate() as Node3D
			instance.position = _v3(p.get("pos", [0,0,0]))
			instance.rotation.y = deg_to_rad(float(p.get("rot_y",0)))
			instance.scale = _v3(p.get("scale",[1,1,1]))
			root.add_child(instance)
		else:
			primitives.append(p)
	if not primitives.is_empty():root.add_child(_merged_mesh(primitives, mats))
	# Drawer/cupboard fronts frozen closed. No inventory/lock/push/break implementation.
	for panel in sp.get("drawers", []):
		var size: Array = panel.get("size",[.4,.2,.35])
		var pos: Array = panel.get("pos",[0,0,0])
		root.add_child(_merged_mesh([{"box":[size[0],size[1],.025],"pos":[pos[0],pos[1],pos[2]+size[2]*.5],"mat":panel.get("mat","wood")}],mats))
	for panel in sp.get("doors", []):
		if panel.has("size"):
			var size: Array = panel.size
			var hinge: Array = panel.get("hinge",[0,0,0])
			var sign_x := 1.0 if float(panel.get("open_degrees",-90)) < 0 else -1.0
			root.add_child(_merged_mesh([{"box":size,"pos":[hinge[0]+sign_x*size[0]*.5,hinge[1]+size[1]*.5,hinge[2]],"mat":panel.get("mat","wood")}],mats))
	if sp.get("mount","floor") == "floor" and sp.get("tier","fixed") != "decor":_add_collision(root,sp)
	return root
static func _merged_mesh(parts: Array, mats: Dictionary) -> MeshInstance3D:
	if parts.is_empty():
		return null
	var identities: Array = []
	for part in parts:
		var material = mats.get(part.get("mat", "plastic"))
		identities.append(material.get_instance_id() if material is Resource else 0)
	var cache_key := JSON.stringify(parts) + str(identities)
	if _primitive_mesh_cache.has(cache_key):
		var cached := MeshInstance3D.new()
		cached.name = "Visual"
		cached.mesh = _primitive_mesh_cache[cache_key]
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
	if _primitive_mesh_cache.size() >= 256:
		_primitive_mesh_cache.erase(_primitive_mesh_cache.keys()[0])
	_primitive_mesh_cache[cache_key] = mesh
	return mi

static func _add_collision(root: CollisionObject3D, sp: Dictionary) -> void:
	var raw = sp.get("collision", [])
	if raw is String:  # "none"
		return
	var cols: Array = raw
	if cols.is_empty():
		var s: Array = sp.get("size", [0.5, 0.5, 0.5])
		cols = [{"box": s, "pos": [0, s[1] * 0.5, 0]}]
	for c in cols:
		var cs := CollisionShape3D.new()
		if c.has("hull"):
			var convex := ConvexPolygonShape3D.new()
			var points := PackedVector3Array()
			for point in c.hull: points.append(_v3(point))
			convex.points = points
			cs.shape = convex
		else:
			var bs := BoxShape3D.new()
			bs.size = _v3(c.box)
			cs.shape = bs
		cs.position = _v3(c.get("pos", [0, 0, 0]))
		root.add_child(cs)


static func _v3(a: Array) -> Vector3:
	return Vector3(a[0],a[1],a[2])
