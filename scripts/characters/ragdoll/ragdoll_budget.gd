extends RefCounted
## Scene-owned budget: no global singleton or cross-level retained character references.
var limit := 6
var _entries: Array[WeakRef] = []
func admit(ragdoll: Node) -> bool:
    if not is_instance_valid(ragdoll) or ragdoll.get("state") != "simulating" or limit < 1:
        return false
    var retained: Array[WeakRef] = []
    for entry in _entries:
        var current = entry.get_ref()
        if is_instance_valid(current) and current.get("state") == "simulating":
            if current == ragdoll:
                return false
            retained.append(entry)
    _entries = retained
    while _entries.size() >= limit:
        var oldest = _entries.pop_front().get_ref()
        if is_instance_valid(oldest):
            oldest.freeze("budget_forced")
    _entries.append(weakref(ragdoll))
    return true
func active_count() -> int:
    var total := 0
    for entry in _entries:
        var current = entry.get_ref()
        if is_instance_valid(current) and current.get("state") == "simulating":
            total += 1
    return total
