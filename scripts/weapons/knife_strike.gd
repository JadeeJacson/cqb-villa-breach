extends RefCounted
## Single authoritative contact sample per swing. First surface blocks; never pierces.
## Five converging rays give forgiving slash width without a sphere reaching through walls.
const REACH := 1.65
const MASK := 1 | 4 | 8 | 64
const DAMAGE := [38.0, 42.0, 65.0]
var _tokens: Dictionary = {}

func resolve(space: PhysicsDirectSpaceState3D, camera_xf: Transform3D, exclude: Array[RID], stage: int, token: String) -> Dictionary:
    if stage < 1 or stage > 3 or _tokens.has(token):
        return {}
    _tokens[token] = true # A miss is consumed too. Never retry an old contact.
    if _tokens.size() > 128:
        _tokens.erase(_tokens.keys()[0])
    var origin := camera_xf.origin
    var forward := -camera_xf.basis.z.normalized()
    # The central obstruction limits the fan: side rays cannot reach around a door/wall.
    var center := _ray(space, origin, origin + forward * REACH, exclude)
    var reach := REACH
    if not center.is_empty() and _target(center.collider) == null:
        reach = minf(reach, origin.distance_to(center.position))
    var best: Dictionary = {}
    var nearest := INF
    for offset in [Vector2.ZERO, Vector2(-0.13,0), Vector2(0.13,0), Vector2(0,-0.09), Vector2(0,0.09)]:
        var end: Vector3 = origin + forward * reach + camera_xf.basis.x * offset.x + camera_xf.basis.y * offset.y
        var hit := _ray(space, origin, end, exclude)
        if hit.is_empty() or _target(hit.collider) == null:
            continue
        var distance := origin.distance_to(hit.position)
        if distance < nearest and distance <= reach + 0.001:
            nearest = distance
            best = hit
    if not best.is_empty():
        best["target"] = _target(best.collider)
        best["damage"] = DAMAGE[stage - 1]
        best["stage"] = stage
    return best

static func _target(collider: Object) -> Node:
    if not is_instance_valid(collider):
        return null
    if collider.has_meta("target"):
        return collider.get_meta("target") as Node
    # Legacy Enemy/Hostage capsules expose take_damage directly.
    return collider as Node if collider.has_method("take_damage") else null

static func _ray(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, exclude: Array[RID]) -> Dictionary:
    var query := PhysicsRayQueryParameters3D.create(a,b,MASK,exclude)
    query.collide_with_areas = true
    return space.intersect_ray(query)
