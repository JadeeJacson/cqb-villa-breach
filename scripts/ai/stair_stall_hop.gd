extends RefCounted
## Last-resort stair recovery. Queries only: callers retain movement authority.
## No root translation, collision exception, nav target change, or door override.
const JUMP_SPEED := 5.0
const GRAVITY := ActorKit.GRAVITY   # 单一真值在 ActorKit（P4-3 S1）
var stall := 0.0
var cooldown := 0.0
var attempts := 0
var launches := 0
var active := false
var elapsed := 0.0
var direction := Vector3.ZERO
var previous := Vector3.ZERO
var anchor := Vector3.ZERO
var initialized := false

func pause() -> void:
    stall = 0.0
    active = false
    initialized = false

func step(body: CharacterBody3D, forward: Vector3, speed: float, delta: float,
        allowed: bool = true, jump_speed: float = JUMP_SPEED) -> Dictionary:
    cooldown = maxf(0.0, cooldown - delta)
    var answer := {"launch": false, "active": false, "want": Vector3.ZERO}
    if not allowed or speed < .3 or forward.length_squared() < .01:
        pause()
        return answer
    forward.y = 0.0
    forward = forward.normalized()
    if not initialized:
        previous = body.global_position
        anchor = previous if attempts == 0 else anchor
        initialized = true
    var progress := (body.global_position - previous).dot(forward)
    previous = body.global_position
    if Vector2(previous.x-anchor.x, previous.z-anchor.z).length() > 1.0:
        attempts = 0
        anchor = previous
    if active:
        elapsed += delta
        if elapsed > .8 or (elapsed > .12 and body.is_on_floor()) or direction.dot(forward) < .5:
            active = false
        else:
            answer.active = true
            answer.want = direction * clampf(speed, 2.8, 3.5)
            return answer
    if body.is_on_floor() and body.is_on_wall() and progress < speed * delta * .25:
        stall += delta
    else:
        stall = 0.0
    if stall < .55 or cooldown > 0.0 or attempts >= 2:
        return answer
    # Failed geometry probes are throttled too; never query every blocked frame.
    cooldown = 1.4
    stall = 0.0
    if not can_hop(body, forward, jump_speed):
        return answer
    attempts += 1
    launches += 1
    anchor = body.global_position if attempts == 1 else anchor
    direction = forward
    active = true
    elapsed = 0.0
    answer.launch = true
    answer.active = true
    answer.want = direction * clampf(speed, 2.8, 3.5)
    return answer

func can_hop(body: CharacterBody3D, forward: Vector3, jump_speed: float = JUMP_SPEED) -> bool:
    var capsule: CapsuleShape3D
    for child in body.get_children():
        if child is CollisionShape3D and not child.disabled and child.shape is CapsuleShape3D:
            capsule = child.shape
            break
    if capsule == null or not body.is_on_floor():
        return false
    for index in body.get_slide_collision_count():
        var collider := body.get_slide_collision(index).get_collider()
        if collider is Node and (collider.has_meta("door") or collider.has_meta("blocks_mantle")):
            return false
    var dir := Vector3(forward.x, 0, forward.z).normalized()
    if dir.length_squared() < .5:
        return false
    var feet := body.global_position
    var heights: Array[float] = []
    # Two ascending treads, not a single crate, a wall, or descending stairs.
    for distance in [capsule.radius + .08, capsule.radius + .43]:
        var p: Vector3 = feet + dir * distance
        var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * .72,
                p - Vector3.UP * .12, body.collision_mask)
        q.exclude = [body.get_rid()]
        var hit := body.get_world_3d().direct_space_state.intersect_ray(q)
        if hit.is_empty() or hit.normal.y < .75 or not hit.collider is StaticBody3D:
            return false
        if hit.collider.has_meta("door") or hit.collider.has_meta("blocks_mantle"):
            return false
        heights.append(hit.position.y - feet.y)
    if heights[0] < .06 or heights[0] > .34 or heights[1]-heights[0] < .06 or heights[1]-heights[0] > .30 or heights[1] > .60:
        return false
    # Full capsule clearance, including walls, doors, actors, and low ceilings.
    var lift := jump_speed * jump_speed / (2.0 * GRAVITY) + .04
    if body.test_move(body.global_transform, Vector3.UP * lift):
        return false
    var raised := body.global_transform
    raised.origin += Vector3.UP * lift
    # A continuous uphill run has more risers beyond the receiving tread.
    # Sweeping 1.15m at apex wrongly rejects safe uphill hops (six-riser red).
    # Check the supported receiving tread plus the full capsule radius; actual
    # move_and_slide still owns the entire flight and any later obstruction.
    if body.test_move(raised, dir * .85):
        return false
    # Both sides of the receiving tread need support (no narrow ledge hop).
    var side := dir.cross(Vector3.UP)
    for sign_value in [-1.0, 1.0]:
        var p: Vector3 = feet + dir * (capsule.radius + .43) + side * capsule.radius * .8 * sign_value
        var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * .72, p - Vector3.UP * .12, body.collision_mask)
        q.exclude = [body.get_rid()]
        var hit := body.get_world_3d().direct_space_state.intersect_ray(q)
        if hit.is_empty() or hit.normal.y < .75 or not hit.collider is StaticBody3D or absf(hit.position.y-feet.y-heights[1]) > .04:
            return false
    return true
