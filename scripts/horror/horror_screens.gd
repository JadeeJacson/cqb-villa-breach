class_name HorrorScreens
extends RefCounted
## 《零号频道》广播屏幕系统（纯逻辑）：屏幕状态表 + 「预告」延迟队列。
## 屏幕分英雄屏（hero）/ 氛围屏（ambient）两级，初始状态均为 "off"（见设计文档 3.1）。
## 预告不是录像而是意图：submit_herald 提交后经 meta.herald_delay_sec（缺省 7 秒）
## 才由 advance() 到期交付；到期顺序按 due 升序、同 due 按提交序。
## 本类只管状态与时钟，不依赖 SceneTree / 节点，渲染由上层按状态表落地。

var _states: Dictionary = {}
var _tiers: Dictionary = {}
var _floors: Dictionary = {}
var _delay: float = 7.0
var _now: float = 0.0
var _queue: Array = []
var _seq: int = 0
## 无预告模式（M4）：开启后 submit_herald 不进队列（pending/advance 都看不见，
## 英雄屏卡也就永远切不到预告态），改记进 _suppressed 供 mode 轮询取走——
## mode 拿到「本来会有一次预告」这个事实后，按补偿冷却直接生成主播。
var heralds_suppressed: bool = false
var _suppressed: Array = []


func _init(data: Dictionary) -> void:
	var meta: Dictionary = data.get("meta", {})
	_delay = float(meta.get("herald_delay_sec", 7.0))
	for s in data.get("screens", []):
		if s is Dictionary:
			var screen_id := str(s.get("id", ""))
			if screen_id.is_empty():
				continue
			_states[screen_id] = "off"
			_tiers[screen_id] = str(s.get("tier", ""))
			_floors[screen_id] = str(s.get("floor", ""))


## 屏幕当前状态；未知 id 返回 ""。
func screen_state(id: String) -> String:
	return str(_states.get(id, ""))


## 设单块屏状态；未知 id 忽略。
func set_screen(id: String, state: String) -> void:
	if _states.has(id):
		_states[id] = state


## 全部屏幕（英雄屏 + 氛围屏）一起切状态，如午夜事件的 screens_all programme。
func set_all(state: String) -> void:
	for id in _states.keys():
		_states[id] = state


## 某层（"f1"/"f2"/"f3"）的英雄屏 id，排序返回。
func hero_screens_on_floor(floor_name: String) -> Array:
	var out: Array = []
	for id in _states.keys():
		if str(_tiers.get(id, "")) == "hero" and str(_floors.get(id, "")) == floor_name:
			out.append(id)
	out.sort()
	return out


## 提交一条预告：目标房间 + 任意 payload（如 {"figure": "anchor"}）。
## 到期时刻 = 当前内部时钟 + 预告延迟，交付前一直留在队列里。
## 无预告模式下不进队列：只记一笔被压掉的提交（take_suppressed 取走）。
func submit_herald(room: String, payload: Dictionary = {}) -> void:
	if heralds_suppressed:
		_suppressed.append({"room": room, "payload": payload.duplicate()})
		return
	_queue.append({
		"room": room,
		"payload": payload.duplicate(),
		"due": _now + _delay,
		"seq": _seq,
	})
	_seq += 1


## 取走全部被压掉的预告提交（无预告模式专用）：[{room, payload}]，取后清空。
func take_suppressed() -> Array:
	var out := _suppressed.duplicate()
	_suppressed.clear()
	return out


## 推进内部时钟 dt 秒，返回本次刚到期的预告 [{room, payload, due}]，
## 按 due 升序、同 due 按提交序；到期项随即出队，不会重复交付。
func advance(dt: float) -> Array:
	_now += dt
	var due_items: Array = []
	var remaining: Array = []
	for item in _queue:
		if float(item.get("due", 0.0)) <= _now:
			due_items.append(item)
		else:
			remaining.append(item)
	_queue = remaining
	due_items.sort_custom(_herald_order)
	return _public_items(due_items)


## 清空未到期队列（存档恢复时用：检查点强制补发旧章事件会顺带提交旧预告，
## 恢复完成后这些「过去的意图」不应再排队等着生成）。被压掉的提交一并清。
func clear_pending() -> void:
	_queue.clear()
	_suppressed.clear()


## 未到期队列快照 [{room, payload, due}]，顺序同 advance 的交付序。
func pending() -> Array:
	var items: Array = _queue.duplicate()
	items.sort_custom(_herald_order)
	return _public_items(items)


static func _herald_order(a: Dictionary, b: Dictionary) -> bool:
	var da := float(a.get("due", 0.0))
	var db := float(b.get("due", 0.0))
	if da != db:
		return da < db
	return int(a.get("seq", 0)) < int(b.get("seq", 0))


## 对外交付的预告不带内部提交序号。
func _public_items(items: Array) -> Array:
	var out: Array = []
	for item in items:
		out.append({
			"room": str(item.get("room", "")),
			"payload": item.get("payload", {}),
			"due": float(item.get("due", 0.0)),
		})
	return out
