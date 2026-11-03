extends RefCounted
class_name ClassroomNavStitcher
## 孤岛缝合器（全分量 MST 式）：bake 后对 NavigationMesh 做连通分量分析，
## 对每一对"相邻"（高度差 ≤3.7m、顶点水平距 ≤4m、连线 raycast 层1 无墙）
## 的分量建 bidirectional NavigationLink3D，并用并查集保证每个分量最终
## 彼此可达。
##
## 背景：教学楼由 ~1.2 万个静态盒拼成，recast 在共边平接/窄缝处把 nav
## 切成大量分量（塔南段每层一岛、每间 2F+ 教室一个岛、屋顶碎片等）。
## 只缝"岛→主岛"不够：2F 教室岛的近邻是 2F 走廊 comp（非主岛），且
## 主岛（1F）与其高度差超一层——必须按全分量近邻图缝合。
##
## 支撑物分类（2026-11-03 map_audit 结账补）：原规则只看几何邻近，结果
## 课桌/自行车架/灌木/实验台的顶面碎片也被链进主导航（NPC 路径可能爬
## 家具），而草坪等地面碎片被低矮花坛沿的射线遮挡漏链。现按分量顶点
## 向下射线命中的支撑体名分类：家具/植被顶分量一律不建链；地面类分量
## 之间标准射线被挡时，允许多试一次 +0.55m 高度射线（跨可跨步的低沿）。

const MAX_HEIGHT_DIFF := 3.7
const MAX_HORIZONTAL := 4.0
const MIN_ISLE_POLYS := 2
const RAY_MASK := 1
## 支撑体名含以下片段者，其顶面碎片不建链（家具/植被顶）
const NON_LINK_SUPPORT := ["Desk", "Chair", "Bike", "Shrub", "Tree", "Lab_",
	"Bench", "Barrow", "Pc", "Fw"]
## 支撑体名含以下片段者为地面/楼板类（跨低沿放行只对两边都是此类时生效）
const GROUND_SUPPORT := ["Site_", "Slab_", "Floor"]
const CLS_UNKNOWN := 0
const CLS_GROUND := 1
const CLS_FURNITURE := 2


## 分量支撑分类：抽样顶点向下打射线（静态盒各有具名 StaticBody3D，
## 名为「<盒名>_SH」），按命中名投票。家具票 >= 地面票且 >0 判家具顶；
## 地面票占优判地面；其余（墙顶、楼梯坡面等）判未知，保持原有行为。
static func _support_class(space: PhysicsDirectSpaceState3D, pts: Array) -> int:
	var votes := [0, 0, 0]
	var n := pts.size()
	var samples := mini(6, n)
	for s in samples:
		var p: Vector3 = pts[int(float(s) * float(n) / float(samples))]
		var q := PhysicsRayQueryParameters3D.create(
			p + Vector3(0, 0.25, 0), p - Vector3(0, 0.85, 0), RAY_MASK)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var nm := String(hit.collider.name).trim_suffix("_SH")
		var cls := CLS_UNKNOWN
		for pat in NON_LINK_SUPPORT:
			if nm.contains(pat):
				cls = CLS_FURNITURE
				break
		if cls == CLS_UNKNOWN:
			for pat in GROUND_SUPPORT:
				if nm.contains(pat):
					cls = CLS_GROUND
					break
		votes[cls] += 1
	if votes[CLS_FURNITURE] > 0 and votes[CLS_FURNITURE] >= votes[CLS_GROUND]:
		return CLS_FURNITURE
	if votes[CLS_GROUND] > votes[CLS_FURNITURE]:
		return CLS_GROUND
	return CLS_UNKNOWN


static func stitch(nav: NavigationRegion3D, world: Node3D) -> int:
	var nm: NavigationMesh = nav.navigation_mesh
	var verts := nm.get_vertices()
	var polys: Array = []
	for i in nm.get_polygon_count():
		polys.append(nm.get_polygon(i))
	if polys.is_empty():
		return 0
	var xf: Transform3D = nav.global_transform

	# ---- 并查集：共享边的 polygon 合并成分量 ----
	var parent: Array = []
	parent.resize(polys.size())
	for i in polys.size():
		parent[i] = i
	var edges := {}
	for pi in polys.size():
		var poly: PackedInt32Array = polys[pi]
		var n := poly.size()
		for k in n:
			var a: int = poly[k]
			var b: int = poly[(k + 1) % n]
			var key := Vector2i(mini(a, b), maxi(a, b))
			if edges.has(key):
				var other: int = edges[key]
				var ra := pi
				while parent[ra] != ra:
					parent[ra] = parent[parent[ra]]
					ra = parent[ra]
				var rb := other
				while parent[rb] != rb:
					parent[rb] = parent[parent[rb]]
					rb = parent[rb]
				if ra != rb:
					parent[ra] = rb
			else:
				edges[key] = pi
	var comps := {}
	for pi in polys.size():
		var r := pi
		while parent[r] != r:
			parent[r] = parent[parent[r]]
			r = parent[r]
		if not comps.has(r):
			comps[r] = []
		comps[r].append(pi)

	# ---- 分量数据：顶点（世界坐标）+ AABB；按 poly 数降序 ----
	var order: Array = []
	for root in comps:
		var isle: Array = comps[root]
		if isle.size() < MIN_ISLE_POLYS:
			continue
		var pts: Array = []
		var y_lo := INF
		var y_hi := -INF
		var x_lo := INF
		var x_hi := -INF
		var z_lo := INF
		var z_hi := -INF
		for pi in isle:
			for vi in polys[pi]:
				var w: Vector3 = xf * verts[vi]
				pts.append(w)
				y_lo = minf(y_lo, w.y)
				y_hi = maxf(y_hi, w.y)
				x_lo = minf(x_lo, w.x)
				x_hi = maxf(x_hi, w.x)
				z_lo = minf(z_lo, w.z)
				z_hi = maxf(z_hi, w.z)
		order.append({"pts": pts, "y0": y_lo, "y1": y_hi,
			"x0": x_lo, "x1": x_hi, "z0": z_lo, "z1": z_hi})
	order.sort_custom(func(a, b): return a.pts.size() > b.pts.size())

	# ---- 分量两两缝合：AABB 快筛 → 顶点级最近对 → raycast → link ----
	# comp 序号即并查集槽位；越早处理（越大）越可能成为"宿主"。
	var cparent: Array = []
	cparent.resize(order.size())
	for i in order.size():
		cparent[i] = i
	var cfind: Callable = func(x: int) -> int:
		var r := x
		while cparent[r] != r:
			cparent[r] = cparent[cparent[r]]
			r = cparent[r]
		return r
	var space := world.get_world_3d().direct_space_state
	var classes: Array = []
	for comp in order:
		classes.append(_support_class(space, comp.pts))
	var links := Node3D.new()
	links.name = "IslandStitchLinks"
	world.add_child(links)
	var built := 0
	for i in order.size():
		for j in range(i + 1, order.size()):
			var ri: int = cfind.call(i)
			var rj: int = cfind.call(j)
			if ri == rj:
				continue
			# 家具/植被顶碎片不建链（其顶面不是可站立面）
			if classes[i] == CLS_FURNITURE or classes[j] == CLS_FURNITURE:
				continue
			var A: Dictionary = order[i]
			var B: Dictionary = order[j]
			# AABB 快筛：y 带差、xz 间隙
			if absf(minf(A.y1, B.y1) - maxf(A.y0, B.y0)) > MAX_HEIGHT_DIFF \
					and minf(A.y1, B.y1) - maxf(A.y0, B.y0) > MAX_HEIGHT_DIFF:
				continue
			var yov: float = minf(A.y1, B.y1) - maxf(A.y0, B.y0)
			if yov < -MAX_HEIGHT_DIFF:
				continue
			var gap_x: float = maxf(A.x0 - B.x1, B.x0 - A.x1)
			var gap_z: float = maxf(A.z0 - B.z1, B.z0 - A.z1)
			var gap: float = maxf(gap_x, gap_z)
			if gap > MAX_HORIZONTAL:
				continue
			# 顶点级最近对
			var best_d := INF
			var pa := Vector3.INF
			var pb := Vector3.INF
			for va in A.pts:
				for vb in B.pts:
					var dy: float = absf(vb.y - va.y)
					if dy > MAX_HEIGHT_DIFF:
						continue
					var dh: float = Vector2(vb.x - va.x, vb.z - va.z).length()
					if dh > MAX_HORIZONTAL or dh < 0.05:
						continue
					var d: float = dy * 0.5 + dh
					if d < best_d:
						best_d = d
						pa = va
						pb = vb
			if best_d == INF:
				continue
			# 连线无墙（抬高 0.4 的水平线打静态层）
			var mid_y: float = (pa.y + pb.y) * 0.5 + 0.4
			var q := PhysicsRayQueryParameters3D.create(
				Vector3(pa.x, mid_y, pa.z), Vector3(pb.x, mid_y, pb.z),
				RAY_MASK)
			if not space.intersect_ray(q).is_empty():
				# 两边都是地面类时再试一次跨低沿：花坛沿/树池沿（≤0.55m）
				# 会挡住 +0.4 射线，但角色可跨步、碎片本该连通。
				var stepped := false
				if classes[i] == CLS_GROUND and classes[j] == CLS_GROUND:
					var hi_y: float = maxf(pa.y, pb.y) + 0.55
					var q2 := PhysicsRayQueryParameters3D.create(
						Vector3(pa.x, hi_y, pa.z), Vector3(pb.x, hi_y, pb.z),
						RAY_MASK)
					stepped = space.intersect_ray(q2).is_empty()
				if not stepped:
					continue
			var link := NavigationLink3D.new()
			link.name = "Stitch_%d" % built
			link.start_position = pa
			link.end_position = pb
			link.bidirectional = true
			links.add_child(link)
			cparent[cfind.call(i)] = cfind.call(j)
			built += 1
	return built
