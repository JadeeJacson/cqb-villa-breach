class_name CollapseBondGraph
extends RefCounted

## 涌现倒塌 · 碎片键图（纯数据，阶段六新增）。
## 结构图在碎片粒度的邻接关系：碎片为节点、几何相邻为键。
## 数据由生成器写入建筑 JSON 的 bonds 表（[a, b, strength]，
## strength 为接触尺度代理量：同面 Voronoi 相邻按共享边尺度、
## 跨构件按 AABB 交叠体积的 2/3 次幂——相对量，只用于连带脱离
## 与断口归属的相对比较，不进任何力学公式）。
##
## 本模块只回答「谁和谁相连、键多强」，不判定失效、不碰节点。
## 截面/单元级的力学账仍归 structure_graph + load_monitor；
## 本图与它们平行，互不依赖。

var _adj: Dictionary = {}       # fid -> {fid: strength}
var bond_count := 0

func setup(structure: Dictionary) -> void:
	_adj.clear()
	bond_count = 0
	if not structure.has("bonds"):
		return
	for b in structure["bonds"]:
		var a := int(b[0])
		var c := int(b[1])
		var s := float(b[2])
		if not _adj.has(a):
			_adj[a] = {}
		if not _adj.has(c):
			_adj[c] = {}
		_adj[a][c] = s
		_adj[c][a] = s
		bond_count += 1

func neighbors(fid: int) -> Array:
	var d: Dictionary = _adj.get(fid, {})
	return d.keys()

func strength(a: int, b: int) -> float:
	var d: Dictionary = _adj.get(a, {})
	return float(d.get(b, 0.0))

## 与给定集合的键强总和（断口归属判定用：碎片更倾向于留在
## 与自己键联系更强的一侧）。
func strength_to(fid: int, others: Dictionary) -> float:
	var d: Dictionary = _adj.get(fid, {})
	var t := 0.0
	for k in d.keys():
		if others.has(k):
			t += float(d[k])
	return t
