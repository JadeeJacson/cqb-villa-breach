class_name HorrorCctvFeed
extends RefCounted
## 《零号频道》监控馈源（M5 表现力轮）：真渲染异房画面——每路一台 Camera3D
## 进低清 SubViewport，纹理喂给屏面（HorrorScreenFx.apply_feed 灰阶）。
## 成本三闸（2026-11-14 计划口径）：
##   ①低清 160×90；②阴影图尺寸 0（Viewport.positional_shadow_atlas_size 实测
##   接受 0=整视口无阴影——本机 4.7.2 ClassDB 实证）；③cull_mask 只开
##   结构(1)+门(4)+玩家(2)+敌人(8)，摆件层不进画面（监控粗粝感反而对味）。
## 激活门控由 mode 按玩家楼层给：不在本层时 UPDATE_DISABLED 整台停渲。

const WIDTH := 160
const HEIGHT := 90
const CULL_MASK := 1 | 2 | 4 | 8     # 结构/玩家/门/敌人——摆件不进监控

var viewport: SubViewport
var cam: Camera3D
var active: bool = false


## 铺一台馈源相机：pos=机位，look=看向点（水平），world=主世界（画面要真）。
func setup(world: World3D, pos: Vector3, look: Vector3) -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(WIDTH, HEIGHT)
	viewport.transparent_bg = false
	viewport.world_3d = world
	viewport.positional_shadow_atlas_size = 0      # 不用阴影：整视口阴影图归零
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	cam = Camera3D.new()
	cam.cull_mask = CULL_MASK
	cam.fov = 62.0
	cam.near = 0.05
	cam.far = 42.0
	viewport.add_child(cam)
	# 机位朝向：只取水平偏航（监控云台不俯仰的粗粝感）。
	# look_at_from_position 不要求在树里（look_at 会报 Node not inside tree）。
	var flat := Vector3(look.x, pos.y, look.z)
	cam.position = pos
	cam.look_at_from_position(pos, flat, Vector3.UP)


func texture() -> ViewportTexture:
	return viewport.get_texture() if viewport != null else null


## 激活门控：整台相机的渲染开关（UPDATE_DISABLED = 一像素都不画）。
func set_active(on: bool) -> void:
	if active == on or viewport == null:
		return
	active = on
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED


func dispose() -> void:
	if viewport != null and is_instance_valid(viewport):
		viewport.queue_free()
	viewport = null
	cam = null
