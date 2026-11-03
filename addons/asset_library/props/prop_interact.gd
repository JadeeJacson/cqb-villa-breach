class_name PropInteract
extends RefCounted
## 游戏层与组件之间的唯一接口（鸭子类型，不依赖具体类）。
## 组件只发信号、不决定后果；伤害 / 得分 / AI 反应由游戏层监听信号实现。
## 用法：射线命中 collider 后调用 PropInteract.hit(...) / interact(...)；角色 move_and_slide 之后调用 push_from_slide(...)。

enum Tier { FIXED, PUSHABLE, BREAKABLE, OPENABLE, PICKUP }
const GROUP := &"prop"
const TIER_BY_NAME := {"fixed": Tier.FIXED, "pushable": Tier.PUSHABLE, "breakable": Tier.BREAKABLE,
	"openable": Tier.OPENABLE, "pickup": Tier.PICKUP}

## 把节点登记为摆件：入组并写入元数据，供查询与存档使用。
static func register(node: Node, tier: Tier, kind: String = "") -> void:
	node.add_to_group(GROUP)
	node.set_meta(&"prop_tier", tier)
	if not kind.is_empty():
		node.set_meta(&"prop_kind", kind)

## 从碰撞体向上找到所属摆件（碰撞体可能是摆件的子节点）。
static func find(collider: Object) -> Node:
	var n := collider as Node
	while n != null:
		if n.is_in_group(GROUP):
			return n
		n = n.get_parent()
	return null

static func tier_of(collider: Object) -> int:
	var p := find(collider)
	return p.get_meta(&"prop_tier", Tier.FIXED) if p else -1

## 玩家 / AI 按交互键。返回是否发生了交互。
static func interact(collider: Object, actor: Node = null) -> bool:
	var p := find(collider)
	return p != null and p.has_method("interact") and bool(p.interact(actor))

## 命中（子弹 / 近战 / 爆炸）。damage 是任意单位，由游戏决定量纲。
static func hit(collider: Object, point: Vector3, normal: Vector3, damage: float = 1.0) -> bool:
	var p := find(collider)
	if p != null and p.has_method("on_hit"):
		p.on_hit(point, normal, damage)
		return true
	return false

## 交互提示文字，没有则返回空串。
static func prompt(collider: Object) -> String:
	var p := find(collider)
	return String(p.prompt()) if p != null and p.has_method("prompt") else ""

## 角色走过去推开轻物件：在 move_and_slide() 之后调用，pre_velocity 是调用 move_and_slide 之前的速度。
static func push_from_slide(body: CharacterBody3D, pre_velocity: Vector3, strength: float = 1.0) -> int:
	var pushed := 0
	var seen := {}
	for i in body.get_slide_collision_count():
		var c := body.get_slide_collision(i)
		pushed += _push_contact(c.get_collider(), c.get_position(), c.get_normal(), pre_velocity, strength, seen)
	# Low furniture can block a capsule during floor recovery without appearing in
	# get_slide_collision(). A short, real capsule sweep recovers that contact.
	# No overlap sphere, distant ray, or scripted positional displacement is used.
	var horizontal := Vector3(pre_velocity.x, 0.0, pre_velocity.z)
	if horizontal.length_squared() > 0.01:
		var probe := KinematicCollision3D.new()
		if body.test_move(body.global_transform, horizontal.normalized() * 0.04, probe, body.safe_margin, false, 8):
			for i in probe.get_collision_count():
				pushed += _push_contact(probe.get_collider(i), probe.get_position(i), probe.get_normal(i), pre_velocity, strength, seen)
	return pushed

static func _push_contact(collider: Object, point: Vector3, normal: Vector3, pre_velocity: Vector3, strength: float, seen: Dictionary) -> int:
	var p := find(collider)
	if p == null or not p.has_method("push_at") or seen.has(p.get_instance_id()): return 0
	var dir := -normal
	dir.y = 0.0
	if dir.length_squared() < 0.0001: return 0
	dir = dir.normalized()
	var speed := pre_velocity.dot(dir)
	if speed <= 0.1: return 0
	seen[p.get_instance_id()] = true
	p.push_at(point, dir * speed * strength)
	return 1

## Structured hit adapter. Character damage, stats and penetration remain game-owned.
static func hit_event(collider: Object, event: Dictionary) -> bool:
	var p := find(collider)
	if p == null:
		return false
	var point: Vector3 = event.get("point", Vector3.ZERO)
	var normal: Vector3 = event.get("normal", Vector3.UP)
	var impulse: Vector3 = event.get("impulse", Vector3.ZERO)
	var damage := float(event.get("damage", 0.0))
	if not point.is_finite() or not normal.is_finite() or not impulse.is_finite() or not is_finite(damage) or damage < 0.0:
		return false
	if p.has_method("receive_hit"):
		return bool(p.receive_hit(event))
	# Legacy bodies retain old damage/impulse units.
	return hit(p, point, normal, damage)
