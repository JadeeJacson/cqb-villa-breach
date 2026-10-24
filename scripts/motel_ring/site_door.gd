class_name MotelRingSiteDoor
extends Node3D
## 状态驱动的门（不用 RigidBody / HingeJoint / Tween，吸取 CQB 教训）：
## Preview adapter: sample the proposed leaf transform against static/actor/door layers before rotating.
## Incremental overlap guard, not a continuous swept-volume or production-door acceptance.
## 只发信号，开门逻辑（钥匙、破门、AI 开门）由游戏层决定。

signal state_changed(door: MotelRingSiteDoor, open: bool)
signal denied(door: MotelRingSiteDoor, actor: Node)  # 锁着时有人想开

## 与摆件库的交互约定（asset-library 的 PropInteract，鸭子类型）：入组 "prop"、写 prop_tier 元数据（3 = OPENABLE），
## 并提供 interact(actor) / prompt()。这样玩家用同一套 PropInteract.interact 就能开门，门不依赖摆件库的任何类。
const PROP_GROUP := &"prop"
const TIER_OPENABLE := 3

@export var open_degrees := 95.0
@export var speed_deg := 240.0
@export var locked := false
var door_id := ""
var is_open := false
var _angle := 0.0
var _swing_sign := 1.0
var _leaf: AnimatableBody3D

static func from_spec(d: Dictionary, mat: Material = null) -> MotelRingSiteDoor:
	var door := MotelRingSiteDoor.new()
	door.name = d.id
	door.door_id = d.id
	door.locked = d.get("locked", false)
	door.open_degrees = d.get("open_degrees", 95.0)
	door.position = Vector3(d.hinge[0], d.hinge[1], d.hinge[2])
	# 关闭时门板沿 +X 从铰链伸出；先把本地 +X 转到"铰链→门洞另一端"的方向
	var along := Vector3(d.along, 0, 0) if d.axis == "z" else Vector3(0, 0, d.along)
	door.rotation.y = atan2(-along.z, along.x)
	# 开门方向：门板自由端朝 swing_side 那一侧转
	var normal := Vector3(0, 0, d.swing_side) if d.axis == "z" else Vector3(d.swing_side, 0, 0)
	door.position += normal * 0.125  # .2m wall half-depth + leaf/pivot clearance
	door._swing_sign = signf(along.cross(normal).y) if along.cross(normal).y != 0 else 1.0
	door._build_leaf(d.width, d.height, d.thickness, mat)
	return door

func _build_leaf(w: float, h: float, t: float, mat: Material) -> void:
	_leaf = AnimatableBody3D.new()
	_leaf.name = "Leaf"
	_leaf.collision_layer = 4
	_leaf.collision_mask = 0
	_leaf.sync_to_physics = true
	add_child(_leaf)
	var size := Vector3(w - 0.01, h - 0.01, t)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = mat
	mesh.position = Vector3(w * 0.5, h * 0.5, 0)
	_leaf.add_child(mesh)
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	shape.shape = bs
	shape.position = mesh.position
	_leaf.add_child(shape)

func _ready() -> void:
	add_to_group(PROP_GROUP)
	set_meta(&"prop_tier", TIER_OPENABLE)
	set_meta(&"prop_kind", "door")

func interact(actor: Node = null) -> bool:
	if locked and not is_open:
		denied.emit(self, actor)
		return false
	return toggle()

func prompt() -> String:
	if locked and not is_open:
		return "门锁着"
	return "关门" if is_open else "开门"

func toggle() -> bool:
	return set_open(not is_open)

func set_open(open: bool) -> bool:
	if locked and open:
		return false
	if open != is_open:
		is_open = open
		state_changed.emit(self, open)
	return true

func _physics_process(delta: float) -> void:
	var target := open_degrees if is_open else 0.0
	if is_equal_approx(_angle, target):
		return
	var next_angle := move_toward(_angle, target, speed_deg * delta)
	# Sub-step <= 1 degree so a slow physics frame cannot rotate through a person.
	var subdivisions := maxi(1,ceili(abs(next_angle-_angle)))
	for index in subdivisions:
		var sample := lerpf(_angle,next_angle,float(index+1)/subdivisions)
		if not _can_occupy(sample):return
	_angle = next_angle
	_leaf.rotation.y = deg_to_rad(_angle) * _swing_sign

func _can_occupy(degrees: float) -> bool:
	var collider := _leaf.get_child(1) as CollisionShape3D
	var next_transform := global_transform * Transform3D(Basis(Vector3.UP,deg_to_rad(degrees)*_swing_sign),Vector3.ZERO) * collider.transform
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = collider.shape
	query.transform = next_transform
	query.collision_mask = 1|2|4
	query.exclude = [_leaf.get_rid()]
	query.margin = 0.001
	return get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()
