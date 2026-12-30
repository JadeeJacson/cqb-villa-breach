class_name HorrorProgression
extends RefCounted
## 《零号频道》进程系统（纯逻辑）：成就标记 + 电力/门禁进程表。
## 数据来自 data/horror/channel_zero.json：gate 的 requires 全部 achieved 才解锁；
## initially_unlocked 的门初始即开；act4 模式下带 act4_lock 的门强制锁闭
## （同一张进程表正反两用，见设计文档 3.3）。不依赖 SceneTree / 节点。

signal progress_changed

var _gates: Dictionary = {}
var _achieved: Dictionary = {}
var _act4: bool = false


func _init(data: Dictionary) -> void:
	for g in data.get("gates", []):
		if g is Dictionary:
			var gate_id := str(g.get("id", ""))
			if not gate_id.is_empty():
				_gates[gate_id] = g


## 记下一个已达成的进程标记（电力节点 id / 磁带 id / flag id 等，同一命名空间）。
func achieve(id: String) -> void:
	if id.is_empty() or _achieved.has(id):
		return
	_achieved[id] = true
	progress_changed.emit()


func is_achieved(id: String) -> bool:
	return bool(_achieved.get(id, false))


## 全部已达成标记，按字典序排序返回。
func achieved() -> Array:
	var out: Array = _achieved.keys()
	out.sort()
	return out


## 门是否解锁：未知 gate 一律 false（不刷错误日志）。
## act4_lock 的门在 act4 模式下优先于 initially_unlocked 与 requires 强制锁闭；
## 例外（M3 act4 反转表）：带 requires_act4 的门在 act4 下改按该表求值——
## act4_lock 退化为「默认反锁」，表内条件达成即反转开门（如 gate_server：
## 正篇靠电力开，act4 里要先切断总控才开——同一张表正反两用）。
func gate_unlocked(gate_id: String) -> bool:
	if not _gates.has(gate_id):
		return false
	var gate: Dictionary = _gates[gate_id]
	if _act4 and gate.has("requires_act4"):
		for req in gate.get("requires_act4", []):
			if not is_achieved(str(req)):
				return false
		return true
	if _act4 and bool(gate.get("act4_lock", false)):
		return false
	if bool(gate.get("initially_unlocked", false)):
		return true
	for req in gate.get("requires", []):
		if not is_achieved(str(req)):
			return false
	return true


## 当前解锁的 door 类 gate 对应的真实 portal id（level 数据的门 id），排序返回。
## stair 类 gate 没有 portal，不进此表。
func unlocked_portals() -> Array:
	var out: Array = []
	for gate_id in _gates.keys():
		var gate: Dictionary = _gates[gate_id]
		if str(gate.get("kind", "")) != "door":
			continue
		if not gate_unlocked(gate_id):
			continue
		var portal := str(gate.get("portal", ""))
		if not portal.is_empty():
			out.append(portal)
	out.sort()
	return out


## 第四章（下行）模式：节目接管电力，act4_lock 的门按进程表反向锁闭。
func set_act4_mode(on: bool) -> void:
	_act4 = on


func act4_mode() -> bool:
	return _act4


## 回滚到某份 achieved 集合（存档点恢复用，M2 抓获规则）：整体替换，不做增量合并。
func restore(achieved_list: Array, act4: bool = false) -> void:
	_achieved.clear()
	for id in achieved_list:
		var s := str(id)
		if not s.is_empty():
			_achieved[s] = true
	_act4 = act4
	progress_changed.emit()


## 存档 / 调试用快照：{achieved: [...], act4: bool, gates: {gate_id: unlocked}}。
func snapshot() -> Dictionary:
	var gates: Dictionary = {}
	var ids: Array = _gates.keys()
	ids.sort()
	for gate_id in ids:
		gates[gate_id] = gate_unlocked(gate_id)
	return {"achieved": achieved(), "act4": _act4, "gates": gates}
