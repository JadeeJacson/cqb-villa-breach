extends Node
## Export three real, material-bound furniture prototypes into a neutral studio.
const Builder := preload("res://scripts/world/villa_living_builder.gd")

func _ready() -> void:
    var args := OS.get_cmdline_user_args()
    if args.size() != 1:
        get_tree().quit(2); return
    var spec := Builder._json(Builder.SPEC)
    var assets := Builder._resources(spec)
    if not assets.ok:
        push_error(str(assets)); get_tree().quit(1); return
    var registry := Builder._materials(assets.scenes, spec.material_bindings)
    if not registry.ok:
        push_error(str(registry)); get_tree().quit(1); return
    var plot := Node3D.new()
    plot.name = "StoneFurnitureStudio"
    add_child(plot)
    for key in ["coffee_table", "side_table", "sideboard"]:
        var item: Node3D = assets.scenes[key].instantiate()
        plot.add_child(item)
        Builder._apply_materials(item, registry.shared, {})
        match key:
            "coffee_table": item.position = Vector3(-.18, 0, .48)
            "side_table": item.position = Vector3(1.08, 0, .35)
            "sideboard": item.position = Vector3(-.22, 0, -.68)
    var doc := GLTFDocument.new()
    var state := GLTFState.new()
    var error := doc.append_from_scene(plot, state)
    if error == OK:
        error = doc.write_to_filesystem(state, args[0])
    print("Stone furniture export: ", error_string(error))
    plot.free()
    get_tree().quit(int(error != OK))
