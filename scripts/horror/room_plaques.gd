class_name HorrorRoomPlaques
extends RefCounted
## 《零号频道》房间门牌（M5 补丁二）：任务文本说「配电线缆间」，玩家却认不出
## 哪扇门是哪间——按现实门牌在门洞旁挂房间名牌。
## 数据口径（tv_station.level.json）：portals 的 start/end 是穿门动线（一端在
## 一间房、另一端在对面），width=门洞宽；牌写「门后那间房」的名字，挂在
## 进门前一侧的右手法位（面对目标房时右手边的墙面），牌面 +Z 朝来者。
## 只给非通行房挂牌（corridor*/street 是通道，不写牌）；kind=stairs 无墙面不挂。
## 离墙距离用射线落点（geometry.json 墙厚 0.15 但中心/内偏不详，宁射线勿猜）；
## 只打静态层 1——门叶在门层 4，门开着也不会把牌装到门板上。打不中回落 0.14。

const WALL_LAYER := 1              # site 静态几何层
const SIDE_GAP := 0.42             # 离门洞边缘的沿墙间隙
const PLATE_Y := 1.6               # 牌中心离本层地面高
const PLATE_SIZE := Vector3(0.62, 0.2, 0.026)
const CAST_FROM := 0.8             # 探墙起点离墙平面的来者侧距离
const FALLBACK_OFFSET := 0.14
const SKIP_PREFIX := ["corridor", "street"]
const LABEL_FONT_PX := 36
const PLATE_COLOR := Color(0.11, 0.12, 0.13)
const TEXT_COLOR := Color(0.92, 0.90, 0.82)


## 在 parent 下建全部门牌；blocked=摆件世界 AABB 列表（decor 纯视觉无碰撞体，
## 射线看不见，只能用 AABB 判遮挡）；返回 [{text, pos, portal, named, side}]（测试直读）。
static func build(parent: Node3D, level: Dictionary, blocked: Array = []) -> Array:
	var rooms: Dictionary = {}
	for row in level.get("rooms", []):
		if row is Dictionary:
			rooms[String(row.get("id", ""))] = row
	var space: PhysicsDirectSpaceState3D = parent.get_world_3d().direct_space_state
	var out: Array = []
	for p in level.get("portals", []):
		if not (p is Dictionary) or String(p.get("kind", "")) == "stairs":
			continue
		var start := _vec(p.get("start", []))
		var end := _vec(p.get("end", []))
		if not start.is_finite() or not end.is_finite():
			continue
		var seg := end - start
		seg.y = 0.0
		if seg.length() < 0.05:
			continue
		var n := seg.normalized()          # from → to 方向
		var mid := (start + end) * 0.5
		mid.y += PLATE_Y                   # 牌中心高（探墙射线同高——贴地打会撞地板）
		var width := maxf(float(p.get("width", 1.0)), 0.6)
		for dir_v in [1.0, -1.0]:
			var dir := float(dir_v)        # for 循环变量是 Variant，:= 推断必炸（仓内钉过）
			# dir=+1：命名 to（进 to 房），牌在 from 侧；dir=-1 反之。
			var named_id := String(p.get("to" if dir > 0.0 else "from", ""))
			var other_id := String(p.get("from" if dir > 0.0 else "to", ""))
			if named_id == "" or not rooms.has(named_id) or _is_circulation(named_id):
				continue
			var viewer_dir := n * dir      # 来者走向目标房的方向
			var face := -viewer_dir        # 牌面朝来者
			var right := viewer_dir.cross(Vector3.UP)
			var seat := _pick_seat(space, blocked, mid, right, face, width, String(other_id), named_id, rooms)
			var mount := _mount_at(space, seat, face)
			var root := Node3D.new()
			root.name = "Plaque_%s_%s" % [String(p.get("id", "")), named_id]
			parent.add_child(root)
			root.global_position = seat + face * mount
			root.look_at(root.global_position + face, Vector3.UP)
			root.rotate_y(PI)              # QuadMesh/Label3D 的正面是 +Z（hero 卡同口径）
			_mount_plate(root, String((rooms[named_id] as Dictionary).get("label", named_id)))
			out.append({
				"text": String((rooms[named_id] as Dictionary).get("label", named_id)),
				"pos": root.global_position, "portal": String(p.get("id", "")),
				"named": named_id, "side": other_id,
			})
	return out


## 收集子树里全部网格的世界 AABB（decor 纯视觉摆件的遮挡判据）。
static func collect_mesh_boxes(node: Node) -> Array:
	var out: Array = []
	_collect_boxes(node, out)
	return out


static func _collect_boxes(node: Node, out: Array) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append((node as MeshInstance3D).global_transform * (node as MeshInstance3D).get_aabb())
	for child in node.get_children():
		_collect_boxes(child, out)


## 通行房不挂牌：走廊/楼梯间是通道，牌子只写目的地。
static func _is_circulation(room_id: String) -> bool:
	for pre in SKIP_PREFIX:
		if room_id.begins_with(pre):
			return true
	return false


## 两侧择优：先取「仍在共享墙面段内」且「牌前无遮挡」的第一侧
## （d_utility 右侧实测被吸音板挡半块牌——2026-11-14 实拍逮住）；
## 两侧都被挡/出界时按 +right、挡前序回落（宁可有牌被挡，不可没牌）。
static func _pick_seat(space: PhysicsDirectSpaceState3D, blocked: Array, mid: Vector3, right: Vector3,
		face: Vector3, width: float, from_id: String, to_id: String, rooms: Dictionary) -> Vector3:
	var gap := width * 0.5 + SIDE_GAP
	var fallback := mid + right * gap
	var have_fallback := false
	for sign_v in [1.0, -1.0]:
		var sign := float(sign_v)
		var cand := mid + right * (gap * sign)
		if not _on_shared_wall(cand, right, from_id, to_id, rooms):
			continue
		if _side_clear(space, blocked, cand, face):
			return cand
		if not have_fallback:
			fallback = cand
			have_fallback = true
	return fallback


## 牌位是否无遮挡：①物理射线（层 1 静态体）打牌前 1.2m；②摆件世界 AABB 碰
## 牌位盒（decor 纯视觉无碰撞体，射线看不见——吸音板挡牌就是这支逮的）。
## 门叶在层 4 不算挡（门会动，牌子不躲门）。
static func _side_clear(space: PhysicsDirectSpaceState3D, blocked: Array, seat: Vector3, face: Vector3) -> bool:
	var probe := AABB(seat - Vector3(0.36, 0.15, 0.36), Vector3(0.72, 0.30, 0.72))
	for b in blocked:
		if b is AABB and (b as AABB).intersects(probe):
			return false
	if space == null:
		return true
	var origin := seat + face * 1.5
	var query := PhysicsRayQueryParameters3D.create(origin, seat, WALL_LAYER)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return true
	var hp: Vector3 = hit.get("position", origin)
	return (hp - origin).length() > 1.2


## 点是否落在 from/to 共享墙面段上（沿 right 轴的投影交集，留 0.2 边距）。
static func _on_shared_wall(at: Vector3, right: Vector3, from_id: String, to_id: String, rooms: Dictionary) -> bool:
	var a: Dictionary = rooms.get(from_id, {})
	var b: Dictionary = rooms.get(to_id, {})
	if a.is_empty() or b.is_empty():
		return true
	var ra := _axis_range(_bounds(a), right)
	var rb := _axis_range(_bounds(b), right)
	var lo := maxf(ra.x, rb.x) + 0.2
	var hi := minf(ra.y, rb.y) - 0.2
	if hi < lo:
		return true                     # 交集太短（几乎没墙）时不拦，回落侧照挂
	var t := at.dot(right)
	return t >= lo and t <= hi


static func _bounds(room: Dictionary) -> Rect2:
	var b: Array = room.get("bounds", [])
	if b.size() != 4:
		return Rect2()
	return Rect2(float(b[0]), float(b[2]), float(b[1]) - float(b[0]), float(b[3]) - float(b[2]))


## 房间矩形在任意水平轴上的投影区间 [min, max]。
static func _axis_range(rect: Rect2, axis: Vector3) -> Vector2:
	var lo := INF
	var hi := -INF
	for c in [rect.position, rect.position + Vector2(rect.size.x, 0.0),
			rect.position + Vector2(0.0, rect.size.y), rect.end]:
		var t := Vector3(c.x, 0.0, c.y).dot(axis)
		lo = minf(lo, t)
		hi = maxf(hi, t)
	return Vector2(lo, hi)


## 射线探墙取牌面离墙距离：从来者侧 0.8m 打向墙，落点=墙面；只打层 1（门叶在层 4）。
static func _mount_at(space: PhysicsDirectSpaceState3D, seat: Vector3, face: Vector3) -> float:
	if space == null:
		return FALLBACK_OFFSET
	var origin := seat + face * CAST_FROM
	var query := PhysicsRayQueryParameters3D.create(origin, seat - face * CAST_FROM, WALL_LAYER)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return FALLBACK_OFFSET
	var hp: Vector3 = hit.get("position", origin)
	var surf := CAST_FROM - (hp - origin).length()   # 墙面离墙平面的距离（来者侧为正）
	return clampf(surf + PLATE_SIZE.z * 0.5, 0.05, 0.6)


## 牌面：暗色金属板 + 未光照亮的浅色房名（暗场里也读得出，手电下不刺眼）。
static func _mount_plate(root: Node3D, text: String) -> void:
	var plate := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = PLATE_SIZE
	var mat := StandardMaterial3D.new()
	mat.albedo_color = PLATE_COLOR
	mat.metallic = 0.55
	mat.roughness = 0.5
	box.material = mat
	plate.mesh = box
	root.add_child(plate)
	var label := Label3D.new()
	label.text = text
	label.font_size = LABEL_FONT_PX
	# 字宽≈font_size×pixel_size（中文满宽）：按牌面 0.5m 宽收字号，长房名不溢出。
	label.pixel_size = clampf(0.5 / (maxf(float(text.length()), 1.0) * float(LABEL_FONT_PX)), 0.0022, 0.0048)
	label.modulate = TEXT_COLOR
	label.outline_size = 10
	label.outline_modulate = Color(0.05, 0.05, 0.06)
	label.position = Vector3(0.0, 0.0, PLATE_SIZE.z * 0.5 + 0.012)
	root.add_child(label)


static func _vec(a: Array) -> Vector3:
	if a.size() != 3:
		return Vector3(INF, INF, INF)
	return Vector3(float(a[0]), float(a[1]), float(a[2]))
