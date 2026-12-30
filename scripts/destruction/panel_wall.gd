extends Node3D
## Adapted from destruction-spike/scripts/cqb_lab/cqb_wall.gd:
## zero-shrink merged skin, per-cell convex collision and anchored bond cascade.
## Local XY is the panel plane; rotate the node for a wall or perimeter-anchored slab.
## Blasts update the ledger immediately, but mesh/collision swap together deferred.
## After geometry_changed, wait the next physics_frame before navigation/ray queries.

signal geometry_changed(revision: int)

const Materials := preload("res://scripts/destruction/panel_materials.gd")
const BLAST_SPEED := 6.5
# Layer 31: audited against project actors, Hitboxes (32), rays and ragdoll (1<<19).
# Queries must select gameplay layers; an explicit all-bits query includes debris.
const DEBRIS_LAYER := 1 << 30
const WORLD_LAYER := 1

@export_enum("ground", "perimeter") var anchor_mode := "ground"
@export_enum("plaster", "floor") var material_role := "plaster"
@export_range(0, 128, 1) var max_active_fragments := 24
@export_range(0.1, 5.0, 0.05) var fragment_lifetime := 1.55
@export_range(0.05, 1.0, 0.05) var fade_duration := 0.5

var geometry_revision := 0
var committed_revision := 0
var shards: Dictionary = {}
var bonds: Dictionary = {}
var detach_events: Array = []
var blast_events: Array = []
var _original_data: Dictionary = {}
var _adj: Dictionary = {}
var _thick := 0.2
var _width := 4.0
var _height := 3.0
var _mat_wall: StandardMaterial3D
var _breach_prof: Dictionary = {}
var _skin_body: StaticBody3D
var _skin_mi: MeshInstance3D
var _pending_debris: Array = []
var _debris: Dictionary = {}
var _commit_queued := false
var _clear_debris_requested := false
var _query_after_frame := -1

func _ready() -> void:
	if geometry_revision > committed_revision:
		_queue_commit()

func build_from_dict(data: Dictionary) -> void:
	_original_data = data.duplicate(true)
	_restore_data()

func reset_panel() -> void:
	if not _original_data.is_empty():
		_restore_data()

func _restore_data() -> void:
	# Keep the old visible/physical skin until the deferred atomic replacement.
	_clear_debris_requested = true
	_pending_debris.clear()
	shards.clear()
	bonds.clear()
	_adj.clear()
	detach_events.clear()
	blast_events.clear()
	var data := _original_data.duplicate(true)
	_thick = float(data["meta"]["wall_thickness"])
	_width = float(data["meta"]["wall_w"])
	_height = float(data["meta"]["wall_h"])
	_mat_wall = Materials.create(material_role)
	_breach_prof = Materials.breach_profile(material_role)
	for f in data["fragments"]:
		var id := int(f["id"])
		var cen := Vector2(float(f["centroid"][0]), float(f["centroid"][1]))
		var abs_poly: Array = []
		for p in f["poly"]:
			abs_poly.append(cen + Vector2(float(p[0]), float(p[1])))
		var rp := Vector3(float(f["rest_pos"][0]), float(f["rest_pos"][1]), float(f["rest_pos"][2]))
		shards[id] = {"data": f, "abs_poly": abs_poly, "rest_pos": rp,
			"area": float(f["area"]), "mass": float(f["mass"]),
			"state": "structure", "body": null,
			"anchor": (f.get("anchors", {}) as Dictionary).has(anchor_mode)}
	for b in data["bonds"]:
		var a := int(b[0])
		var bb := int(b[1])
		var k := "%d|%d" % [mini(a, bb), maxi(a, bb)]
		bonds[k] = {"a": a, "b": bb, "strength": float(b[2]), "broken": false}
		if not _adj.has(a):
			_adj[a] = []
		if not _adj.has(bb):
			_adj[bb] = []
		_adj[a].append([bb, k])
		_adj[bb].append([a, k])
	_rebuild_skin()

func apply_blast(center_global: Vector3, spec: Dictionary) -> Dictionary:
	var radius := float(spec.get("radius", 1.0))
	var direction: Vector3 = spec.get("in_dir", -global_basis.z)
	if not is_inside_tree() or shards.is_empty() or radius <= 0.0 or not is_finite(radius) \
			or not center_global.is_finite() or not direction.is_finite() or direction.is_zero_approx():
		return {"accepted": false, "geometry_revision": geometry_revision}
	var center := to_local(center_global)
	# Input and output are world-space; the source blast formula runs panel-local.
	var in_dir := (global_basis.inverse() * direction).normalized()
	var source := String(spec.get("source", "panel_blast"))
	# 材质差异化破坏：抗爆抬高有效半径门槛（混凝土同当量炸开的洞更小），
	# 碎块速度按材质缩放（石膏板轻脆飞得快、混凝土碎块沉）。
	var resistance := float(_breach_prof.get("resistance", 1.0))
	var frag_speed := float(_breach_prof.get("frag_speed", 1.0))
	var eff_radius := radius / maxf(resistance, 0.1)
	var direct: Array = []
	var broken0 := _broken_bond_count()
	for id in shards:
		var rec: Dictionary = shards[id]
		if rec["state"] != "structure":
			continue
		var rp: Vector3 = rec["rest_pos"]
		var d := rp.distance_to(center)
		if d > eff_radius:
			continue
		var falloff := clampf(1.15 - d / eff_radius, 0.3, 1.0)
		var radial := rp - center
		radial.y = 0.0
		radial = radial.normalized() if radial.length() > 0.05 else Vector3.ZERO
		var vel := (in_dir + radial * 0.6 + Vector3.UP * 0.32).normalized() * BLAST_SPEED * falloff * frag_speed
		direct.append(id)
		_detach(id, vel, source)
	var cascade: Array = []
	var anchored := _anchored_set()
	for id in shards:
		if shards[id]["state"] == "structure" and not anchored.has(id):
			cascade.append(id)
	for id in cascade:
		_detach(id, in_dir * 1.2 + Vector3.UP * 0.3, "anchor_loss")
	if not direct.is_empty() or not cascade.is_empty():
		_rebuild_skin()
	var ev := {"accepted": true, "source": source, "center_global": center_global,
		"radius": radius, "direct_ids": direct, "cascade_ids": cascade,
		"bonds_broken": _broken_bond_count() - broken0,
		"missing_area": ledger()["missing_area"], "geometry_revision": geometry_revision,
		"committed_revision": committed_revision, "geometry_pending": geometry_revision != committed_revision}
	blast_events.append(ev)
	return ev

func _anchored_set() -> Dictionary:
	var seen: Dictionary = {}
	var queue: Array = []
	for id in shards:
		if shards[id]["state"] == "structure" and bool(shards[id]["anchor"]):
			seen[id] = true
			queue.append(id)
	while not queue.is_empty():
		var cur: int = queue.pop_back()
		for pair in _adj.get(cur, []):
			var nid := int(pair[0])
			if seen.has(nid) or not shards.has(nid) or shards[nid]["state"] != "structure":
				continue
			if bool(bonds[pair[1]]["broken"]):
				continue
			seen[nid] = true
			queue.append(nid)
	return seen

func _detach(id: int, velocity_local: Vector3, cause: String) -> void:
	var rec: Dictionary = shards[id]
	if rec["state"] != "structure":
		return
	rec["state"] = "detached"
	for pair in _adj.get(id, []):
		bonds[pair[1]]["broken"] = true
	var velocity_global := global_basis * velocity_local
	_pending_debris.append({"id": id, "velocity": velocity_global,
		"transform": global_transform * Transform3D(Basis.IDENTITY, rec["rest_pos"])})
	detach_events.append({"id": id, "cause": cause, "velocity_global": velocity_global})

func _rebuild_skin() -> void:
	geometry_revision += 1
	_queue_commit()

func _queue_commit() -> void:
	if _commit_queued or not is_inside_tree():
		return
	_commit_queued = true
	_commit_geometry.call_deferred()

func _commit_geometry() -> void:
	_commit_queued = false
	if not is_inside_tree():
		return
	var revision := geometry_revision
	# This entire operation runs outside physics query flushing, even when a blast
	# was requested from body_entered. Do not hide the old mesh ahead of collision.
	if _clear_debris_requested:
		for id in _debris.keys():
			_retire_debris(id)
		_clear_debris_requested = false
	var body := StaticBody3D.new()
	body.name = "PanelSkin"
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	body.set_meta("destructible_panel", self)
	body.set_meta("surf", "concrete")
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var structure_polys: Array = []
	for id in shards:
		if shards[id]["state"] == "structure":
			structure_polys.append(shards[id]["abs_poly"])
	for id in shards:
		var rec: Dictionary = shards[id]
		if rec["state"] != "structure":
			continue
		var arrs := _frag_arrays(rec, _open_edges(rec, structure_polys))
		verts.append_array(arrs["verts"])
		norms.append_array(arrs["norms"])
		uvs.append_array(arrs["uvs"])
		var shape := CollisionShape3D.new()
		var conv := ConvexPolygonShape3D.new()
		conv.points = arrs["cpts"]
		shape.shape = conv
		shape.position = rec["rest_pos"]
		body.add_child(shape)
	# Disable/remove old collision before queue_free: no ghost hit during this frame.
	if is_instance_valid(_skin_body):
		_retire_body(_skin_body)
	if is_instance_valid(_skin_mi):
		remove_child(_skin_mi)
		_skin_mi.queue_free()
	_skin_body = body
	_skin_mi = null
	add_child(body)
	if not verts.is_empty():
		_skin_mi = MeshInstance3D.new()
		_skin_mi.name = "PanelSurface"
		_skin_mi.mesh = _mesh(verts, norms, uvs)
		_skin_mi.material_override = _mat_wall
		add_child(_skin_mi)
	for id in _debris:
		(_debris[id]["body"] as RigidBody3D).add_collision_exception_with(body)
	# Budget affects visual debris only, never structure, bonds, or hole geometry.
	var had_detach := not _pending_debris.is_empty()
	for pending in _pending_debris:
		var id := int(pending["id"])
		if _debris.size() >= maxi(0, max_active_fragments):
			shards[id]["state"] = "vanished"
			continue
		_spawn_debris(pending)
	_pending_debris.clear()
	committed_revision = revision
	_query_after_frame = Engine.get_physics_frames() + 1
	# 墙体破坏丰富化（效果维度）：本次提交有碎片脱落才喷粉尘+碎屑+闪光+闷响，
	# 粉尘量按材质缩放。复位/无破坏（had_detach=false）不喷；预算0仍喷（脱落真实发生）。
	if had_detach:
		var burst_at := global_position + Vector3.UP * (_height * 0.5)
		if not blast_events.is_empty():
			burst_at = (blast_events[-1] as Dictionary).get("center_global", burst_at)
		Effects.breach_burst(burst_at, global_basis.z, float(_breach_prof.get("dust", 1.0)))
	geometry_changed.emit(revision)

func _retire_body(body: PhysicsBody3D) -> void:
	body.collision_layer = 0
	body.collision_mask = 0
	for child in body.get_children():
		if child is CollisionShape3D:
			child.disabled = true
	remove_child(body)
	body.queue_free()

func _spawn_debris(pending: Dictionary) -> void:
	var id := int(pending["id"])
	var rec: Dictionary = shards[id]
	var arrs := _frag_arrays(rec, {-2: true})
	var verts: PackedVector3Array = arrs["verts"]
	# Skin vertices are panel-local; rigid-body vertices must be centroid-local.
	for i in verts.size():
		verts[i] -= rec["rest_pos"] as Vector3
	var rb := RigidBody3D.new()
	rb.name = "PanelFragment_%d" % id
	rb.mass = maxf(0.001, float(rec["mass"]) * float(_breach_prof.get("debris_mass", 1.0)))
	rb.collision_layer = DEBRIS_LAYER
	rb.collision_mask = WORLD_LAYER
	rb.contact_monitor = true
	rb.max_contacts_reported = 4
	rb.set_meta("panel_fragment", id)
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(verts, arrs["norms"], arrs["uvs"])
	var mat := _mat_wall.duplicate() as StandardMaterial3D
	mi.material_override = mat
	rb.add_child(mi)
	var shape := CollisionShape3D.new()
	var conv := ConvexPolygonShape3D.new()
	conv.points = arrs["cpts"]
	shape.shape = conv
	rb.add_child(shape)
	add_child(rb)
	rb.top_level = true
	rb.global_transform = pending["transform"]
	rb.add_collision_exception_with(_skin_body)
	rb.linear_velocity = pending["velocity"]
	rb.body_entered.connect(_on_shard_contact.bind(id))
	rec["body"] = rb
	_debris[id] = {"body": rb, "mesh": mi, "material": mat, "age": 0.0, "fade": -1.0}

func _on_shard_contact(_body: Node, id: int) -> void:
	# Contact callbacks only change bookkeeping, never the physics space.
	if _debris.has(id) and float(_debris[id]["fade"]) < 0.0:
		_debris[id]["fade"] = 0.0

func _physics_process(delta: float) -> void:
	for id in _debris.keys():
		var item: Dictionary = _debris[id]
		item["age"] = float(item["age"]) + delta
		var age := float(item["age"])
		var duration := minf(fade_duration, fragment_lifetime)
		if age >= fragment_lifetime - duration and float(item["fade"]) < 0.0:
			item["fade"] = 0.0
		if float(item["fade"]) >= 0.0:
			item["fade"] = float(item["fade"]) + delta
			var mat: StandardMaterial3D = item["material"]
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color.a = clampf(1.0 - float(item["fade"]) / maxf(duration, 0.001), 0.0, 1.0)
		if age >= fragment_lifetime or float(item["fade"]) >= duration:
			_expire_debris.call_deferred(id, item["body"])
	# Lowering a live budget also only retires already detached visuals.
	var ids := _debris.keys()
	for i in maxi(0, ids.size() - maxi(0, max_active_fragments)):
		_expire_debris.call_deferred(ids[i], _debris[ids[i]]["body"])

func _expire_debris(id: int, expected_body: RigidBody3D) -> void:
	# A reset/rebuild may have reused this fragment id before the deferred call.
	if _debris.has(id) and is_instance_valid(expected_body) and _debris[id]["body"] == expected_body:
		_retire_debris(id)

func _retire_debris(id: int) -> void:
	var body: RigidBody3D = _debris[id]["body"]
	if shards.has(id) and shards[id]["body"] == body:
		shards[id]["body"] = null
		shards[id]["state"] = "vanished"
	_retire_body(body)
	_debris.erase(id)

func _frag_arrays(rec: Dictionary, open_edges: Dictionary) -> Dictionary:
	var rp: Vector3 = rec["rest_pos"]
	var front: Array = []
	var back: Array = []
	for p in rec["data"]["poly"]:
		var pv := Vector2(float(p[0]), float(p[1]))
		front.append(rp + Vector3(pv.x, pv.y, _thick * 0.5))
		back.append(rp + Vector3(pv.x, pv.y, -_thick * 0.5))
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var np := front.size()
	for i in range(1, np - 1):
		_add_tri(v, n, uv, front[0], front[i], front[i + 1])
		_add_tri(v, n, uv, back[0], back[i + 1], back[i])
	for i in np:
		if not open_edges.has(i) and not open_edges.has(-2):
			continue
		var j := (i + 1) % np
		_add_tri(v, n, uv, front[i], front[j], back[j])
		_add_tri(v, n, uv, front[i], back[j], back[i])
	var cpts := PackedVector3Array()
	for p in front:
		cpts.append(p - rp)
	for p in back:
		cpts.append(p - rp)
	return {"verts": v, "norms": n, "uvs": uv, "cpts": cpts}

func _add_tri(v: PackedVector3Array, n: PackedVector3Array,
		uv: PackedVector2Array, a: Vector3, b: Vector3, c: Vector3) -> void:
	var nrm := (b - a).cross(c - a).normalized()
	for p in [a, b, c]:
		v.append(p)
		n.append(nrm)
		uv.append(Vector2((p.x + _width * 0.5) / _width, p.y / _height))

func _mesh(v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

func _open_edges(rec: Dictionary, structure_polys: Array) -> Dictionary:
	var poly: Array = rec["abs_poly"]
	var out: Dictionary = {}
	for i in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		var e := b - a
		if e.length() < 1e-9:
			continue
		var nrm := Vector2(e.y, -e.x).normalized()
		var cen := Vector2(float(rec["data"]["centroid"][0]), float(rec["data"]["centroid"][1]))
		if (cen - a).dot(nrm) > 0.0:
			nrm = -nrm
		var probe := (a + b) * 0.5 + nrm * 0.01
		var covered := false
		for sp in structure_polys:
			if _in_convex(sp, probe):
				covered = true
				break
		if not covered:
			out[i] = true
	return out

func _in_convex(poly: Array, p: Vector2) -> bool:
	var sign_value := 0
	for i in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		var cr := (b - a).cross(p - a)
		if absf(cr) < 1e-9:
			continue
		var s := 1 if cr > 0.0 else -1
		if sign_value == 0:
			sign_value = s
		elif s != sign_value:
			return false
	return true

func _broken_bond_count() -> int:
	var n := 0
	for b in bonds.values():
		if bool(b["broken"]):
			n += 1
	return n

func geometry_status() -> Dictionary:
	return {"geometry_revision": geometry_revision, "committed_revision": committed_revision,
		"pending": geometry_revision != committed_revision,
		"query_after_physics_frame": _query_after_frame,
		"queryable": is_inside_tree() and committed_revision > 0 and committed_revision == geometry_revision
			and Engine.get_physics_frames() >= _query_after_frame}

## 墙体破坏丰富化（玩法维度）：缺口尺寸分级——观察缝/射击孔/突入口。
## 按缺失面积占整墙比例分级，给战术选择读（小洞窥视/射击，大洞突入）。
## 阈值：>0 观察缝（peek）；>=12% 射击孔（firing）；>=35% 突入口（breach）。
func breach_level() -> String:
	var l := ledger()
	var total := float(l["wall_total"])
	if total <= 0.0:
		return "intact"
	var missing_frac := float(l["missing_area"]) / maxf(float(l["wall_total"]) * _avg_shard_area(), 0.001)
	if float(l["missing_area"]) <= 0.0:
		return "intact"
	if missing_frac >= 0.35:
		return "breach"
	if missing_frac >= 0.12:
		return "firing"
	return "peek"


func _avg_shard_area() -> float:
	var sum := 0.0
	for rec in shards.values():
		sum += float(rec["area"])
	return sum / maxf(shards.size(), 1)


func ledger() -> Dictionary:
	var counts := {"structure": 0, "detached": 0, "vanished": 0, "missing_area": 0.0,
		"wall_total": shards.size(), "bonds_total": bonds.size(),
		"bonds_broken": _broken_bond_count(), "active_fragments": _debris.size()}
	for rec in shards.values():
		counts[rec["state"]] += 1
		if rec["state"] != "structure":
			counts["missing_area"] += float(rec["area"])
	return counts
