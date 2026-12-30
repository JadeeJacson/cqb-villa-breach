extends Node
## 主线别墅软墙作用域持有者（墙体破坏丰富化切片 H）。
## 复用 freight 已验证的接线口径：claim BreachWiring 独占本局破坏接线，
## 面板几何变化→整批提交后重烘所属导航区→breach_opened 广播。
## breach_opened 点亮整套丰富化系统：守方按动静重新布防（enemy）、
## 破洞相机震动（player）、声音沿新洞口传播（rooms/hears，同房间墙自然跳过）。
## 离场 release 自己的作用域，不碰 freight 等其它地图。

const BreachWiring = preload("res://scripts/destruction/breach_wiring.gd")

var _nav: NavigationRegion3D = null
var _panels: Array = []
var _rebake_pending := false
var _rebake_dirty := false
var _opened: Dictionary = {}   # panel instance_id -> 是否已广播过 breach_opened


func setup(nav: NavigationRegion3D) -> void:
	_nav = nav
	BreachWiring.claim(self)


func add_panel(panel: Node3D, room_a: String, room_b: String) -> void:
	_panels.append({"panel": panel, "a": room_a, "b": room_b})
	panel.geometry_changed.connect(_on_geometry_changed.bind(panel))


func _on_geometry_changed(_rev: int, panel: Node3D) -> void:
	# 几何提交后请求重烘（导航要等到碎块原子替换完成，与 freight 同一口径）。
	_rebake_dirty = true
	if _rebake_pending:
		return
	_rebake_pending = true
	_request_rebake.call_deferred()
	# 首次真的炸开缺口 → 广播破洞（守方重新布防 + 相机震动 + 声音传播）。
	var pid := panel.get_instance_id()
	if _opened.has(pid):
		return
	if float(panel.ledger().missing_area) <= 0.0:
		return
	_opened[pid] = true
	var rec := _find(panel)
	var pos: Vector3 = panel.global_position + Vector3.UP * 1.2
	# 两侧不同房间才登记成声音开口边（同房间的隔断墙不制造跨房声音通路）。
	if rec.is_empty() or rec.a == rec.b:
		EventBus.breach_opened.emit(pos)
	else:
		BreachWiring.register_opening(rec.a, rec.b, pos)


func _find(panel: Node3D) -> Dictionary:
	for rec in _panels:
		if rec["panel"] == panel:
			return rec
	return {}


func _request_rebake() -> void:
	_rebake_pending = false
	# 等所有面板的碎块原子提交完再烘（有面板还在 pending 就下一帧再试）。
	for rec in _panels:
		var p: Node3D = rec["panel"]
		if is_instance_valid(p) and int(p.geometry_revision) != int(p.committed_revision):
			_request_rebake.call_deferred()
			return
	if _rebake_dirty and is_instance_valid(_nav):
		BreachWiring.request_rebake(_nav)
	_rebake_dirty = false


func _exit_tree() -> void:
	BreachWiring.release(self)
