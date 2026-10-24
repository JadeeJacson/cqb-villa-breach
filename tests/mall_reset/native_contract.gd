extends SceneTree
const Definition = preload("res://scripts/world/level_definition.gd")
func _initialize() -> void:
    var checks := 0
    var failed := 0
    var parsed: Dictionary = Definition.read("res://mall.level.json")
    checks += 1
    if not parsed.ok:
        failed += 1
        print("FAIL native_contract: ",parsed.errors)
    else:
        var definition: RefCounted = parsed.definition
        for route in definition.data.routes:
            checks += 1
            if definition.room_path(definition.anchors[route.from].room,definition.anchors[route.to].room).is_empty(): failed += 1
        var bad: Dictionary = definition.data.duplicate(true)
        bad.rooms[0].bounds = [0,0,0,0]
        checks += 1
        if Definition.parse(bad).ok: failed += 1
        bad = definition.data.duplicate(true)
        bad.portals[0].width = 0.1
        checks += 1
        if Definition.parse(bad).ok: failed += 1
        bad = definition.data.duplicate(true)
        bad.anchors[0].position[1] += 4.0
        checks += 1
        if Definition.parse(bad).ok: failed += 1
        for anchor in definition.data.anchors:
            checks += 1
            var found: Dictionary = definition.locate(Definition.vec3(anchor.position))
            if found.status != "room" or found.room_id != anchor.room: failed += 1
    print("MALL_NATIVE_CONTRACT_COMPLETE checks=%d failed=%d" % [checks,failed])
    quit(1 if failed else 0)
