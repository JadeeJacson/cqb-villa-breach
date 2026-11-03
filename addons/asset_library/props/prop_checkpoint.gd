class_name PropCheckpoint
extends RefCounted
## Local prop checkpoints, not a game inventory/quest save system.
## Re-track the same stable IDs after rebuilding a room, then apply the JSON-decoded data.
var _nodes: Dictionary = {}
var _slots: Dictionary = {}
var _openables: Dictionary = {}
func track(id: String, node: Node3D) -> bool:
	if id.is_empty() or _nodes.has(id) or node == null or not node.is_inside_tree():
		return false
	_nodes[id] = weakref(node)
	var slots := {}
	var openables := {}
	for child in node.find_children("*", "", true, false):
		if child is PropPickup:
			slots["pickup-%d" % slots.size()] = weakref(child)
		elif child is PropOpenable:
			openables["part-%d" % openables.size()] = weakref(child)
	_slots[id] = slots
	_openables[id] = openables
	return true

func capture() -> Dictionary:
	var data := {"version": 1, "props": {}}
	for id in _nodes:
		var node: Node3D = _nodes[id].get_ref()
		if node == null or node.is_queued_for_deletion():
			data.props[id] = {"alive": false}
			continue
		var row := {"alive": true, "kind": String(node.get_meta("prop_kind", "")), "openables": {}, "missing_slots": []}
		if node is PropReactiveBody:
			row["body"] = node.snapshot()
		for path in _openables[id]:
			var child: PropOpenable = _openables[id][path].get_ref()
			if child != null:
				row.openables[path] = {"open": child.is_open, "locked": child.locked, "ever_opened": child.ever_opened, "progress": child.progress()}
		for path in _slots[id]:
			var slot: Node = _slots[id][path].get_ref()
			if slot == null or slot.is_queued_for_deletion():
				row.missing_slots.append(path)
		data.props[id] = row
	return data

func apply(data: Dictionary) -> Dictionary:
	var report := {"restored": 0, "removed": 0, "errors": []}
	if data.get("version", 0) != 1 or not data.get("props", null) is Dictionary:
		report.errors.append("invalid checkpoint version/data")
		return report
	for id in data.props:
		var node: Node3D = _nodes[id].get_ref() if _nodes.has(id) else null
		var row: Variant = data.props[id]
		if node == null or not row is Dictionary or not node.is_inside_tree():
			report.errors.append(str(id) + ": missing tracked node / invalid row")
			continue
		if not row.get("alive", true):
			node.queue_free()
			report.removed += 1
			continue
		if row.get("kind", "") != String(node.get_meta("prop_kind", "")):
			report.errors.append(str(id) + ": kind mismatch")
			continue
		if node is PropReactiveBody and (not row.get("body", null) is Dictionary or not node.restore(row.body)):
			report.errors.append(str(id) + ": invalid body state")
			continue
		for path in row.get("openables", {}):
			var part: PropOpenable = _openables[id][path].get_ref() if _openables[id].has(path) else null
			if part == null:
				report.errors.append(str(id) + ": missing openable")
				continue
			var state: Dictionary = row.openables[path]
			var progress := float(state.get("progress", 0.0))
			if not is_finite(progress):
				report.errors.append(str(id) + ": invalid progress")
				continue
			# Restore silently: no first-open loot/score/audio event is emitted.
			part.locked = bool(state.get("locked", false))
			part.is_open = bool(state.get("open", false))
			part.ever_opened = bool(state.get("ever_opened", false))
			part._t = clampf(progress, 0.0, 1.0)
			part._physics_process(0.0)
			part.set_physics_process(not is_equal_approx(part._t, 1.0 if part.is_open else 0.0))
		for path in row.get("missing_slots", []):
			if not _slots[id].has(path):
				report.errors.append(str(id) + ": untracked slot")
				continue
			var slot: Node = _slots[id][path].get_ref()
			if slot != null:
				slot.queue_free()
		report.restored += 1
	return report
