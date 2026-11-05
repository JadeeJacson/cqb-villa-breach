class_name CollapsePenetrationAudit
extends RefCounted

## 涌现倒塌 · 终局静止穿透审计（新口径，阶段五）。
## 对象：全部动态复合体的单元碰撞盒（OBB）。两两穿透深度用
## OBB SAT（15 轴：两组面法线 + 边叉积）精确算；候选对先经
## 空间哈希分桶（按 AABB 中心、格长 ≥ 最大盒对角）+ AABB 预筛，
## 禁止 O(n²) 全扫。同体盒对（完整态 tiling 的构造性共面/微叠）
## 与跨体盒对分开记账——用户看到的穿模是跨体问题，主判据看
## 跨体：最大穿透 ≤ 0.03m 为过线（阈值见任务书）。
## 另附地面沉陷：盒角点低于 y=0 的最大深度。

const CELL := 7.0

static func _box_aabb(b: Dictionary) -> Dictionary:
	var basis: Basis = b["basis"]
	var half: Vector3 = b["half"]
	var ext := Vector3(
		absf(basis.x.x) * half.x + absf(basis.y.x) * half.y + absf(basis.z.x) * half.z,
		absf(basis.x.y) * half.x + absf(basis.y.y) * half.y + absf(basis.z.y) * half.z,
		absf(basis.x.z) * half.x + absf(basis.y.z) * half.y + absf(basis.z.z) * half.z)
	return {"min": (b["center"] as Vector3) - ext,
		"max": (b["center"] as Vector3) + ext}

static func _aabb_overlap(a: Dictionary, b: Dictionary) -> bool:
	var amin: Vector3 = a["min"]
	var amax: Vector3 = a["max"]
	var bmin: Vector3 = b["min"]
	var bmax: Vector3 = b["max"]
	return amin.x <= bmax.x and bmin.x <= amax.x \
		and amin.y <= bmax.y and bmin.y <= amax.y \
		and amin.z <= bmax.z and bmin.z <= amax.z

static func _radius(b: Dictionary, axis: Vector3) -> float:
	var basis: Basis = b["basis"]
	var half: Vector3 = b["half"]
	return half.x * absf(axis.dot(basis.x)) \
		+ half.y * absf(axis.dot(basis.y)) \
		+ half.z * absf(axis.dot(basis.z))

## OBB-OBB 穿透深度（SAT 15 轴）；分离返回 0。
static func obb_penetration(a: Dictionary, b: Dictionary) -> float:
	var axes: Array = []
	var ba: Basis = a["basis"]
	var bb: Basis = b["basis"]
	for v in [ba.x, ba.y, ba.z, bb.x, bb.y, bb.z]:
		axes.append((v as Vector3).normalized())
	for va in [ba.x, ba.y, ba.z]:
		for vb in [bb.x, bb.y, bb.z]:
			var cr: Vector3 = (va as Vector3).cross(vb as Vector3)
			if cr.length() > 1e-4:
				axes.append(cr.normalized())
	var d: Vector3 = (b["center"] as Vector3) - (a["center"] as Vector3)
	var best := 1e9
	for ax in axes:
		var dist := absf(d.dot(ax as Vector3))
		var pen := _radius(a, ax) + _radius(b, ax) - dist
		if pen < 0.0:
			return 0.0
		best = minf(best, pen)
	return best

static func _cell_of(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / CELL), floori(p.y / CELL),
		floori(p.z / CELL))

## boxes: body_manager.collect_unit_boxes() 的输出。
## 返回跨体/同体分别的最大穿透、>0.02m 对数与明细（前若干）、
## 地面沉陷最大值、实际 SAT 检查对数（证明非全扫）。
static func audit(boxes: Array) -> Dictionary:
	var aabbs: Array = []
	for b in boxes:
		aabbs.append(_box_aabb(b))
	var grid: Dictionary = {}
	for i in boxes.size():
		var key := _cell_of(boxes[i]["center"])
		if not grid.has(key):
			grid[key] = []
		(grid[key] as Array).append(i)
	var checked := 0
	var max_cross := 0.0
	var max_intra := 0.0
	var max_family := 0.0
	var over_cross: Array = []
	var over_intra: Array = []
	var over_family: Array = []
	for i in boxes.size():
		var ci := _cell_of(boxes[i]["center"])
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					var key := Vector3i(ci.x + dx, ci.y + dy, ci.z + dz)
					if not grid.has(key):
						continue
					for j in grid[key]:
						if int(j) <= i:
							continue
						if not _aabb_overlap(aabbs[i], aabbs[j]):
							continue
						checked += 1
						var pen := obb_penetration(boxes[i], boxes[j])
						if pen <= 0.0:
							continue
						var same := String(boxes[i]["body"]) == String(boxes[j]["body"])
						# 碰撞族：带永久兄弟例外的姊妹体（同父裂分）
						# 互不碰撞，其盒交叠与同体同样是构造性的，
						# 单列 family 账，不进跨体主判据（阶段三先例）
						var fam_i := String(boxes[i].get("family", boxes[i]["body"]))
						var fam_j := String(boxes[j].get("family", boxes[j]["body"]))
						var entry := {"a": String(boxes[i]["key"]),
							"b": String(boxes[j]["key"]),
							"depth": snappedf(pen, 0.001)}
						if same:
							max_intra = maxf(max_intra, pen)
							if pen > 0.02:
								over_intra.append(entry)
						elif fam_i == fam_j:
							max_family = maxf(max_family, pen)
							if pen > 0.02:
								over_family.append(entry)
						else:
							max_cross = maxf(max_cross, pen)
							if pen > 0.02:
								over_cross.append(entry)
	over_cross.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["depth"]) > float(b["depth"]))
	over_family.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["depth"]) > float(b["depth"]))
	over_intra.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["depth"]) > float(b["depth"]))
	# 地面沉陷：盒 8 角点最低 y
	var max_sink := 0.0
	var sink_over := 0
	var sink_top: Array = []
	for b in boxes:
		var basis: Basis = b["basis"]
		var half: Vector3 = b["half"]
		var c: Vector3 = b["center"]
		var mn := 1e9
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					var p := c + basis * Vector3(sx * half.x, sy * half.y,
						sz * half.z)
					mn = minf(mn, p.y)
		if mn < 0.0:
			max_sink = maxf(max_sink, -mn)
			if -mn > 0.02:
				sink_over += 1
				sink_top.append({"key": String(b["key"]),
					"body": String(b["body"]),
					"depth": snappedf(-mn, 0.001),
					"center": c})
	sink_top.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["depth"]) > float(b["depth"]))
	return {"boxes": boxes.size(), "pairs_checked_sat": checked,
		"max_cross_m": snappedf(max_cross, 0.001),
		"max_intra_m": snappedf(max_intra, 0.001),
		"max_family_m": snappedf(max_family, 0.001),
		"over002_cross": over_cross.size(), "over_cross_top": over_cross.slice(0, 8),
		"over002_family": over_family.size(), "over_family_top": over_family.slice(0, 8),
		"over002_intra": over_intra.size(), "over_intra_top": over_intra.slice(0, 8),
		"ground_sink_max_m": snappedf(max_sink, 0.001),
		"ground_sink_over002": sink_over,
		"ground_sink_top": sink_top.slice(0, 8)}
