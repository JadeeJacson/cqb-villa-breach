class_name PropPush
extends RigidBody3D
## 可推的轻物件（椅子、垃圾桶、纸箱）。默认直立锁定不会倒，睡眠省性能。
## 角色通过 PropInteract.push_from_slide 推它；被击中会受冲量。只发信号。

signal pushed(prop: PropPush, speed: float)
signal hit_by(prop: PropPush, point: Vector3, damage: float)
signal impact(prop: PropPush, position: Vector3, loudness: float)  # 撞墙 / 落地的声响，供 AI 听觉使用

@export var kind := ""
@export var upright := true
@export var push_cooldown := 0.25
@export var impact_min_speed := 1.2
@export var hit_impulse_scale := 0.05
var _last_push := -10.0
var _last_impact := -10.0

func _init() -> void:
	collision_layer = PropLayers.STATIC
	collision_mask = PropLayers.PUSH_MASK
	can_sleep = true
	linear_damp = 1.5
	angular_damp = 4.0
	contact_monitor = true
	max_contacts_reported = 2
	var pm := PhysicsMaterial.new()  # 带脚轮 / 光滑底：摩擦小，推得动、停得住
	pm.friction = 0.4
	pm.bounce = 0.0
	physics_material_override = pm

func _ready() -> void:
	PropInteract.register(self, PropInteract.Tier.PUSHABLE, kind)
	if upright:
		axis_lock_angular_x = true
		axis_lock_angular_z = true
	body_entered.connect(_on_body_entered)

func push_at(point: Vector3, velocity: Vector3) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	apply_impulse(velocity * mass * 0.8, point - global_position)
	if now - _last_push >= push_cooldown:
		_last_push = now
		pushed.emit(self, velocity.length())

func on_hit(point: Vector3, normal: Vector3, damage: float) -> void:
	apply_impulse(-normal * damage * hit_impulse_scale * maxf(mass, 1.0), point - global_position)
	hit_by.emit(self, point, damage)

func prompt() -> String:
	return ""

func _on_body_entered(_body: Node) -> void:
	var speed := linear_velocity.length()
	var now := Time.get_ticks_msec() / 1000.0
	if speed >= impact_min_speed and now - _last_impact > 0.2:
		_last_impact = now
		impact.emit(self, global_position, clampf(speed / 4.0, 0.1, 1.0))
