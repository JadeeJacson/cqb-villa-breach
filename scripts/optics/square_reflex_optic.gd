extends Node3D
## Modular optical presentation only. Never owns ammo, shooting, or player ADS.
@export var camera_path: NodePath
@export var aperture_half_size := Vector2(0.015, 0.013)
@export var corner_radius := 0.0015
@export var lens_center := Vector3(0, 0.028, -0.00856)
@export var nominal_diameter_moa := 6.0
var camera: Camera3D
var lens: MeshInstance3D
var material: ShaderMaterial
func find_named(node: Node, label: String) -> Node:
    if node.name == label: return node
    for child in node.get_children():
        var found := find_named(child, label)
        if found != null: return found
    return null
func _ready() -> void:
    lens = find_named(self, "LensReticleSurface") as MeshInstance3D
    if lens == null:
        push_error("SquareReflex: missing actual lens surface")
        return
    material = ShaderMaterial.new()
    material.shader = preload("res://scripts/optics/square_reflex.gdshader")
    material.set_shader_parameter("half_size_m", aperture_half_size)
    material.set_shader_parameter("corner_radius_m", corner_radius)
    lens.material_override = material
    if not camera_path.is_empty(): camera = get_node_or_null(camera_path) as Camera3D
    update_optic()
func aperture_distance(p: Vector2) -> float:
    var q := p.abs() - (aperture_half_size - Vector2.ONE * corner_radius)
    return q.max(Vector2.ZERO).length() + minf(maxf(q.x, q.y), 0.0) - corner_radius
func optical_hit(eye_world: Vector3) -> Dictionary:
    var eye := to_local(eye_world)
    var point := Vector3(eye.x, eye.y, lens_center.z)
    var sd := aperture_distance(Vector2(eye.x - lens_center.x, eye.y - lens_center.y))
    # distance_m 是给外面当**世界米**用的量度；本节点被缩放时（AK 枪身 ×0.9）本地单位
    # 不再等于米，按本地 z 轴的世界长度换算。红点半径/光圈仍在本地空间（贴在缩放后的
    # 镜面上，角尺寸自动正确），只有这个对外量度要换算。
    var world_per_local_z := (global_basis * Vector3(0, 0, 1)).length()
    return {"visible": eye.z > lens_center.z and sd < 0.0, "point": to_global(point),
        "distance_m": (eye.z - lens_center.z) * world_per_local_z, "signed_aperture_distance_m": sd}
func _process(_delta: float) -> void:
    update_optic()
func update_optic() -> void:
    if material == null: return
    if camera == null: camera = get_viewport().get_camera_3d()
    if camera == null:
        material.set_shader_parameter("eye_behind_lens", false)
        return
    var eye := to_local(camera.global_position)
    material.set_shader_parameter("dot_center_m", Vector2(eye.x-lens_center.x, eye.y-lens_center.y))
    material.set_shader_parameter("eye_behind_lens", eye.z > lens_center.z)
    var angular_radius := deg_to_rad(nominal_diameter_moa / 120.0)
    material.set_shader_parameter("dot_radius_m", tan(angular_radius) * absf(eye.z-lens_center.z))
