extends RefCounted
## Test-side navigation contracts; not an AI controller and not a geometry acceptance oracle.
## A complete endpoint path is evidence of navigation connectivity, not proof a character fits.

static func _valid_input(from: Vector3, to: Vector3, tolerance: float) -> bool:
    return from.is_finite() and to.is_finite() and is_finite(tolerance) and tolerance >= 0.0

static func inspect_path(path: PackedVector3Array, from: Vector3, to: Vector3, tolerance: float) -> Dictionary:
    if not _valid_input(from, to, tolerance):
        return {"status": "invalid_input", "points": path.size()}
    if path.is_empty():
        return {"status": "no_path", "points": 0}
    for point in path:
        if not point.is_finite():
            return {"status": "invalid_path", "points": path.size()}
    var start_gap := path[0].distance_to(from)
    var end_gap := path[path.size() - 1].distance_to(to)
    return {
        "status": "reachable" if start_gap <= tolerance and end_gap <= tolerance else "partial",
        "points": path.size(), "start_gap": start_gap, "end_gap": end_gap,
    }

static func route(map: RID, from: Vector3, to: Vector3, tolerance: float) -> Dictionary:
    if not _valid_input(from, to, tolerance):
        return {"status": "invalid_input", "queried": false}
    if not map.is_valid() or not NavigationServer3D.map_is_active(map) \
            or NavigationServer3D.map_get_iteration_id(map) == 0 \
            or NavigationServer3D.map_get_regions(map).is_empty():
        return {"status": "not_ready", "queried": false}
    var start_snap := NavigationServer3D.map_get_closest_point(map, from)
    var end_snap := NavigationServer3D.map_get_closest_point(map, to)
    var start_gap := start_snap.distance_to(from)
    var end_gap := end_snap.distance_to(to)
    if start_gap > tolerance or end_gap > tolerance:
        return {"status": "off_mesh", "queried": false, "start_snap_gap": start_gap, "end_snap_gap": end_gap}
    var path := NavigationServer3D.map_get_path(map, from, to, false)
    var result := inspect_path(path, from, to, tolerance)
    result["queried"] = true
    result["start_snap_gap"] = start_gap
    result["end_snap_gap"] = end_gap
    return result

## A nonempty resource or map iteration alone is insufficient: the server must own a point
## from THIS mesh. This also detects pending asynchronous region iterations in hand-made fixtures.
static func wait_for_region(region: NavigationRegion3D, budget_ms: int = 40000) -> Dictionary:
    if not is_instance_valid(region) or not region.is_inside_tree() or budget_ms <= 0:
        return {"ready": false, "reason": "invalid_region_or_budget"}
    if region.navigation_mesh == null or not region.enabled:
        return {"ready": false, "reason": "missing_mesh_or_disabled"}
    var started := Time.get_ticks_msec()
    var phase := "bake"
    while is_instance_valid(region) and region.is_inside_tree():
        if Time.get_ticks_msec() - started >= budget_ms:
            return {"ready": false, "reason": "timeout_" + phase, "elapsed_ms": Time.get_ticks_msec() - started}
        var mesh := region.navigation_mesh
        if mesh == null or not region.enabled:
            return {"ready": false, "reason": "mesh_removed_or_disabled"}
        if not region.is_baking() and mesh.get_polygon_count() > 0:
            phase = "map_sync"
            var map := region.get_navigation_map()
            if not map.is_valid() or not NavigationServer3D.map_is_active(map):
                return {"ready": false, "reason": "inactive_map"}
            var polygon := mesh.get_polygon(0)
            var vertices := mesh.get_vertices()
            if polygon.size() < 3:
                return {"ready": false, "reason": "invalid_sample_polygon"}
            var sample := Vector3.ZERO
            for index in polygon:
                if index < 0 or index >= vertices.size():
                    return {"ready": false, "reason": "invalid_vertex_index"}
                sample += vertices[index]
            sample = region.global_transform * (sample / float(polygon.size()))
            if not sample.is_finite():
                return {"ready": false, "reason": "invalid_sample_point"}
            NavigationServer3D.map_force_update(map)
            if NavigationServer3D.map_get_iteration_id(map) > 0 \
                    and NavigationServer3D.map_get_closest_point_owner(map, sample) == region.get_rid() \
                    and NavigationServer3D.map_get_closest_point(map, sample).distance_to(sample) <= 0.05:
                return {"ready": true, "reason": "queryable", "polygons": mesh.get_polygon_count(),
                    "elapsed_ms": Time.get_ticks_msec() - started}
        await region.get_tree().physics_frame
    return {"ready": false, "reason": "region_removed"}
