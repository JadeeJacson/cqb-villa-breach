class_name PropReactiveBody
extends RigidBody3D
## Opt-in composed rigid body. Legacy PropPush/Breakable/Pickup remain unchanged.
signal feedback(event: Dictionary)
signal damaged(event: Dictionary)
signal broken(event: Dictionary)
signal picked_up(prop: Node, actor: Node)
var kind := ""
var profile: Dictionary = {}
var hp := 1.0
var terminal := false
var pickup_guard := Callable()
var _speed_before := 0.0
var _previous_speed := 0.0
var _last_impact := -1000

func configure(id: String, p: Dictionary) -> void:
	kind = id
	profile = p.duplicate(true)
	hp = float(p.hp)
	mass = float(p.mass)
	collision_layer = 1 | (16 if p.pickup else 0)
	collision_mask = 1 | 4 | 16
	linear_damp = 0.5
	angular_damp = 1.5
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	axis_lock_angular_x = bool(p.upright)
	axis_lock_angular_z = bool(p.upright)
	var mat := PhysicsMaterial.new()
	mat.friction = clampf(float(PropCatalog.spec(id).get("friction", 0.55)),0.0,1.0)
	mat.bounce = 0.05
	physics_material_override = mat
	PropInteract.register(self, PropInteract.TIER_BY_NAME.get(PropCatalog.tier(id), 0), id)
	add_to_group("asset_reactive")

func _ready() -> void:
	body_entered.connect(_on_contact)

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	_previous_speed = _speed_before
	_speed_before = state.linear_velocity.length()
	state.linear_velocity = state.linear_velocity.limit_length(float(profile.max_speed))
	state.angular_velocity = state.angular_velocity.limit_length(float(profile.max_spin))

func push_at(point: Vector3, velocity: Vector3) -> void:
	if profile.push:
		receive_hit({"point": point, "damage": 0.0, "impulse": velocity * mass * 0.8, "source": "push"})

func on_hit(point: Vector3, normal: Vector3, damage: float = 1.0) -> void:
	receive_hit({"point": point, "damage": damage, "impulse": -normal * maxf(damage, 0.0) * 0.05, "source": "hit"})

func receive_hit(event: Dictionary) -> bool:
	if terminal or not is_inside_tree():
		return false
	var damage := float(event.get("damage", 0.0))
	var point: Vector3 = event.get("point", global_position)
	var impulse: Vector3 = event.get("impulse", Vector3.ZERO)
	if not is_finite(damage) or damage < 0.0 or not point.is_finite() or not impulse.is_finite():
		return false
	var e := event.duplicate()
	e["kind"] = kind
	e["material"] = profile.material
	e["point"] = point
	if impulse.length_squared() > 0.0:
		sleeping = false
		apply_impulse(impulse.limit_length(float(profile.max_impulse)), point - global_position)
	if profile.breakable and damage > 0.0:
		hp = maxf(0.0, hp - damage)
		damaged.emit(e)
	if profile.breakable and hp <= 0.0:
		terminal = true
		e["effect"] = "break"
		broken.emit(e)
		feedback.emit(e)
		PropDust.burst(self, global_position + Vector3.UP * PropCatalog.size(kind).y * 0.5)
		queue_free()
	else:
		e["effect"] = "hit"
		feedback.emit(e)
	return true

func _on_contact(_body: Node) -> void:
	var now := Time.get_ticks_msec()
	var contact_speed := maxf(_speed_before, _previous_speed)
	if terminal or now - _last_impact < 200 or contact_speed < float(profile.impact_threshold):
		return
	_last_impact = now
	# Defer damage/freeing until physics query flushing has completed.
	receive_hit.call_deferred({"point": global_position, "damage": (contact_speed - float(profile.impact_threshold)) * float(profile.impact_damage_scale), "source": "collision"})

func interact(actor: Node = null) -> bool:
	if terminal or not profile.pickup:
		return false
	# Game inventory/evidence acceptance is external. Rejecting must not delete the prop.
	if pickup_guard.is_valid() and not bool(pickup_guard.call(self, actor)):
		return false
	terminal = true
	picked_up.emit(self, actor)
	queue_free()
	return true

func prompt() -> String:
	return "拾取 " + kind if profile.pickup and not terminal else ""

func snapshot() -> Dictionary:
	return {"kind": kind, "position": [position.x, position.y, position.z],
		"rotation": [rotation.x, rotation.y, rotation.z], "hp": hp,
		"linear_velocity": [linear_velocity.x, linear_velocity.y, linear_velocity.z],
		"angular_velocity": [angular_velocity.x, angular_velocity.y, angular_velocity.z], "sleeping": sleeping}

func restore(state: Dictionary) -> bool:
	if terminal or state.get("kind", "") != kind:
		return false
	var values := {}
	for key in ["position", "rotation", "linear_velocity", "angular_velocity"]:
		var v: Variant = state.get(key, [])
		if not v is Array or v.size() != 3:
			return false
		var vec := Vector3(float(v[0]), float(v[1]), float(v[2]))
		if not vec.is_finite():
			return false
		values[key] = vec
	var health := float(state.get("hp", profile.hp))
	if not is_finite(health) or health <= 0.0:
		return false
	position = values.position
	rotation = values.rotation
	linear_velocity = values.linear_velocity.limit_length(float(profile.max_speed))
	angular_velocity = values.angular_velocity.limit_length(float(profile.max_spin))
	hp = clampf(health, 0.1, float(profile.hp))
	sleeping = bool(state.get("sleeping", false))
	return true
