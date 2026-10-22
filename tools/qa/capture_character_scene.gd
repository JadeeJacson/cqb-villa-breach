extends SceneTree
## Capture existing real-engine preview scenes; no synthesized motion or posing.
## Render every sixth fixed physics frame. Run with --disable-render-loop.
var frame := 0
var output := ""
func _initialize() -> void:
    output = OS.get_environment("CHARACTER_CAPTURE_DIR")
    if output.is_empty() or not output.is_absolute_path():
        push_error("CHARACTER_CAPTURE_DIR must be an absolute output path"); quit(1); return
    root.size = Vector2i(960, 640)
    root.content_scale_size = Vector2i(960, 640)
    DirAccess.make_dir_recursive_absolute(output)
    run.call_deferred()
func run() -> void:
    var path := OS.get_environment("CHARACTER_CAPTURE_SCENE")
    if not path.begins_with("res://tests/character_") or not path.ends_with(".tscn"):
        push_error("Expected a character test preview scene"); quit(1); return
    var packed: PackedScene = load(path)
    if packed == null: quit(1); return
    var scene := packed.instantiate()
    root.add_child(scene); current_scene = scene
    while is_instance_valid(scene):
        await physics_frame
        if frame % 6 == 0:
            RenderingServer.force_draw(false)
            var image := root.get_texture().get_image()
            if image.is_empty(): push_error("Empty actual-engine frame"); quit(1); return
            image.save_png(output.path_join("frame-%04d.png" % (frame / 6)))
        frame += 1
        if frame >= 2400: push_error("Preview did not terminate within 40 simulated seconds"); quit(1); return
