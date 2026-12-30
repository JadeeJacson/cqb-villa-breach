class_name HorrorDirector
extends RefCounted
## 《零号频道》剧本导演：数据驱动的触发器表（data/horror/channel_zero.json 的 events）。
## trigger（enter_room/pickup/interact/power）命中且 requires 全部达成才触发；
## actions 里 power/flag/herald/screen/screens_all/chapter_complete 为内建动作，
## 其余（subtitle/lighting/sound/spawn_shadow）转发 action_sink（可空，空则丢弃）。
## 检查点兜底：enter_checkpoint 把目标章之前所有章节的 critical 事件强制补发。
## 本类只管事件编排，不碰场景节点；进程真值在 HorrorProgression，屏幕真值在 HorrorScreens。

signal events_changed

var action_sink: Callable

var _data: Dictionary
var _progression: HorrorProgression
var _screens: HorrorScreens
var _events: Array = []
var _chapter_order: Array = []
var _fired: Dictionary = {}
var _executing: Dictionary = {}
var _completed: Array = []
var _power_depth: int = 0
var _batch: Array = []
var _batch_depth: int = 0

func _init(data: Dictionary, progression: HorrorProgression, screens: HorrorScreens) -> void:
	_data = data
	_progression = progression
	_screens = screens
	_events = data.get("events", [])
	for row in data.get("chapters", []):
		if row is Dictionary:
			_chapter_order.append(String(row.get("id", "")))

func enter_room(room: String) -> Array:
	return notify("enter_room", room)

func notify(kind: String, key: String) -> Array:
	var top := _batch_depth == 0
	if top:
		_batch = []
	_batch_depth += 1
	_notify_internal(kind, key)
	_batch_depth -= 1
	return _batch.duplicate()

func _notify_internal(kind: String, key: String) -> void:
	for row in _events:
		if not (row is Dictionary):
			continue
		var ev: Dictionary = row
		var id := String(ev.get("id", ""))
		if id == "" or _fired.has(id) or _executing.has(id):
			continue
		var trigger: Dictionary = ev.get("trigger", {})
		if String(trigger.get("kind", "")) != kind or String(trigger.get("key", "")) != key:
			continue
		if not _requires_met(ev):
			continue
		_fire_event(ev)

func _requires_met(ev: Dictionary) -> bool:
	if _progression == null:
		return false
	for req in ev.get("requires", []):
		if not _progression.is_achieved(String(req)):
			return false
	return true

func _fire_event(ev: Dictionary) -> void:
	var id := String(ev.get("id", ""))
	# 先记 fired 再执行 actions：actions 内的链式 notify 不会把自己重新触发。
	_fired[id] = true
	_executing[id] = true
	if not _batch.has(id):
		_batch.append(id)
	for row in ev.get("actions", []):
		if row is Dictionary:
			_execute_action(row, id)
	_executing.erase(id)
	events_changed.emit()

func _execute_action(action: Dictionary, event_id: String) -> void:
	match String(action.get("type", "")):
		"power":
			var node := String(action.get("node", ""))
			if node != "" and _progression != null:
				_progression.achieve(node)
				# power 链只允许一层：被 power 触发的事件若再带 power，只达成不再转发。
				if _power_depth < 1:
					_power_depth += 1
					notify("power", node)
					_power_depth -= 1
		"flag":
			var flag_id := String(action.get("id", ""))
			if flag_id != "" and _progression != null:
				_progression.achieve(flag_id)
		"herald":
			if _screens != null:
				var payload: Variant = action.get("payload", {})
				_screens.submit_herald(String(action.get("room", "")), payload if payload is Dictionary else {})
		"screen":
			if _screens != null:
				_screens.set_screen(String(action.get("screen", "")), String(action.get("state", "")))
		"screens_all":
			if _screens != null:
				_screens.set_all(String(action.get("state", "")))
		"chapter_complete":
			var chapter := String(action.get("chapter", ""))
			if chapter != "" and not _completed.has(chapter):
				_completed.append(chapter)
		_:
			if action_sink.is_valid():
				action_sink.call(action.duplicate(true), event_id)

func advance(dt: float) -> Array:
	if _screens == null:
		return []
	return _screens.advance(dt)

func enter_checkpoint(chapter: String) -> Array:
	var target := _chapter_order.find(chapter)
	if target <= 0:
		return []
	var forced: Array = []
	var top := _batch_depth == 0
	if top:
		_batch = []
	_batch_depth += 1
	for row in _events:
		if not (row is Dictionary):
			continue
		var ev: Dictionary = row
		var id := String(ev.get("id", ""))
		if id == "" or _fired.has(id) or _executing.has(id):
			continue
		if not bool(ev.get("critical", false)):
			continue
		var ev_chapter_at := _chapter_order.find(String(ev.get("chapter", "")))
		if ev_chapter_at < 0 or ev_chapter_at >= target:
			continue
		_fire_event(ev)
		forced.append(id)
	_batch_depth -= 1
	return forced

func has_fired(id: String) -> bool:
	return _fired.has(id)


## 抓获回滚（M5 留案兑现）：已发事件表整体换回快照，与 progression.restore
## 同语义——整体替换不做增量合并。必须与 achieved/consumed 同点回卷：
## achieved 回滚而 fired 不回滚 = 关键节点（合闸/拾枪）成就丢了、事件永不重发、
## requires 永不满足 = 章节链卡死（2026-11-14 发现的留案缺口）。
func restore_fired(ids: Array) -> void:
	_fired.clear()
	for id in ids:
		var s := str(id)
		if not s.is_empty():
			_fired[s] = true
	events_changed.emit()

func fired() -> Array:
	var out: Array = _fired.keys()
	out.sort()
	return out

func has_completed(chapter: String) -> bool:
	return _completed.has(chapter)

func completed_chapters() -> Array:
	return _completed.duplicate()
