class_name PropDust
extends RefCounted
## 省性能的"碎成雾"：整个场景共用一小池 CPUParticles3D（默认 8 个），轮流复用；
## 每次爆发只是改位置 / 颜色并 restart，不创建节点、不产生碎片刚体。

const POOL_SIZE := 8
const AMOUNT := 16
const LIFETIME := 1.1

static var _pool_root: Node
static var _pool: Array[CPUParticles3D] = []
static var _next := 0
static var _mesh: QuadMesh
static var _material: StandardMaterial3D
static var bursts := 0  # 统计用（测试 / 性能面板）

static func burst(ctx: Node, pos: Vector3, color: Color = Color(0.85, 0.82, 0.76), radius: float = 0.2, strength: float = 1.0) -> void:
	if ctx == null or not ctx.is_inside_tree():
		return
	_ensure_pool(ctx)
	var p := _pool[_next]
	_next = (_next + 1) % POOL_SIZE
	p.global_position = pos
	p.color = Color(color.r, color.g, color.b, 0.55 * clampf(strength, 0.2, 1.5))
	p.emission_sphere_radius = maxf(radius, 0.02)
	p.restart()
	p.emitting = true
	bursts += 1

static func _ensure_pool(ctx: Node) -> void:
	if is_instance_valid(_pool_root) and _pool_root.is_inside_tree():
		return
	_pool.clear()
	_next = 0
	_pool_root = Node3D.new()
	_pool_root.name = "PropDustPool"
	var tree := ctx.get_tree()
	var host: Node = tree.current_scene if tree.current_scene != null else tree.root
	host.add_child(_pool_root)
	if _mesh == null:
		_mesh = QuadMesh.new()
		_mesh.size = Vector2(0.4, 0.4)
		var grad := Gradient.new()
		grad.set_color(0, Color(1, 1, 1, 1))
		grad.set_color(1, Color(1, 1, 1, 0))
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 64
		tex.height = 64
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.vertex_color_use_as_albedo = true
		_material.albedo_texture = tex
		_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_material.billboard_keep_scale = true
		_material.disable_receive_shadows = true
		_mesh.material = _material
	for i in POOL_SIZE:
		_pool.append(_make_emitter())
		_pool_root.add_child(_pool[i])

static func _make_emitter() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = AMOUNT
	p.lifetime = LIFETIME
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.95
	p.mesh = _mesh
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.2
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 0.25
	p.initial_velocity_max = 0.8
	p.gravity = Vector3(0, 0.12, 0)
	p.damping_min = 0.8
	p.damping_max = 1.4
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	return p
