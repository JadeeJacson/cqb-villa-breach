extends RefCounted
## 主线别墅软墙（墙体破坏丰富化切片 H）：把 freight 已验证的可炸面板墙
## 接进正式别墅，让「计划-突袭 + 材质破坏 + 声音传播 + 守方重新布防 + 相机震动」
## 整套系统落到主线。
##
## 【零漂移红线】is_active() 出厂为 false —— 关着时 apply() 返回 {}、别墅与
## 制作人实机验收的基线逐字一致（不替换任何验收墙，只新增一道独立隔断）。
## 逃生口 `--villa-soft-wall`（同停电档/潜行变体口径）开启后，在地下室
## 「地下储藏 ↔ 地下大厅」边界 x=-2.5 生成一道 4×3 石膏隔断，炸开后：
## 新通路重烘导航可穿行、声音沿洞口跨房传播、守方按动静重新布防、近处相机震动。
## 石膏板（drywall）—— 一炸一大片、粉尘大，破坏手感与材质系统咬合。

const PanelWall = preload("res://scripts/destruction/panel_wall.gd")
const Holder = preload("res://scripts/destruction/villa_soft_wall_holder.gd")
const PANEL_DATA := "res://data/destruction/panel_wall.json"

## 地下室隔断位：地下储藏(x<-2.5) ↔ 地下大厅(x>-2.5)，沿 z 跨 4m、贴地（地下层 y0=-3）。
const SOFT_WALL_AT := Vector3(-2.5, -3.0, 0.0)
const SOFT_WALL_YAW := PI * 0.5      # 面板局部 +X（长边）转向世界 +Z
const ROOM_A := "地下储藏"
const ROOM_B := "地下大厅"


static func is_active() -> bool:
	return "--villa-soft-wall" in OS.get_cmdline_user_args()


## 返回 {} = 未启用（别墅逐字不变）；否则 {ok, panel} 供 builder 记账/回退。
static func apply(s: Dictionary, root: Node) -> Dictionary:
	if not is_active():
		return {}
	var nav: NavigationRegion3D = s.get("nav_region", null)
	if nav == null:
		return {"ok": false, "error": "villa_soft_wall_no_nav"}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PANEL_DATA))
	if not parsed is Dictionary:
		return {"ok": false, "error": "villa_soft_wall_bad_data"}
	var holder := Holder.new()
	holder.name = "VillaSoftWallHolder"
	root.add_child(holder)
	holder.setup(nav)
	var panel := PanelWall.new()
	panel.name = "VillaSoftWall"
	panel.material_role = "drywall"
	panel.anchor_mode = "ground"
	panel.max_active_fragments = 24
	nav.add_child(panel)
	panel.position = SOFT_WALL_AT
	panel.rotation.y = SOFT_WALL_YAW
	panel.build_from_dict(parsed)
	holder.add_panel(panel, ROOM_A, ROOM_B)
	# 供计划面板在平面图上标注「可破坏隔断」。
	if root is Node3D:
		(root as Node3D).set_meta("villa_soft_wall", {"at": [SOFT_WALL_AT.x, SOFT_WALL_AT.y, SOFT_WALL_AT.z],
			"a": ROOM_A, "b": ROOM_B})
	return {"ok": true, "panel": panel, "holder": holder}
