class_name PropCatalog
extends RefCounted
## 数据驱动的摆件工厂：读 catalog/catalog.json，按 kind 生成带碰撞与交互行为的节点。
## 原点 = 底面中心，正面朝 +Z。新增摆件只改 JSON。
## 外观合并：同一摆件的静态部件按材质合成一个 ArrayMesh（每材质 1 个 draw call），抽屉 / 柜门单独成件。

const _CATALOG: JSON = preload("../catalog/catalog.json")
## 【CQB vendor 子集】本副本随电视台关卡 vendor 了 8 个包（见 addons/asset_library/VENDOR.md）；
## 上游 asset-library 的 _PACKS 为全量 27 包，重新同步时按 VENDOR.md 的口径再裁剪。
## P2 零号频道精品化（2026-11-26）：新增 N/O/P 三包演播室/导播间/新闻编辑真模型资产
##（studio_tv/电视墙/监视墙/主播台/导播台/ON AIR 灯/影视灯等），补电视台白盒美术。
## 摆件包：每个包是一个 JSON（结构同 catalog.json 的 kinds / materials），启动后合并进目录。
## 新增一个包 = 把 JSON 放进 catalog/packs/ 并在这里加一行 preload（preload 才能随导出打包）。
const _PACKS: Array[JSON] = [
	preload("../catalog/packs/realism_expansion_b.json"),
	preload("../catalog/packs/realism_expansion_i.json"),
	preload("../catalog/packs/realism_expansion_m.json"),
	preload("../catalog/packs/realism_expansion_n.json"),
	preload("../catalog/packs/realism_expansion_o.json"),
	preload("../catalog/packs/realism_expansion_p.json"),
	preload("../catalog/packs/tv_station.json"),
	preload("../catalog/packs/residential.json"),
	preload("../catalog/packs/retail.json"),
]

static var _merged: Dictionary = {}
# Bounded cache shares immutable primitive visuals, never physics or instance state.
static var _primitive_mesh_cache: Dictionary = {}
static func clear_visual_cache() -> void:
	_primitive_mesh_cache.clear()

static func data() -> Dictionary:
	if _merged.is_empty():
		var d: Dictionary = (_CATALOG.data as Dictionary).duplicate(true)
		d["material_defs"] = {}
		for pack in _PACKS:
			var pd: Dictionary = pack.data
			for k in pd.get("kinds", {}):
				d.kinds[k] = pd.kinds[k]
			for m in pd.get("materials", []):
				if not d.materials.has(m):
					d.materials.append(m)
			# 数据化材质：{名字: {color:[r,g,b(,a)], rough, metallic, emissive}}，由 PropMaterials 生成（见 docs/ASSETS.md）
			for m in pd.get("material_defs", {}):
				d.material_defs[m] = pd.material_defs[m]
				if not d.materials.has(m):
					d.materials.append(m)
		_merged = d
	return _merged

static func material_defs() -> Dictionary:
	return data().get("material_defs", {})

static func kinds() -> Array:
	return data().kinds.keys()

static func has(kind: String) -> bool:
	return data().kinds.has(kind)

static func spec(kind: String) -> Dictionary:
	return data().kinds.get(kind, {})

static func size(kind: String) -> Vector3:
	var s: Array = spec(kind).get("size", [0.5, 0.5, 0.5])
	return Vector3(s[0], s[1], s[2])

static func tier(kind: String) -> String:
	return spec(kind).get("tier", "fixed")

## params: loot = [[item_kind, ...], ...]（按 抽屉 0..n、柜门 0..m 依次放入各容器）、locked = bool / Array[bool]、
## mass_scale、seed。materials 为空则用默认灰盒材质。
static func create(kind: String, params: Dictionary = {}, materials: Dictionary = {}) -> Node3D:
	if not has(kind):
		push_error("PropCatalog: 未知摆件 %s" % kind)
		return null
	var sp := spec(kind)
	# New authored packs may opt into contact-ready physics; old IDs keep legacy behavior.
	if sp.get("interaction_mode", "legacy") == "composable" and not params.get("legacy_physics", false):
		return create_composable(kind, params.get("capabilities", {}), params, materials)
	var mats: Dictionary = materials if not materials.is_empty() else PropMaterials.default()
	var tr: String = sp.get("tier", "fixed")
	var root: Node3D
	match tr:
		"pushable":
			var p := PropPush.new()
			p.kind = kind
			p.mass = float(sp.get("mass", 5.0)) * float(params.get("mass_scale", 1.0))
			root = p
		"breakable":
			var b := PropBreakable.new()
			b.kind = kind
			b.hp = float(sp.get("hp", 1.0))
			var d: Array = sp.get("dust", [0.85, 0.82, 0.76])
			b.dust_color = Color(d[0], d[1], d[2])
			b.height = size(kind).y
			b.dust_radius = clampf(size(kind).x * 0.9, 0.08, 0.35)
			root = b
		"pickup":
			var k := PropPickup.new()
			k.item_id = kind
			k.label = String(sp.get("label", kind))
			root = k
		"decor":
			# 纯装饰（挂件 / 贴纸）：collision = "none" 时只是一个 Node3D，不进物理世界
			if sp.get("collision", []) is String:
				root = Node3D.new()
				root.set_meta(&"prop_kind", kind)
			else:
				root = _static_body(kind)
		_:
			root = _static_body(kind)
	root.name = kind
	if tr == "fixed":
		PropInteract.register(root, PropInteract.Tier.FIXED, kind)
	_add_visual(root, sp.get("parts", []), mats, kind)
	if root is CollisionObject3D:
		_add_collision(root, sp)
	var containers := 0
	var locked_param = params.get("locked", false)
	var loot: Array = params.get("loot", [])
	for d in sp.get("drawers", []):
		var part := _make_drawer(d, mats)
		part.locked = _locked(locked_param, containers)
		root.add_child(part)
		_fill(part, d.get("slots", []), loot[containers] if containers < loot.size() else [], mats)
		containers += 1
	for d in sp.get("doors", []):
		var part := _make_door(d, mats)
		part.locked = _locked(locked_param, containers)
		root.add_child(part)
		_fill(root, d.get("slots", []), loot[containers] if containers < loot.size() else [], mats)
		containers += 1
	return root

## Explicit opt-in: fixed/decor/animated containers retain their existing implementation.
static func create_composable(kind: String, overrides: Dictionary = {}, params: Dictionary = {}, materials: Dictionary = {}) -> Node3D:
	var profile := PropCapabilityProfile.resolve(kind, overrides)
	if profile.is_empty():
		return null
	if not profile.dynamic:
		var legacy_params := params.duplicate()
		legacy_params["legacy_physics"] = true
		return create(kind, legacy_params, materials)
	var root := PropReactiveBody.new()
	root.name = kind
	root.configure(kind, profile)
	var mats := materials if not materials.is_empty() else PropMaterials.default()
	_add_visual(root, spec(kind).get("parts", []), mats, kind)
	_add_collision(root, spec(kind))
	return root

# ---------- 外观 ----------
static func _add_visual(root: Node3D, parts: Array, mats: Dictionary, kind: String = "") -> void:
	# parts 里有两种：box / cyl（按材质合并成一个 ArrayMesh）与 model（glTF 场景，随 tools/import_model.py 生成）
	var prims: Array = []
	var models: Array = []
	for p in parts:
		if p.has("model"):
			models.append(p)
		else:
			prims.append(p)
	var mi := _merged_mesh(prims, mats)
	if mi != null:
		root.add_child(mi)
	for p in models:
		_add_model(root, p, kind)

## 导入的模型：res:// 路径的 PackedScene（.gltf / .glb / .tscn）。pos / scale / rot_y 由导入工具写入（把包围盒底面中心对到原点）。
## 模型缺失（还没在编辑器里导入）时放一个同尺寸的灰盒占位并警告，不让整张地图崩。
static func _add_model(root: Node3D, p: Dictionary, kind: String) -> void:
	var path := String(p.model)
	var res = load(path) if ResourceLoader.exists(path) else null
	if res is PackedScene:
		var n := (res as PackedScene).instantiate() as Node3D
		if n != null:
			var s := float(p.get("scale", 1.0))
			n = PropModelLOD.wrap(n, p)
			n.name = "Model"
			n.set_meta(&"asset_library_model", path)
			n.scale = Vector3(s, s, s)
			n.rotation.y = deg_to_rad(float(p.get("rot_y", 0.0)))
			n.position = _v3(p.get("pos", [0, 0, 0]))
			root.add_child(n)
			return
	push_warning("PropCatalog: %s 的模型 %s 无法加载，使用占位盒" % [kind, path])
	var sz := size(kind)
	var ph := _merged_mesh([{"box": [sz.x, sz.y, sz.z], "pos": [0, sz.y * 0.5, 0], "mat": "plastic"}], PropMaterials.default())
	if ph != null:
		root.add_child(ph)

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

static func _static_body(kind: String) -> StaticBody3D:
	var s := StaticBody3D.new()
	s.collision_layer = PropLayers.STATIC
	s.collision_mask = 0
	s.set_meta(&"prop_kind", kind)
	return s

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

# ---------- 抽屉 / 柜门 ----------
static func _make_drawer(d: Dictionary, mats: Dictionary) -> PropOpenable:
	var o := PropOpenable.new()
	o.mode = PropOpenable.Mode.SLIDE
	o.name = "Drawer"
	o.label = String(d.get("label", "抽屉"))
	o.slide = _v3(d.slide)
	o.position = _v3(d.pos)
	if d.has("parts"):
		_add_visual(o, d.parts, mats)
		_add_collision(o, d)
		return o
	var s := _v3(d.size)
	var m: String = d.get("mat", "wood")
	var t := 0.02
	var parts := [
		{"box": [s.x, s.y, t], "pos": [0, 0, s.z * 0.5 - t * 0.5], "mat": m},           # 面板
		{"box": [s.x - 0.04, t, s.z - t], "pos": [0, -s.y * 0.5 + t * 0.5, -t * 0.5], "mat": m},  # 抽屉底
		{"box": [t, s.y * 0.6, s.z - t], "pos": [-s.x * 0.5 + 0.03, -s.y * 0.2, -t * 0.5], "mat": m},
		{"box": [t, s.y * 0.6, s.z - t], "pos": [s.x * 0.5 - 0.03, -s.y * 0.2, -t * 0.5], "mat": m},
		{"box": [s.x - 0.06, s.y * 0.6, t], "pos": [0, -s.y * 0.2, -s.z * 0.5 + t], "mat": m},
		{"box": [0.12, 0.02, 0.025], "pos": [0, s.y * 0.15, s.z * 0.5 + 0.012], "mat": "metal"},  # 把手
	]
	var mi := _merged_mesh(parts, mats)
	o.add_child(mi)
	# 碰撞只要面板 + 抽屉底：内部留空，射线才能打到里面的物品
	_add_collision(o, {"collision": [
		{"box": [s.x, s.y, t], "pos": [0, 0, s.z * 0.5 - t * 0.5]},
		{"box": [s.x - 0.04, t, s.z - t], "pos": [0, -s.y * 0.5 + t * 0.5, -t * 0.5]}]})
	return o

static func _make_door(d: Dictionary, mats: Dictionary) -> PropOpenable:
	var o := PropOpenable.new()
	o.mode = PropOpenable.Mode.HINGE
	o.name = "Door"
	o.label = String(d.get("label", "柜门"))
	o.open_degrees = float(d.open_degrees)
	o.rotation_axis = _v3(d.get("rotation_axis", [0, 1, 0]))
	o.position = _v3(d.hinge)
	if d.has("parts"):
		_add_visual(o, d.parts, mats)
		_add_collision(o, d)
		return o
	var s := _v3(d.size)
	var dir := 1.0 if float(d.open_degrees) < 0.0 else -1.0  # 左门（负角）门板伸向 +X
	var m: String = d.get("mat", "wood")
	var parts := [
		{"box": [s.x, s.y, s.z], "pos": [dir * s.x * 0.5, s.y * 0.5, 0], "mat": m},
		{"box": [0.02, 0.12, 0.025], "pos": [dir * (s.x - 0.05), s.y * 0.5, s.z * 0.5 + 0.012], "mat": "metal"},
	]
	o.add_child(_merged_mesh(parts, mats))
	_add_collision(o, {"collision": [{"box": [s.x, s.y, s.z], "pos": [dir * s.x * 0.5, s.y * 0.5, 0]}]})
	return o

static func _fill(host: Node3D, slots: Array, items: Array, mats: Dictionary) -> void:
	var n := mini(slots.size(), items.size())
	for i in n:
		var item := create(String(items[i]), {}, mats)
		if item == null:
			continue
		item.position = _v3(slots[i])
		host.add_child(item)

static func _locked(param, idx: int) -> bool:
	if param is Array:
		return idx < param.size() and bool(param[idx])
	return bool(param)

static func _v3(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
