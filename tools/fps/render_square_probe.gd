extends SceneTree
func _initialize() -> void:call_deferred("run")
func run() -> void:
    root.size=Vector2i(1280,720)
    var lab=load("res://scenes/labs/fps_ak_reddot_lab.tscn").instantiate();root.add_child(lab);lab.set_process(false)
    var dir=OS.get_environment("CQB_SQUARE_PROBE_DIR");DirAccess.make_dir_recursive_absolute(dir)
    for variant in [1,0]:
        lab.view.set_optic_variant(variant)
        for amount in [0.0,0.5,1.0]:
            lab.view.sample(amount);lab.sync_camera(Vector3.ZERO)
            lab.state_label.text="%s | phase %.2f | eye-lens %.1f mm | FOV75"%[lab.view.OPTIC_MODELS[variant],amount,lab.view.eye_distance()*1000]
            await process_frame
            await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png(dir+"/variant-%d-phase-%.1f.png"%[variant,amount])
    print("FPS_SQUARE_PROBE_DONE");quit(0)
