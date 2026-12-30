extends SceneTree
## Pure policy coverage; this does not instantiate or certify a complete map.
const Launch = preload("res://scripts/flow/mission_launch.gd")
var checks := 0
var failed := 0

func check(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("[FAIL] " + label)

func _initialize() -> void:
    var built: Dictionary = Launch.capture(0, 0, 1, 0, 20261023)
    check(Launch.valid(built), "captured selection valid")
    check(not Launch.requires_rebuild(built, built.duplicate()), "equal values, not object identity")
    check(Launch.decide(built, built, true, true, false, false) == Launch.START, "unchanged world fast path")
    check(Launch.decide(built, built, true, true, false, true) == Launch.REBUILD, "daily always reseeds world")
    for field in Launch.FIELDS:
        var selected: Dictionary = built.duplicate()
        selected[field] += 1
        check(Launch.requires_rebuild(built, selected), "dirty field " + field)
        check(Launch.decide(built, selected, true, true, false, false) == Launch.REBUILD, "rebuild " + field)
        check(not Launch.requires_rebuild(built, built), "snapshot not mutated " + field)
        selected[field] = built[field]
        check(Launch.decide(built, selected, true, true, false, false) == Launch.START, "changed back " + field)
        var missing: Dictionary = built.duplicate()
        missing.erase(field)
        check(not Launch.valid(missing), "missing field rejected " + field)
        check(Launch.requires_rebuild(missing, built), "missing prepared forces rebuild " + field)
        check(Launch.decide(built, missing, true, true, false, false) == Launch.REJECT, "bad selection not launched " + field)
        var bad: Dictionary = built.duplicate()
        bad[field] = "1"
        check(not Launch.valid(bad), "string field rejected " + field)
        bad[field] = true
        check(not Launch.valid(bad), "bool is not int " + field)
    for daily in [false, true]:
        check(Launch.decide(built, built, false, true, false, daily) == Launch.REJECT, "not ready")
        check(Launch.decide(built, built, true, false, false, daily) == Launch.REJECT, "not menu")
        check(Launch.decide(built, built, true, true, true, daily) == Launch.REJECT, "double click")
    check(Launch.decide({}, built, true, true, false, false) == Launch.REBUILD, "old caller no snapshot")
    var swapped := built.duplicate()
    swapped.profile = "other"
    check(Launch.requires_rebuild(built, swapped), "actor profile affects a prepared world")
    var runtime_only: Dictionary = built.duplicate()
    runtime_only["fov"] = 90.0
    runtime_only["with_buddy"] = true
    runtime_only["loadout"] = ["ak", "m870", "p17"]
    check(not Launch.requires_rebuild(built, runtime_only), "player-only settings do not rebuild map")
    print("[MISSION-LAUNCH] checks=%d failed=%d" % [checks, failed])
    quit(1 if failed else 0)
