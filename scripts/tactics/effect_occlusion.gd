extends RefCounted
## Shared solid-cover query for tactical effects. No gameplay side effects.
## Stage E-01: deliberately not connected to production damage/flash yet.
## world=1, door=4 are EXISTING BIT VALUES, not layer numbers.
const SOLID_MASK := 1 | 4

static func sample(space: PhysicsDirectSpaceState3D, origin: Vector3,
        targets: PackedVector3Array, exclude: Array[RID] = [],
        solid_mask: int = SOLID_MASK) -> Dictionary:
    if space == null:
        return _invalid("missing_space")
    if not origin.is_finite():
        return _invalid("invalid_origin")
    if targets.is_empty():
        return _invalid("missing_targets")
    if solid_mask <= 0:
        return _invalid("invalid_mask")
    for point in targets:
        if not point.is_finite():
            return _invalid("invalid_target")
    # A source embedded in a wall must not cast its way out as a clear ray.
    var point_query := PhysicsPointQueryParameters3D.new()
    point_query.position = origin
    point_query.collision_mask = solid_mask
    point_query.exclude = exclude
    point_query.collide_with_areas = false
    point_query.collide_with_bodies = true
    if not space.intersect_point(point_query, 1).is_empty():
        return {"ok": true, "clear": 0, "total": targets.size(),
            "exposure": 0.0, "origin_blocked": true}
    var clear_count := 0
    for point in targets:
        if origin.is_equal_approx(point):
            clear_count += 1
            continue
        var query := PhysicsRayQueryParameters3D.create(origin, point, solid_mask, exclude)
        query.collide_with_areas = false
        query.collide_with_bodies = true
        query.hit_from_inside = true
        if space.intersect_ray(query).is_empty():
            clear_count += 1
    return {"ok": true, "clear": clear_count, "total": targets.size(),
        "exposure": float(clear_count) / float(targets.size()), "origin_blocked": false}

static func _invalid(reason: String) -> Dictionary:
    # Unknown is not exposed and not a successful zero-damage result.
    # Callers MUST check ok before reading exposure.
    return {"ok": false, "error": reason}
