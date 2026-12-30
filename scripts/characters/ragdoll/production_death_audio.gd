extends Node
## Production-only contact mixer. No impulses, damage, AI noise, RNG or pose writes.
## Owned by DeathAftermath, so registry retirement frees the observer as one kit.
signal contact_cue(cue: Dictionary)
const PARTS := ["pelvis", "chest", "head", "forearm_L", "forearm_R", "shin_L", "shin_R"]
const MAX_EVENTS := 12
const PART_COOLDOWN := .35
const GLOBAL_COOLDOWN := .12
var rag: Node
var weapon: RigidBody3D
var bound := false
var age := 0.0
var next_cue := 0.0
var cooldown: Dictionary = {}
var touching: Dictionary = {}
var previous_speed: Dictionary = {}
var events: Array[Dictionary] = []
static func choose(part: String, speed: float, at: Vector3) -> Dictionary:
    if part not in PARTS and part != "weapon": return {}
    if not is_finite(speed) or speed < .8 or not at.is_finite(): return {}
    var amount := clampf((speed - .8) / 7.2, 0.0, 1.0)
    return {"part": part, "speed": minf(speed, 12.0), "position": at,
        "key": "impact_metal" if part == "weapon" else "impact_soft",
        "volume_db": lerpf(-26.0, -14.0, amount) if part == "weapon" else lerpf(-24.0, -10.0, amount),
        "pitch": lerpf(1.08, .88, amount), "max_distance": 18.0}
func bind(controller: Node, dropped: RigidBody3D = null) -> String:
    if bound: return "already_bound"
    if not is_instance_valid(controller) or controller.get("state") != "simulating": return "ragdoll_not_simulating"
    rag = controller; weapon = dropped; bound = true
    process_physics_priority = 30
    for part in PARTS:
        var body: PhysicalBone3D = rag.bodies[part]
        PhysicsServer3D.body_set_max_contacts_reported(body.get_rid(), 8)
        previous_speed[part] = body.linear_velocity.length()
    if is_instance_valid(weapon):
        weapon.max_contacts_reported = maxi(weapon.max_contacts_reported, 8)
        previous_speed["weapon"] = weapon.linear_velocity.length()
    return ""
func observe(part: String, speed: float, at: Vector3) -> bool:
    var cue := choose(part, speed, at)
    if cue.is_empty() or events.size() >= MAX_EVENTS or age < next_cue or age < float(cooldown.get(part, -1.0)): return false
    cooldown[part] = age + PART_COOLDOWN; next_cue = age + GLOBAL_COOLDOWN
    cue["time"] = age; events.append(cue.duplicate(true))
    # Existing bounded-volume positional assets; no SoundBus gameplay stimulus.
    AudioManager.play_3d(cue.key, cue.position, cue.volume_db, cue.pitch, cue.max_distance)
    contact_cue.emit(cue.duplicate(true))
    return true
func sample_body(part: String, body: PhysicsBody3D) -> void:
    var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
    if state == null: return
    var speed := state.linear_velocity.length()
    var was_speed := float(previous_speed.get(part, speed))
    previous_speed[part] = speed
    var contact := false
    var point := Vector3.ZERO
    for i in state.get_contact_count():
        var collider: RID = state.get_contact_collider(i)
        # Real solver contacts only. Ignore private corpse self-collision layer.
        if collider.is_valid() and (PhysicsServer3D.body_get_collision_layer(collider) & 5) != 0:
            contact = true; point = state.get_contact_collider_position(i); break
    if contact and not bool(touching.get(part, false)):
        observe(part, maxf(speed, was_speed), point)
    touching[part] = contact
func _physics_process(dt: float) -> void:
    if not bound or not is_finite(dt) or dt <= 0: return
    age += dt
    if is_instance_valid(rag) and rag.state == "simulating":
        for part in PARTS: sample_body(part, rag.bodies[part])
    if is_instance_valid(weapon) and not weapon.freeze: sample_body("weapon", weapon)
    # Hard lifetime bounds observation cost, even if a prop falls out of a map.
    var body_done: bool = not is_instance_valid(rag) or rag.state != "simulating"
    var weapon_done := not is_instance_valid(weapon) or weapon.freeze or weapon.sleeping
    if age >= 10.0 or (body_done and weapon_done): set_physics_process(false)
