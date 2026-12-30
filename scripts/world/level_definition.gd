extends RefCounted
## Versioned spatial authoring contract. Graph connectivity is NOT physical reachability.
## Points are LOCAL FOOT positions; labels are presentation, stable IDs are identity.
## Ambiguous room boundaries are explicit, never silently resolved by array order.

const ROLES := ["entry", "exit", "player_start", "buddy_start", "hold", "patrol", "cover", "objective", "observation", "interaction"]
const KINDS := ["door", "opening", "stairs"]
const FOOT_TOLERANCE := 0.2
const EPS := 0.0001

var data: Dictionary
var floors: Dictionary = {}
var rooms: Dictionary = {}
var portals: Dictionary = {}
var anchors: Dictionary = {}

static func read(path: String) -> Dictionary:
    if not FileAccess.file_exists(path):
        return {"ok": false, "errors": ["missing_file: " + path]}
    var parser := JSON.new()
    var error := parser.parse(FileAccess.get_file_as_string(path))
    if error != OK:
        return {"ok": false, "errors": ["invalid_json: line %d %s" % [parser.get_error_line(), parser.get_error_message()]]}
    return parse(parser.data)

static func parse(source: Variant) -> Dictionary:
    var errors: Array[String] = []
    if not source is Dictionary:
        return {"ok": false, "errors": ["root_not_object"]}
    var def := new()
    def.data = source.duplicate(true)
    def._validate(errors)
    if not errors.is_empty():
        return {"ok": false, "errors": errors}
    return {"ok": true, "definition": def, "errors": errors}

static func _number(v: Variant) -> bool:
    return (v is float or v is int) and is_finite(float(v))

static func _vec(v: Variant, n: int) -> bool:
    if not v is Array or v.size() != n:
        return false
    for item in v:
        if not _number(item):
            return false
    return true

static func vec3(value: Array) -> Vector3:
    return Vector3(float(value[0]), float(value[1]), float(value[2]))

static func _id(value: Variant) -> bool:
    if not value is String or value.is_empty():
        return false
    var pattern := RegEx.new()
    pattern.compile("^[a-z0-9][a-z0-9_.-]*$")
    return pattern.search(value) != null

func _index(key: String, target: Dictionary, errors: Array[String]) -> void:
    var values: Variant = data.get(key)
    if not values is Array or values.is_empty():
        errors.append(key + ": missing_or_empty_array")
        return
    for i in values.size():
        var row: Variant = values[i]
        if not row is Dictionary or not _id(row.get("id")):
            errors.append("%s[%d]: invalid_id_or_row" % [key, i])
            continue
        var ident: String = row["id"]
        if target.has(ident):
            errors.append(key + ": duplicate_id " + ident)
            continue
        target[ident] = row

func _validate(errors: Array[String]) -> void:
    if not _number(data.get("version")) or float(data.get("version", 0)) != 1.0:
        errors.append("unsupported_version")
    if not _id(data.get("map_key")):
        errors.append("invalid_map_key")
    if data.get("status") not in ["blueprint", "technical_sample", "production"]:
        errors.append("invalid_status")
    var coords: Variant = data.get("coordinate_system")
    if not coords is Dictionary or coords.get("unit") != "metre" or coords.get("up") != "Y" or coords.get("north") != "-Z":
        errors.append("coordinate_system: expected_metre_Y_up_minus_Z_north")
    var profile: Variant = data.get("profile")
    if not profile is Dictionary:
        errors.append("missing_profile")
    else:
        for field in ["radius", "height", "nav_radius", "nav_height", "cell_size", "cell_height", "max_climb", "max_slope"]:
            if not _number(profile.get(field)) or float(profile.get(field, -1)) < 0.0:
                errors.append("profile: invalid_" + field)
        if errors.is_empty():
            if profile.radius <= 0 or profile.height < 2.0 * profile.radius:
                errors.append("profile: invalid_capsule")
            if profile.cell_size <= 0 or profile.cell_height <= 0 or profile.max_slope <= 0 or profile.max_slope >= 90:
                errors.append("profile: invalid_voxel_or_slope")
            if profile.nav_radius < profile.radius or profile.nav_height < profile.height:
                errors.append("profile: navigation_smaller_than_actor")
    _index("floors", floors, errors)
    _index("rooms", rooms, errors)
    _index("portals", portals, errors)
    _index("anchors", anchors, errors)
    for ident in floors:
        if not _number(floors[ident].get("elevation")):
            errors.append("floor: invalid_elevation " + ident)
    if errors.is_empty():
        var floor_ids: Array = floors.keys()
        for i in floor_ids.size():
            for j in range(i + 1, floor_ids.size()):
                if absf(float(floors[floor_ids[i]].elevation) - float(floors[floor_ids[j]].elevation)) <= FOOT_TOLERANCE * 2.0:
                    errors.append("floor: ambiguous_elevations %s/%s" % [floor_ids[i], floor_ids[j]])
    for ident in rooms:
        var r: Dictionary = rooms[ident]
        if not floors.has(r.get("floor")):
            errors.append("room: unknown_floor " + ident)
        if not _vec(r.get("bounds"), 4):
            errors.append("room: invalid_bounds " + ident)
        elif r.bounds[0] >= r.bounds[1] or r.bounds[2] >= r.bounds[3]:
            errors.append("room: empty_bounds " + ident)
        if not r.get("label") is String or r.get("label", "").is_empty() or not r.get("purpose") is String or r.get("purpose", "").is_empty():
            errors.append("room: missing_label_or_purpose " + ident)
    # Stop before spatial arithmetic if structural types/references are invalid.
    if not errors.is_empty():
        return
    var room_ids: Array = rooms.keys()
    for i in room_ids.size():
        for j in range(i + 1, room_ids.size()):
            var a: Dictionary = rooms[room_ids[i]]
            var b: Dictionary = rooms[room_ids[j]]
            if a.floor != b.floor:
                continue
            if minf(a.bounds[1], b.bounds[1]) - maxf(a.bounds[0], b.bounds[0]) > EPS \
                    and minf(a.bounds[3], b.bounds[3]) - maxf(a.bounds[2], b.bounds[2]) > EPS:
                errors.append("room: overlapping_bounds %s/%s" % [a.id, b.id])
    for ident in portals:
        var p: Dictionary = portals[ident]
        if p.get("kind") not in KINDS or not p.get("bidirectional") is bool:
            errors.append("portal: invalid_kind_or_direction " + ident)
        if not rooms.has(p.get("from")) or not rooms.has(p.get("to")) or p.get("from") == p.get("to"):
            errors.append("portal: invalid_rooms " + ident)
        if not _vec(p.get("start"), 3) or not _vec(p.get("end"), 3):
            errors.append("portal: invalid_endpoints " + ident)
        if not _number(p.get("width")) or not _number(p.get("height")):
            errors.append("portal: invalid_dimensions " + ident)
        elif p.width <= 2.0 * data.profile.radius or p.height < data.profile.height:
            errors.append("portal: actor_cannot_fit_dimensions " + ident)
        if p.has("volume"):
            var volume: Variant = p.volume
            if not volume is Dictionary or not _vec(volume.get("min"), 3) or not _vec(volume.get("max"), 3):
                errors.append("portal: invalid_volume " + ident)
            elif vec3(volume.min).x >= vec3(volume.max).x or vec3(volume.min).y >= vec3(volume.max).y or vec3(volume.min).z >= vec3(volume.max).z:
                errors.append("portal: empty_volume " + ident)
    if not errors.is_empty():
        return
    for ident in portals:
        var p: Dictionary = portals[ident]
        if not _inside_room(vec3(p.start), rooms[p.from]) or not _inside_room(vec3(p.end), rooms[p.to]):
            errors.append("portal: endpoints_outside_declared_rooms " + ident)
        if vec3(p.start).distance_to(vec3(p.end)) <= EPS:
            errors.append("portal: coincident_endpoints " + ident)
        var same_floor: bool = rooms[p.from].floor == rooms[p.to].floor
        if (p.kind == "stairs" and same_floor) or (p.kind != "stairs" and not same_floor):
            errors.append("portal: inconsistent_floor_transition " + ident)
    for ident in anchors:
        var a: Dictionary = anchors[ident]
        if not rooms.has(a.get("room")) or not _vec(a.get("position"), 3):
            errors.append("anchor: invalid_room_or_position " + ident)
            continue
        if not _inside_room(vec3(a.position), rooms[a.room]):
            errors.append("anchor: outside_room " + ident)
        if a.get("role") not in ROLES:
            errors.append("anchor: invalid_role " + ident)
        if not _vec(a.get("facing"), 3):
            errors.append("anchor: invalid_facing " + ident)
        elif absf(vec3(a.facing).y) > EPS or absf(vec3(a.facing).length() - 1.0) > 0.001:
            errors.append("anchor: facing_not_horizontal_unit " + ident)
        if not a.get("purpose") is String or a.get("purpose", "").is_empty():
            errors.append("anchor: missing_purpose " + ident)
    var routes: Variant = data.get("routes")
    if not routes is Array or routes.is_empty():
        errors.append("routes: missing_or_empty_array")
        return
    var route_ids := {}
    for row in routes:
        if not row is Dictionary or not _id(row.get("id")):
            errors.append("route: invalid_row_or_id")
            continue
        if route_ids.has(row.id):
            errors.append("route: duplicate_id " + row.id)
        route_ids[row.id] = true
        if not anchors.has(row.get("from")) or not anchors.has(row.get("to")):
            errors.append("route: unknown_anchor " + row.id)
            continue
        if room_path(anchors[row.from].room, anchors[row.to].room).is_empty():
            errors.append("route: disconnected_graph " + row.id)

func _inside_room(feet: Vector3, r: Dictionary) -> bool:
    var b: Array = r.bounds
    return absf(feet.y - float(floors[r.floor].elevation)) <= FOOT_TOLERANCE \
        and feet.x >= float(b[0]) - EPS and feet.x <= float(b[1]) + EPS \
        and feet.z >= float(b[2]) - EPS and feet.z <= float(b[3]) + EPS

func locate(feet: Vector3) -> Dictionary:
    if not feet.is_finite():
        return {"status": "invalid_input", "room_id": ""}
    var candidates: Array[String] = []
    for ident in rooms:
        if _inside_room(feet, rooms[ident]):
            candidates.append(ident)
    if candidates.size() == 1:
        return {"status": "room", "room_id": candidates[0]}
    if candidates.size() > 1:
        candidates.sort()
        return {"status": "ambiguous", "room_id": "", "candidates": candidates}
    var connectors: Array[String] = []
    for ident in portals:
        var p: Dictionary = portals[ident]
        if p.kind != "stairs" or not p.has("volume"):
            continue
        var lower := vec3(p.volume.min)
        var upper := vec3(p.volume.max)
        if AABB(lower, upper - lower).has_point(feet):
            connectors.append(ident)
    if connectors.size() == 1:
        return {"status": "connector", "room_id": "", "portal_id": connectors[0]}
    if connectors.size() > 1:
        connectors.sort()
        return {"status": "ambiguous", "room_id": "", "portal_ids": connectors}
    return {"status": "outside", "room_id": ""}

func room_path(origin: String, goal: String, blocked_portals: Array = []) -> Array[String]:
    if not rooms.has(origin) or not rooms.has(goal):
        return []
    var queue: Array[String] = [origin]
    var parent := {origin: ""}
    var portal_ids: Array = portals.keys()
    portal_ids.sort()
    while not queue.is_empty():
        var current: String = queue.pop_front()
        if current == goal:
            var result: Array[String] = []
            while not current.is_empty():
                result.push_front(current)
                current = parent[current]
            return result
        for ident in portal_ids:
            if ident in blocked_portals:
                continue
            var p: Dictionary = portals[ident]
            var neighbor := ""
            if p.get("from") == current:
                neighbor = p.get("to", "")
            elif p.get("bidirectional", false) and p.get("to") == current:
                neighbor = p.get("from", "")
            if not neighbor.is_empty() and rooms.has(neighbor) and not parent.has(neighbor):
                parent[neighbor] = current
                queue.append(neighbor)
    return []
