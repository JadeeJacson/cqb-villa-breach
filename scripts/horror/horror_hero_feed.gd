class_name HorrorHeroFeed
extends RefCounted
## 《零号频道》英雄屏真第二相机（P2 精品化）：预告态渲染「主播意图幻影」站在
## 预告房间的真画面，喂给英雄屏卡面。复用 cctv_feed 的三闸成本口径：
##   ①低清 256×144；②阴影图尺寸 0；③cull_mask 只开结构(1)+门(4)+幻影层。
## 幻影是主播造型的静态副本（HumanoidRig 西装人形 + 静电脸），只在预告态出现，
## 不是战斗实体——它演的是 AI 的「7 秒后意图」，与 screens 的预告队列同源。
## 激活门控由 mode 按玩家楼层给：不在本层 UPDATE_DISABLED 整台停渲。

const WIDTH := 256
const HEIGHT := 144
const PHANTOM_LAYER := 1 << 20   # 幻影专用可见层（只进英雄屏相机，不进主相机）
const CULL_MASK := 1 | 4 | PHANTOM_LAYER

var viewport: SubViewport
var cam: Camera3D
var phantom: Node3D
var active: bool = false
var _world: World3D = null


## 铺一台英雄屏馈源：world=主世界（画面要真），phantom_parent=幻影挂点（mode 的场景）。
func setup(world: World3D, phantom_parent: Node) -> void:
	_world = world
	viewport = SubViewport.new()
	viewport.size = Vector2i(WIDTH, HEIGHT)
	viewport.transparent_bg = false
	viewport.world_3d = world
	viewport.positional_shadow_atlas_size = 0
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	cam = Camera3D.new()
	cam.cull_mask = CULL_MASK
	cam.fov = 50.0
	cam.near = 0.05
	cam.far = 30.0
	viewport.add_child(cam)
	phantom = _build_phantom()
	phantom.visible = false
	phantom_parent.add_child(phantom)


## 主播造型静态副本：西装人形 + 静电脸（与 horror_stalker._build_visual 同源简化）。
## 只进 PHANTOM_LAYER，主相机看不见；英雄屏相机 cull_mask 含它。
func _build_phantom() -> Node3D:
	var root := Node3D.new()
	root.name = "HeroPhantom"
	var suit := StandardMaterial3D.new()
	suit.albedo_color = Color(0.055, 0.055, 0.075)
	suit.roughness = 0.88
	var pale := StandardMaterial3D.new()
	pale.albedo_color = Color(0.42, 0.41, 0.42)
	pale.roughness = 0.6
	var rig := HumanoidRig.new()
	rig.build({"cloth": suit, "pants": suit, "skin": pale, "vest": suit, "helmet": pale, "boots": suit, "eyes": pale})
	rig.scale = Vector3(0.94, 1.07, 0.94)
	rig.set_pose({
		"UpperArm_L": [6.0, 0.0, 7.0], "LowerArm_L": [7.0, 0.0, 0.0],
		"UpperArm_R": [6.0, 0.0, -7.0], "LowerArm_R": [7.0, 0.0, 0.0],
		"Chest": [3.0, 0.0, 0.0], "Head": [-2.0, 0.0, 0.0],
	})
	root.add_child(rig)
	_set_layer_recursive(rig, PHANTOM_LAYER)
	return root


func _set_layer_recursive(node: Node, layer: int) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = layer
	for c in node.get_children():
		_set_layer_recursive(c, layer)


## 预告态：幻影站到 room_center，相机从机位看向幻影。pos=英雄屏卡机位。
func show_herald(room_center: Vector3, cam_pos: Vector3) -> void:
	if phantom == null or cam == null:
		return
	phantom.visible = true
	phantom.global_position = room_center
	# 幻影面向相机（它「看着」玩家的方向）。
	var flat := Vector3(cam_pos.x, room_center.y, cam_pos.z)
	if flat.distance_to(room_center) > 0.01:
		phantom.look_at_from_position(room_center, flat, Vector3.UP)
	cam.global_position = cam_pos
	var look := Vector3(room_center.x, cam_pos.y, room_center.z)
	if look.distance_to(cam_pos) > 0.01:
		cam.look_at_from_position(cam_pos, look, Vector3.UP)


func hide_herald() -> void:
	if phantom != null:
		phantom.visible = false


func texture() -> ViewportTexture:
	return viewport.get_texture() if viewport != null else null


func set_active(on: bool) -> void:
	if active == on or viewport == null:
		return
	active = on
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED


func dispose() -> void:
	if viewport != null and is_instance_valid(viewport):
		viewport.queue_free()
	if phantom != null and is_instance_valid(phantom):
		phantom.queue_free()
	viewport = null
	cam = null
	phantom = null