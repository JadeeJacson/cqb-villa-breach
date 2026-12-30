class_name HorrorFigure
extends Node3D
## 《零号频道》静态人影（M3，spawn_shadow 动作的实体化）：与主播同源的
## HumanoidRig 人形 + 同一张静电脸，但没有状态机、没有受击体、不会动——
## 它只是「在那里站着/坐着」，恐怖来自静止本身。
## 变体：standing（垂臂站立，人台/绿幕/楼顶定格）/ seated（坐姿，演播厅
## 嘉宾椅与 carry 结局定格）。生成/消失的时机由 horror_mode 按事件窗管理。

var variant: String = "standing"

var _visual: Node3D
var _rig: HumanoidRig


func _init(p_variant: String = "standing") -> void:
	variant = p_variant


func _ready() -> void:
	_build_visual()


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Body"
	add_child(_visual)
	var suit := StandardMaterial3D.new()
	suit.albedo_color = Color(0.055, 0.055, 0.075)
	suit.roughness = 0.88
	var suit_light := StandardMaterial3D.new()
	suit_light.albedo_color = Color(0.10, 0.10, 0.12)
	suit_light.roughness = 0.8
	var pale := StandardMaterial3D.new()
	pale.albedo_color = Color(0.42, 0.41, 0.42)
	pale.roughness = 0.6
	var hair := StandardMaterial3D.new()
	hair.albedo_color = Color(0.03, 0.03, 0.035)
	hair.roughness = 0.95
	var boots := StandardMaterial3D.new()
	boots.albedo_color = Color(0.04, 0.04, 0.05)
	boots.roughness = 0.45
	_rig = HumanoidRig.new()
	_rig.name = "Rig"
	_visual.add_child(_rig)
	_rig.build({"cloth": suit, "pants": suit, "skin": pale, "vest": suit_light, "helmet": hair, "boots": boots, "eyes": pale})
	_rig.scale = Vector3(0.94, 1.07, 0.94)  # 与主播同一副「悄悄不对」的比例
	if variant == "seated":
		# 坐姿：大腿前摆、小腿垂下、双臂垂在膝侧；髋高从 0.92 压到椅面 ~0.46，
		# 靠造型根下沉实现（rig 无坐姿预设，POSE_HIPS_Y 只覆盖跪/铐等命名姿态）。
		_rig.set_pose({
			"Thigh_L": [85.0, 0.0, 2.0], "Thigh_R": [85.0, 0.0, -2.0],
			"Shin_L": [-80.0, 0.0, 0.0], "Shin_R": [-80.0, 0.0, 0.0],
			"UpperArm_L": [16.0, 0.0, 7.0], "LowerArm_L": [12.0, 0.0, 0.0],
			"UpperArm_R": [16.0, 0.0, -7.0], "LowerArm_R": [12.0, 0.0, 0.0],
			"Chest": [5.0, 0.0, 0.0], "Head": [-3.0, 0.0, 0.0],
		})
		_visual.position.y = -0.46
	else:
		_rig.set_pose({
			"UpperArm_L": [6.0, 0.0, 7.0], "LowerArm_L": [7.0, 0.0, 0.0],
			"UpperArm_R": [6.0, 0.0, -7.0], "LowerArm_R": [7.0, 0.0, 0.0],
			"Chest": [3.0, 0.0, 0.0], "Head": [-2.0, 0.0, 0.0],
		})
	# 静电脸：与主播共用同一张固定种子噪点贴图（HorrorStalker 的静态纹理），
	# 人影版不滚动——静止的噪点比滚动的更不对劲。
	var face_mat := StandardMaterial3D.new()
	face_mat.albedo_texture = HorrorStalker._face_texture()
	face_mat.emission_enabled = true
	face_mat.emission = Color(0.75, 0.8, 0.85)
	face_mat.emission_energy_multiplier = 0.7
	face_mat.emission_texture = face_mat.albedo_texture
	var face := MeshInstance3D.new()
	face.name = "FaceStatic"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.20, 0.26)
	quad.material = face_mat
	face.mesh = quad
	face.position = Vector3(0, 0.13, -0.176)
	face.rotation_degrees.y = 180.0
	var head := _rig.joint("Head")
	if head != null:
		head.add_child(face)
	else:
		face.position = Vector3(0, 1.72, -0.176)
		_visual.add_child(face)
