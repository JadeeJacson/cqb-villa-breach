extends SceneTree
## 素材库整表冒烟（一次性）：逐帧造一件，量外接盒/三角面/灯/Body/meta。
## 逐帧的意义：运行期报错只会打断**那一件**，不会像一次性循环那样把后面的全吃掉。
## 跑法：../engines/godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/probe_props_build.gd

const Props = preload("res://scripts/props/props_lib.gd")
const Tex = preload("res://scripts/props/props_tex.gd")
const M = preload("res://scripts/props/props_mat.gd")
const G = preload("res://scripts/props/props_geo.gd")

var _keys: Array = []
var _i := 0
var _fails := 0
var _tris := 0
var _t0 := 0
var _done_printed := false


func _initialize() -> void:
	_keys = Props.keys()
	_t0 = Time.get_ticks_msec()
	print("整表 ", _keys.size(), " 个规格")


func _process(_d: float) -> bool:
	if _i >= _keys.size():
		if not _done_printed:
			_done_printed = true
			print("件数=", _keys.size(), " 失败=", _fails, " 三角合计=", _tris,
				" 耗时=", Time.get_ticks_msec() - _t0, "ms")
			print("贴图条目=", Tex.cached_count(), " 材质条目=", M.mat_count())
			quit(_fails)
		return true
	var k := String(_keys[_i])
	_i += 1
	_one(k)
	return false


func _one(k: String) -> void:
	var d: Dictionary = Props.info(k)
	var t := Time.get_ticks_msec()
	var n: Node3D = Props.make(k, {"size": 64})
	if n == null:
		_fails += 1
		print("[FAIL] ", k, " make 返回 null")
		return
	root.add_child(n)
	var b := G.bounds(n)
	var tris := G.tri_count(n)
	_tris += tris
	var declared: Vector3 = d["size"]
	var dt := Time.get_ticks_msec() - t
	var probs: Array = []
	var warns: Array = []
	if tris <= 0:
		probs.append("没有三角面")
	if tris > int(d["tris"]) * 2:
		probs.append("超预算 %d>%d" % [tris, int(d["tris"]) * 2])
	var sw := maxf(b.size.x, b.size.z)
	var sd := maxf(declared.x, declared.z)
	# 外接盒只约束**碰撞盒**（=声明尺寸），视觉件比它胖是正常的（软包外凸、地毯流苏、
	# 窗台板、书立到搁板上方），所以这里是 warn 不是 fail —— 别把它当判据放宽。
	if sw > sd * 1.4 + 0.03:
		warns.append("宽 %.2f 超声明 %.2f" % [sw, sd])
	if b.size.y > declared.y * 1.4 + 0.06:
		warns.append("高 %.2f 超声明 %.2f" % [b.size.y, declared.y])
	var anchor := String(d["anchor"])
	if anchor == "floor" and b.position.y < -0.05:
		probs.append("floor 锚点却沉到地下 %.2f" % b.position.y)
	if anchor == "ceiling" and b.size.y < declared.y * 0.6:
		probs.append("ceiling 锚点总高只有 %.2f，声明 %.2f" % [b.size.y, declared.y])
	if anchor == "surface" and b.position.y < -0.05:
		probs.append("surface 锚点沉到台面以下")
	var lights := Props.lights_in(n)
	if bool(d.get("light", false)) and lights.is_empty():
		probs.append("声明会发光但没有灯")
	if bool(d.get("body", false)) and n.get_node_or_null("Body") == null:
		probs.append("声明有碰撞却没有 Body")
	for l in lights:
		if not (l as Node).is_in_group("villa_lights"):
			probs.append("灯没进 villa_lights 组")
	if n.get_meta("prop", "") != k:
		probs.append("meta prop 没写对")
	var msg := "OK  " if probs.is_empty() else "[FAIL]"
	if not probs.is_empty():
		_fails += 1
	var tail := " | ".join(probs)
	if warns.size() > 0:
		tail += ("  " if tail != "" else "") + "(warn: " + " | ".join(warns) + ")"
	print("%s %-22s 件=%4d 三角=%5d 盒=%s 声明=%s 灯=%d %4dms %s" % [msg, k,
		_count(n), tris, _v3(b.size), _v3(declared), lights.size(), dt, tail])
	root.remove_child(n)
	n.free()


func _count(n: Node) -> int:
	var c := 0
	for ch in n.get_children():
		c += 1 + _count(ch)
	return c


func _v3(v: Vector3) -> String:
	return "%.2fx%.2fx%.2f" % [v.x, v.y, v.z]
