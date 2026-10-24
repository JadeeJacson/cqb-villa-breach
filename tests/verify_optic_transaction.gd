extends SceneTree
var checks := 0
var failures: Array[String] = []
func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok: failures.append(label)
func _initialize() -> void:
    call_deferred("run")
func run() -> void:
    var families := OS.get_cmdline_user_args()
    if families.is_empty(): families = PackedStringArray(["br01", "cs01"])
    for family in families:
        var loader = load("res://scripts/weapons/labs/cs01_candidate_asset.gd" if family == "cs01" else "res://scripts/weapons/labs/realistic_weapon_asset.gd")
        var result: Dictionary = loader.instantiate_checked(family)
        check(result.get("root") != null, family+" assembled")
        if result.get("root") == null: continue
        var gun: Node3D = result.root
        root.add_child(gun)
        var selected: Dictionary = loader.set_optic(gun,"sq01_frameless")
        check(selected.failures.is_empty(),family+" initial actual shared optic")
        var previous: Node3D = selected.node
        var socket: Node3D = loader.find_named(gun,"WPN_OpticSocket")
        var saved_transform: Transform3D = previous.transform
        socket.name="TemporarilyMissingSocket"
        var rejected: Dictionary = loader.set_optic(gun,"sq02_thinframe")
        check(not rejected.failures.is_empty(),family+" missing socket rejected")
        check(is_instance_valid(previous),family+" rejected change retains old optic")
        check(is_instance_valid(previous) and loader.find_named(gun,"WPN_OpticAttachment")==previous,family+" old attachment still owned")
        check(is_instance_valid(previous) and previous.transform==saved_transform,family+" rejected change preserves transform")
        socket.name="WPN_OpticSocket"
        gun.free()
    print("OPTIC_TRANSACTION_DONE ",JSON.stringify({"checks":checks,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
