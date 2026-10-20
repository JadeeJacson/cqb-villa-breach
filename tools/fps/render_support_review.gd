extends SceneTree
## Static actual first-person frame plus fixed hand inspection angles. Motion intentionally off.
var view
func _initialize() -> void:call_deferred("run")
func run() -> void:
    var dir:=OS.get_environment("CQB_SUPPORT_REVIEW_OUT")
    DirAccess.make_dir_recursive_absolute(dir)
    var lab=load("res://scenes/labs/fps_ak_reload_lab.tscn").instantiate()
    root.add_child(lab)
    lab.set_process(false);lab.set_process_unhandled_input(false)
    view=lab.view;view.motion_strength=0.0;view.sample(0.0);lab.sync_camera(Vector3.ZERO)
    lab.state_label.text="STATIC CONTACT / motion off / closer, higher hip presentation"
    await process_frame;await RenderingServer.frame_post_draw;await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_png(dir+"/first-person.png")
    print("SUPPORT_REVIEW_DONE ",JSON.stringify({"solver_failures":view.solver_failures,"contact_error":view.contact_error}))
    quit(0)
