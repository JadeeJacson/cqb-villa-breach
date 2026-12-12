@tool
class_name MotelRingSiteBuilder
extends Node3D
## 读取 sitegen.py 导出的 <map_key>.geometry.json，生成墙（含窗台墙 / 过梁）/ 楼板 / 护栏 / 楼梯坡面 / 窗玻璃与窗框 / 门。
## 只负责"结构"；家具与交互物件由 asset-library 的组件按 level.json 锚点 / 物件表摆放。
## 碰撞层沿用 CQB：1 = 静态结构，4 = 门板。可见网格与碰撞分离：楼梯可见为台阶，碰撞为连续坡面。

@export_file("*.json") var geometry_path := ""
@export var materials: Dictionary = {}  # 键：wall_ext / wall_int / slab / roof / rail / stair / door / glass / frame，值：Material
@export var build_on_ready := true

@export var create_preview_doors := true

const LAYER_STATIC := 1
const LAYER_DOOR := 4
const GlassFx := preload("res://scripts/props/prop_glass_fx.gd")
## 玻璃可碎 / 可穿（2026-12-08 制作人第 5 条，5v5 专用）：默认关。
## 由 TDM 适配器（motel_ring_map.gd）在 initialize 前打开、建完关回去 ——
## 主线旅馆的窗户保持原样，不因为死斗的一条规定改了主线地图的视线与弹道。
static var glass_breakable := false

func _ready() -> void:
	if build_on_ready and not geometry_path.is_empty():
		build()

func build() -> Dictionary:
	for c in get_children():
		c.free()
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(geometry_path)) != OK:
		push_error("MotelRingSiteBuilder: 无法解析 %s" % geometry_path)
		return {}
	var g: Dictionary = parser.data
	var structure := StaticBody3D.new()
	structure.name = "Structure"
	structure.collision_layer = LAYER_STATIC
	structure.collision_mask = 0
	add_child(structure)
	var counts := {"walls": 0, "slabs": 0, "doors": 0, "stairs": 0, "windows": 0}
	for w in g.get("walls", []):
		var key := "rail" if w.part == "rail" else ("wall_ext" if w.exterior else "wall_int")
		_box(structure, w.id, _v(w.min), _v(w.max), key)
		counts.walls += 1
	for s in g.get("slabs", []):
		_box(structure, s.id, _v(s.min), _v(s.max), "roof" if s.get("roof", false) else "slab")
		counts.slabs += 1
	for win in g.get("windows", []):
		_window(structure, win)
		counts.windows += 1
	for st in g.get("stairs", []):
		_stairs(structure, st)
		counts.stairs += 1
	var doors := Node3D.new()
	doors.name = "Doors"
	add_child(doors)
	for d in g.get("doors", []) if create_preview_doors else []:
		var door := MotelRingSiteDoor.from_spec(d, materials.get("door"))
		doors.add_child(door)
		counts.doors += 1
	return counts

func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])

func _box(body: StaticBody3D, id: String, mn: Vector3, mx: Vector3, mat_key: String) -> void:
	var size := mx - mn
	var centre := (mn + mx) * 0.5
	var mesh := MeshInstance3D.new()
	mesh.name = id
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = materials.get(mat_key)
	mesh.position = centre
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	shape.name = id + "_col"
	var bs := BoxShape3D.new()
	bs.size = size
	shape.shape = bs
	shape.position = centre
	body.add_child(shape)

## 窗：玻璃（有碰撞，挡人 / 挡导航，可见）+ 四根窗框（只可见）。墙洞本身由 geometry 里的 sill / lintel 墙段形成。
##
## glass_breakable 打开时（5v5 专用，2026-12-08 制作人第 5 条）：每扇窗的玻璃单独成一个
## StaticBody3D，带 pen_mat="glass"（穿透表阈值 5）+ thin_wall，并挂上行为件 GlassFx。
## 整栋楼共用一个 body 的话，子弹命中的 collider 是"楼"——既没有 pen_mat 可穿，
## 也分不清打中的是哪一扇窗，碎不了。默认关：主线旅馆的窗保持原样（挡子弹、挡视线、打不碎）。
func _window(body: StaticBody3D, win: Dictionary) -> void:
	var glass_body: StaticBody3D = body
	if glass_breakable:
		glass_body = StaticBody3D.new()
		glass_body.name = String(win.id) + "_glass"
		glass_body.collision_layer = LAYER_STATIC
		glass_body.collision_mask = 0
		glass_body.set_meta("pen_mat", "glass")
		glass_body.set_meta("thin_wall", true)
		body.add_child(glass_body)
	_box(glass_body, win.id + "_glass", _v(win.min), _v(win.max), "glass")
	if glass_breakable:
		_attach_glass_fx(glass_body, win)
	var ax: bool = win.axis == "z"
	var c: float = win.c
	var lo: float = win.centre - win.width * 0.5
	var hi: float = win.centre + win.width * 0.5
	var y0: float = win.min[1]
	var y1: float = win.max[1]
	var f := 0.05
	var d := 0.06  # 窗框半进深
	var bars := [[lo, y0, hi, y0 + f], [lo, y1 - f, hi, y1], [lo, y0, lo + f, y1], [hi - f, y0, hi, y1]]
	for i in bars.size():
		var b: Array = bars[i]
		var mn := Vector3(b[0], b[1], c - d) if ax else Vector3(c - d, b[1], b[0])
		var mx := Vector3(b[2], b[3], c + d) if ax else Vector3(c + d, b[3], b[2])
		var mesh := MeshInstance3D.new()
		mesh.name = "%s_frame%d" % [win.id, i]
		var bm := BoxMesh.new()
		bm.size = mx - mn
		mesh.mesh = bm
		mesh.material_override = materials.get("frame", materials.get("wall_int"))
		mesh.position = (mn + mx) * 0.5
		body.add_child(mesh)

## 给一扇可碎窗挂行为件：碎裂 / 碎片 / 破窗声（AI 听得见）/ 爆炸波及都在 GlassFx 里。
## 行为件按「自己的局部 X 是窗的展开方向」铺碎片，所以沿 Z 展开的窗要转 90°。
func _attach_glass_fx(pane: StaticBody3D, win: Dictionary) -> void:
	var size := _v(win.max) - _v(win.min)
	var fx := GlassFx.new()
	fx.name = "GlassFx"
	fx.pane_body = pane
	fx.pane_visual = pane.get_node_or_null(String(win.id) + "_glass") as MeshInstance3D
	fx.width = maxf(size.x, size.z)
	fx.height = size.y
	if size.z > size.x:
		fx.rotation.y = PI * 0.5
	pane.add_child(fx)


func _stairs(body: StaticBody3D, st: Dictionary) -> void:
	var run: Array = st.run
	var asc: String = st.ascend
	var along_z := asc.ends_with("z")
	var sign := -1.0 if asc.begins_with("-") else 1.0
	var length: float = (run[3] - run[2]) if along_z else (run[1] - run[0])
	var width: float = st.width
	var y0: float = st.y0
	var rise: float = st.y1 - st.y0
	var steps: int = st.steps
	# 可见：逐级台阶（MultiMesh 一次绘制）
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var step_mesh := BoxMesh.new()
	var tread := length / steps
	var riser := rise / steps
	step_mesh.size = Vector3(width, riser, tread) if along_z else Vector3(tread, riser, width)
	mm.mesh = step_mesh
	mm.instance_count = steps
	var start := Vector3((run[0] + run[1]) * 0.5, y0, (run[2] + run[3]) * 0.5)
	for i in steps:
		var k := (i + 0.5) * tread - length * 0.5
		var p := start + Vector3(0, riser * (i + 0.5), 0)
		if along_z:
			p.z += sign * k
		else:
			p.x += sign * k
		mm.set_instance_transform(i, Transform3D(Basis(), p))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = st.id + "_steps"
	mmi.multimesh = mm
	mmi.material_override = materials.get("stair")
	body.add_child(mmi)
	# 碰撞：连续坡面（角色与导航不会卡台阶边）
	var slope := sqrt(length * length + rise * rise)
	var shape := CollisionShape3D.new()
	shape.name = st.id + "_ramp"
	var bs := BoxShape3D.new()
	bs.size = Vector3(width, 0.1, slope) if along_z else Vector3(slope, 0.1, width)
	shape.shape = bs
	var angle := atan2(rise, length)
	shape.position = start + Vector3(0, rise * 0.5 - 0.05 / cos(angle), 0)  # 顶面与踏步齐平
	if along_z:
		shape.rotation.x = -angle * sign  # -z 上楼：绕 X 正转（-Z 端抬高）
	else:
		shape.rotation.z = angle * sign
	body.add_child(shape)
