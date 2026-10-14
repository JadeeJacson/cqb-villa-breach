extends Node
const Definition = preload("res://scripts/world/level_definition.gd")
var checks := 0
var failures := 0

func _ok(condition: bool, label: String) -> void:
    checks += 1
    if not condition:
        failures += 1
    print("  OK   " if condition else "[FAIL] ", label)

func _rejected(source: Variant, prefix: String, label: String) -> void:
    var result := Definition.parse(source)
    var matched := false
    for error in result.get("errors", []):
        if String(error).begins_with(prefix):
            matched = true
    _ok(not result.ok and matched and not result.has("definition"), label)

func _ready() -> void:
    var sample := Definition.read("res://data/levels/m0_room_stair.json")
    var villa := Definition.read("res://data/levels/villa_blueprint.json")
    _ok(sample.ok, "technical sample authoring data is structurally valid")
    _ok(villa.ok, "villa blueprint is structurally valid, not a navigation certificate")
    if not sample.ok or not villa.ok:
        print(sample.get("errors", []), villa.get("errors", []))
        _finish()
        return
    var def: RefCounted = sample.definition
    var planned: RefCounted = villa.definition
    _ok(def.rooms.size() == 4 and planned.rooms.size() == 25, "all declared spaces loaded, not only the first row")
    _ok(planned.portals.size() == 29, "all villa connectors indexed")
    _ok(def.locate(Vector3(0, 0, 4)).room_id == "sample.room", "local FOOT coordinate locates room")
    _ok(def.locate(Vector3(3, 0, 4)).room_id == "sample.corridor", "corridor has independent stable identity")
    _ok(def.locate(Vector3(5.3, 3.2, -0.8)).room_id == "sample.upper", "upper landing located by foot elevation")
    _ok(def.locate(Vector3(0, 1.6, 4)).status == "outside", "eye coordinates cannot masquerade as foot coordinates")
    _ok(def.locate(Vector3(2, 0, 4)).status == "ambiguous", "shared room boundary is explicit, not first-array-wins")
    _ok(def.locate(Vector3(5.3, 1.6, 3.2)).status == "connector", "authored stair volume has explicit connector identity")
    _ok(def.locate(Vector3(50, 0, 50)).status == "outside", "unknown space is not silently an outdoor room")
    _ok(def.locate(Vector3(INF, 0, 0)).status == "invalid_input", "nonfinite query rejected")
    _ok(def.room_path("sample.room", "sample.upper") == ["sample.room", "sample.corridor", "sample.lower", "sample.upper"], "graph route spans portal and stair")
    _ok(def.room_path("sample.upper", "sample.room").size() == 4, "bidirectional connectors allow return")
    _ok(def.room_path("sample.room", "sample.upper", ["p.sample_door"]).is_empty(), "blocked door disconnects graph, not merely a label")
    _ok(def.room_path("unknown", "sample.room").is_empty(), "unknown origin does not snap to nearest room")
    _ok(def.room_path("sample.room", "sample.room") == ["sample.room"], "valid zero-distance graph query")
    for route in planned.data.routes:
        var a: Dictionary = planned.anchors[route.from]
        var b: Dictionary = planned.anchors[route.to]
        _ok(not planned.room_path(a.room, b.room).is_empty(), "blueprint graph only: " + route.id)
    var base: Dictionary = def.data.duplicate(true)
    _rejected([], "root_not_object", "non-object root rejected")
    var d := base.duplicate(true)
    d.version = 99
    _rejected(d, "unsupported_version", "unknown schema version rejected")
    d = base.duplicate(true)
    d.coordinate_system.up = "Z"
    _rejected(d, "coordinate_system", "unconverted Blender coordinates rejected")
    d = base.duplicate(true)
    d.coordinate_system.unit = "centimetre"
    _rejected(d, "coordinate_system", "wrong scale convention rejected")
    d = base.duplicate(true)
    d.floors[1].elevation = 0.1
    _rejected(d, "floor: ambiguous_elevations", "near-identical floor heights cannot silently overlap semantic bands")
    d = base.duplicate(true)
    d.status = "done_because_tests_green"
    _rejected(d, "invalid_status", "invented completion state rejected")
    d = base.duplicate(true)
    d.profile.height = true
    _rejected(d, "profile: invalid_height", "boolean is not a numeric capsule height")
    d = base.duplicate(true)
    d.profile.radius = 0
    _rejected(d, "profile: invalid_capsule", "zero capsule rejected")
    d = base.duplicate(true)
    d.profile.nav_height = 1.75
    _rejected(d, "profile: navigation_smaller_than_actor", "1.75 m navigation cannot prove 1.8 m body fit")
    d = base.duplicate(true)
    d.profile.nav_radius = 0.25
    _rejected(d, "profile: navigation_smaller_than_actor", "navigation radius cannot be smaller than real capsule")
    d = base.duplicate(true)
    d.profile.cell_size = 0
    _rejected(d, "profile: invalid_voxel_or_slope", "zero voxel size rejected")
    d = base.duplicate(true)
    d.rooms.append(d.rooms[0].duplicate(true))
    _rejected(d, "rooms: duplicate_id", "duplicate room ID rejected")
    d = base.duplicate(true)
    d.rooms[0].id = "Localized Room Name"
    _rejected(d, "rooms[", "display label cannot accidentally become unstable identity")
    d = base.duplicate(true)
    d.rooms[0].floor = "unknown"
    _rejected(d, "room: unknown_floor", "unknown floor rejected")
    d = base.duplicate(true)
    d.rooms[0].bounds = [0, 0, 0, 1]
    _rejected(d, "room: empty_bounds", "empty room footprint rejected")
    d = base.duplicate(true)
    d.rooms[0].bounds[1] = 3
    _rejected(d, "room: overlapping_bounds", "positive-area overlap does not become array-order room ownership")
    d = base.duplicate(true)
    d.portals[0].from = "missing"
    _rejected(d, "portal: invalid_rooms", "dangling door room reference rejected")
    d = base.duplicate(true)
    d.portals[0].to = d.portals[0].from
    _rejected(d, "portal: invalid_rooms", "self-portal rejected")
    d = base.duplicate(true)
    d.portals[0].width = 0.6
    _rejected(d, "portal: actor_cannot_fit_dimensions", "door narrower than capsule diameter rejected")
    d = base.duplicate(true)
    d.portals[0].height = 1.76
    _rejected(d, "portal: actor_cannot_fit_dimensions", "too-low authored door rejected")
    d = base.duplicate(true)
    d.portals[0].start = [100, 0, 100]
    _rejected(d, "portal: endpoints_outside_declared_rooms", "door side point must belong to its declared room")
    d = base.duplicate(true)
    d.portals[0].kind = "stairs"
    _rejected(d, "portal: inconsistent_floor_transition", "same-floor door cannot silently become a staircase")
    d = base.duplicate(true)
    d.portals[2].kind = "opening"
    _rejected(d, "portal: inconsistent_floor_transition", "cross-floor transition must be explicit")
    d = base.duplicate(true)
    d.portals[0].bidirectional = "true"
    _rejected(d, "portal: invalid_kind_or_direction", "text is not a direction flag")
    d = base.duplicate(true)
    d.anchors[0].room = "missing"
    _rejected(d, "anchor: invalid_room_or_position", "anchor cannot refer to missing room")
    d = base.duplicate(true)
    d.anchors[0].position = [9, 0, 9]
    _rejected(d, "anchor: outside_room", "anchor cannot float outside declared space")
    d = base.duplicate(true)
    d.anchors[0].facing = [0, 0, 0]
    _rejected(d, "anchor: facing_not_horizontal_unit", "zero facing rejected")
    d = base.duplicate(true)
    d.anchors[0].facing = [0, 1, 0]
    _rejected(d, "anchor: facing_not_horizontal_unit", "vertical guard-facing rejected")
    d = base.duplicate(true)
    d.anchors[0].role = "always_teleport_enemy_here"
    _rejected(d, "anchor: invalid_role", "unknown behavior role rejected")
    d = base.duplicate(true)
    d.routes[0].to = "missing"
    _rejected(d, "route: unknown_anchor", "critical route cannot target absent anchor")
    d = base.duplicate(true)
    d.routes.append(d.routes[0].duplicate(true))
    _rejected(d, "route: duplicate_id", "duplicate critical route rejected")
    d = base.duplicate(true)
    d.portals[0].bidirectional = false
    d.routes = [{"id": "route.reverse", "from": "probe.corridor", "to": "probe.room"}]
    _rejected(d, "route: disconnected_graph", "one-way portal cannot certify reverse critical route")
    var missing := Definition.read("res://data/levels/does_not_exist.json")
    _ok(not missing.ok and not missing.has("definition"), "missing data fails explicitly, without fallback")
    d = base.duplicate(true)
    d.rooms[0].label = "重新命名显示文本"
    var renamed := Definition.parse(d)
    _ok(renamed.ok and renamed.definition.room_path("sample.room", "sample.upper").size() == 4, "translation does not alter graph identity")
    d.rooms[0].bounds[0] = -100
    _ok(def.rooms["sample.room"].bounds[0] == -4, "parsed definition owns a deep copy of authoring input")
    d = base.duplicate(true)
    var other: Dictionary = d.portals[2].duplicate(true)
    other.id = "p.second_stair"
    d.portals.append(other)
    var overlapping := Definition.parse(d)
    _ok(overlapping.ok and overlapping.definition.locate(Vector3(5.3, 1.6, 3.2)).status == "ambiguous",
        "overlapping connector volumes do not use first-array-wins either")
    _finish()

func _finish() -> void:
    print("[LEVEL-DEFINITION] checks=%d failed=%d" % [checks, failures])
    get_tree().quit(mini(failures, 1))
