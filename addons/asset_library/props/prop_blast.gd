class_name PropBlast
extends RefCounted
## Bounded prop-only radial blast. All LOS is sampled BEFORE any prop can disappear.
static func apply(ctx: Node3D, origin: Vector3, radius: float = 6.5, damage: float = 80.0, impulse: float = 18.0, options: Dictionary = {}) -> Dictionary:
	var report := {"candidates": 0, "affected": 0, "occluded": 0, "truncated": false, "valid": false}
	if ctx == null or not ctx.is_inside_tree() or not origin.is_finite() or not is_finite(radius) or radius <= 0.0 or not is_finite(damage) or damage < 0.0 or not is_finite(impulse) or impulse < 0.0:
		return report
	report.valid = true
	var sphere := SphereShape3D.new()
	sphere.radius = minf(radius, 50.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform.origin = origin
	query.collision_mask = 1 | 4 | 16
	var exclusions: Array[RID] = []
	for rid in options.get("exclude", []):
		if rid is RID:
			exclusions.append(rid)
	query.exclude = exclusions
	var space := ctx.get_world_3d().direct_space_state
	var hits := space.intersect_shape(query, 256)
	report.truncated = hits.size() == 256
	var scope: Node = options.get("scope", null)
	var seen := {}
	var pending: Array = []
	for hit in hits:
		var prop := PropInteract.find(hit.collider)
		if prop == null or not prop is Node3D or (scope != null and prop != scope and not scope.is_ancestor_of(prop)):
			continue
		if seen.has(prop.get_instance_id()):
			continue
		seen[prop.get_instance_id()] = true
		if seen.size() > 128:
			report.truncated = true
			break
		report.candidates += 1
		var kind := String(prop.get_meta("prop_kind", ""))
		var center: Vector3 = prop.global_position + prop.global_basis * Vector3.UP * PropCatalog.size(kind).y * 0.5
		var delta := center - origin
		var distance := delta.length()
		if distance >= sphere.radius:
			continue
		var blocked := false
		if options.get("occlusion", true) and distance > 0.001:
			var ray := PhysicsRayQueryParameters3D.create(origin, center, 1 | 4)
			var ray_exclusions: Array[RID] = exclusions.duplicate()
			_exclude_tree(prop, ray_exclusions)
			ray.exclude = ray_exclusions
			ray.hit_from_inside = true
			blocked = not space.intersect_ray(ray).is_empty()
		if blocked:
			report.occluded += 1
			continue
		var falloff := 1.0 - distance / sphere.radius
		var direction := delta / distance if distance > 0.001 else Vector3.UP
		pending.append([prop, {"point": center, "normal": -direction, "damage": damage * falloff,
			"impulse": direction * minf(impulse, 100.0) * falloff, "source": "explosion", "instigator": options.get("instigator", null)}])
	for entry in pending:
		if is_instance_valid(entry[0]) and PropInteract.hit_event(entry[0], entry[1]):
			report.affected += 1
	return report

static func _exclude_tree(node: Node, rids: Array[RID]) -> void:
	if node is CollisionObject3D:
		rids.append(node.get_rid())
	for child in node.get_children():
		_exclude_tree(child, rids)
