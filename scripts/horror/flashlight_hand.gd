class_name HorrorFlashlightHand
extends Node3D
## 《零号频道》无枪期手持手电（M5 补丁）：恐怖模式开局无枪，但 FpsDirector 在
## 装配时就把步枪视图点亮了（`w.visible=false` 只藏旧路径 Weapon 节点，不藏
## FPS 管线的手臂+枪）——无枪期不能端着一把没子弹的枪。本件是程序化手电筒
## +拳握，挂在 ViewModelRig.holder 下吃摆动/走路晃动；网格 layers=VM_LAYER
## 只进视图相机（主相机不渲染，永不穿墙）。镜面自发光跟 Player.flashlight_on。
## 口径：拿到枪后整件隐藏，切枪机构（_commit_switch→on_weapon_changed→_enter）
## 自己点亮真视图——本件只管无枪期，不参与任何持枪状态。
## 素材精度按设计第 6 节走：黑暗/手电/静电盖住精度短板，程序化几何够用。
## 构图注意（首拍教训）：拳不能贴相机（透视放大成板子）；镜面朝外、第一人称
## 只看得见筒尾——头部必须做发光溢出，否则"手电开着"没有任何视觉反馈。

const VM_LAYER := 1 << 9          # 与 ViewModelRig.VM_LAYER 同值（避免跨类名依赖）
const GLOVE := Color(0.33, 0.37, 0.31)
const METAL := Color(0.09, 0.10, 0.11)
const HEAD_METAL := Color(0.06, 0.06, 0.07)

var _lens_mat: StandardMaterial3D
var _head_mat: StandardMaterial3D


func _init() -> void:
	name = "FlashlightHand"
	position = Vector3(0.19, -0.16, -0.36)
	# 抬筒 38°（二拍教训：筒轴与视线平行会被透视压缩成一团，必须举起给侧影）；
	# 拳压到底边裁切区，像从画面外伸进来的手（三拍：整体推近放大、拳小于筒）。
	rotation_degrees = Vector3(38.0, -14.0, 4.0)
	# 拳握：单块掌体（腕部首拍是败笔——近景放大成板，删）
	_add_box(Vector3(0.068, 0.078, 0.088), Vector3(0.0, 0.0, 0.0), Vector3(-18.0, 0.0, 10.0), GLOVE, 1.0)
	# 筒身：轴向 -Z（圆柱默认轴 +Y，绕 X 转 -90° 指向前方）
	var body := CylinderMesh.new()
	body.top_radius = 0.018
	body.bottom_radius = 0.018
	body.height = 0.19
	_add_mesh(body, Vector3(0.0, 0.015, -0.08), Vector3(-90.0, 0.0, 0.0), _metal(METAL, 0.42))
	# 头部：略粗一截；材质带低强度自发光=手电开启时的光溢出（镜头朝外看不见镜面）
	var head := CylinderMesh.new()
	head.top_radius = 0.027
	head.bottom_radius = 0.025
	head.height = 0.055
	_head_mat = _metal(HEAD_METAL, 0.35)
	_head_mat.emission_enabled = true
	_add_mesh(head, Vector3(0.0, 0.015, -0.198), Vector3(-90.0, 0.0, 0.0), _head_mat)
	# 镜面：自发光（开=暖白，关=近黑）
	var lens := CylinderMesh.new()
	lens.top_radius = 0.022
	lens.bottom_radius = 0.022
	lens.height = 0.006
	_lens_mat = StandardMaterial3D.new()
	_lens_mat.albedo_color = Color(0.05, 0.05, 0.05)
	_lens_mat.roughness = 0.25
	_lens_mat.emission_enabled = true
	_add_mesh(lens, Vector3(0.0, 0.015, -0.228), Vector3(-90.0, 0.0, 0.0), _lens_mat)
	set_on(true)


## 手电开关同步：镜面+头部光溢出跟着 Player.flashlight_on 走（光束本体是玩家真手电）。
func set_on(on: bool) -> void:
	if _lens_mat == null or _head_mat == null:
		return
	_lens_mat.emission = Color(1.0, 0.95, 0.82) if on else Color(0.10, 0.10, 0.11)
	_lens_mat.emission_energy_multiplier = 2.6 if on else 0.25
	_head_mat.emission = Color(1.0, 0.93, 0.78) if on else Color(0.08, 0.08, 0.09)
	_head_mat.emission_energy_multiplier = 0.55 if on else 0.08


func _metal(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = 0.8
	m.roughness = roughness
	return m


func _add_box(size: Vector3, at: Vector3, rot_deg: Vector3, color: Color, roughness: float) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _add_mesh(box, at, rot_deg, _metal(color, roughness))


func _add_mesh(mesh: Mesh, at: Vector3, rot_deg: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.rotation_degrees = rot_deg
	mi.layers = VM_LAYER
	add_child(mi)
	return mi
