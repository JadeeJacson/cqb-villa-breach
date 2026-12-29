extends Node
## The review exports the real dining group from its authored level placements.
const Builder := preload("res://scripts/world/villa_living_builder.gd")

func _ready() -> void:
    var args := OS.get_cmdline_user_args()
    if args.size() != 1:
        get_tree().quit(2)
        return
    var spec := Builder._json(Builder.SPEC)
    var assets := Builder._resources(spec)
    if not assets.ok:
        push_error(str(assets)); get_tree().quit(1); return
    var materials := Builder._materials(assets.scenes, spec.material_bindings)
    if not materials.ok:
        push_error(str(materials)); get_tree().quit(1); return
    var group := Node3D.new()
    group.name = "DiningReview"
    add_child(group)
    var placed := 0
    for row in spec.instances:
        if row.asset not in ["dining_table", "dining_chair", "dining_props"]:
            continue
        var item: Node3D = assets.scenes[row.asset].instantiate()
        group.add_child(item)
        item.position = Vector3(row.position[0]-3.2, row.position[1], row.position[2]-.2)
        item.rotation.y = deg_to_rad(float(row.yaw_degrees))
        Builder._apply_materials(item, materials.shared, {})
        placed += 1
    var doc := GLTFDocument.new()
    var state := GLTFState.new()
    var err := doc.append_from_scene(group, state)
    if err == OK and placed == 8:
        err = doc.write_to_filesystem(state, args[0])
    print("DINING_REVIEW placements=", placed, " result=", error_string(err))
    group.free()
    get_tree().quit(int(err != OK or placed != 8))
