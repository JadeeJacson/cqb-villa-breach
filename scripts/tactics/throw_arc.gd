class_name ThrowArc
extends Node3D
## 投掷抛物线预瞄（2026-11-03 P4-1 F3）：按真实弹道积分画出落点前的轨迹。
## 口径与 Throwable 本体一致：初速 = launch_dir / 质量（apply_central_impulse
## 的冲量语义）、重力 9.8、无空气阻尼；只画到首次撞击为止（不模拟弹跳，
## 落点标记即首次接触点）。任何系统可关：ThrowArc.enabled = false。

static var enabled := true

const GRAVITY := 9.8
const STEP := 0.05
const MAX_STEPS := 60
const HIT_MASK := 1 | 4

var _line: MeshInstance3D
var _marker: MeshInstance3D
var _line_mat: StandardMaterial3D


func _init() -> void:
	_line_mat = StandardMaterial3D.new()
	_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_mat.albedo_color = Color(1.0, 0.9, 0.5, 0.8)
	_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_line = MeshInstance3D.new()
	_line.top_level = true
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_line)
	_marker = MeshInstance3D.new()
	_marker.top_level = true
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := SphereMesh.new()
	sm.radius = 0.09
	sm.height = 0.18
	sm.radial_segments = 10
	sm.rings = 5
	_marker.mesh = sm
	_marker.material_override = Effects.mat(Color(1.0, 0.85, 0.3), Color(0.4, 0.3, 0.0), 0.4, 0.0)
	_marker.visible = false
	add_child(_marker)


## origin/velocity 为世界坐标；velocity 必须是真实初速（冲量/质量），不是 launch_dir。
func update_arc(origin: Vector3, velocity: Vector3, space: PhysicsDirectSpaceState3D) -> void:
	if not enabled or space == null:
		clear()
		return
	var pts := PackedVector3Array([origin])
	var p := origin
	var v := velocity
	var impact := Vector3.INF
	for i in MAX_STEPS:
		var next := p + v * STEP
		v.y -= GRAVITY * STEP
		var q := PhysicsRayQueryParameters3D.create(p, next, HIT_MASK)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			impact = hit.position
			pts.append(impact)
			break
		pts.append(next)
		p = next
	if pts.size() < 2:
		clear()
		return
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, _line_mat)
	for pt in pts:
		im.surface_add_vertex(pt)
	im.surface_end()
	_line.mesh = im
	_line.visible = true
	if impact != Vector3.INF:
		_marker.global_position = impact
		_marker.visible = true
	else:
		_marker.visible = false


func clear() -> void:
	if _line != null:
		_line.visible = false
	if _marker != null:
		_marker.visible = false
