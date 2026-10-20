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
    lab.state_label.text="STATIC / thumb to upper edge / rear rail at lower frame"
    for node in lab.get_children():
        if node is CanvasLayer and node.layer==10:node.visible=OS.get_environment("CQB_SUPPORT_REVIEW_HUD")=="1"
    await process_frame;await RenderingServer.frame_post_draw;await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_png(dir+"/first-person.png")
    var points={"rail_rear":Vector3(0,.1021,.048),"rail_last_tooth":Vector3(0,.1066,.0409),"front_sight":Vector3(0,.09,-.4965),"muzzle":Vector3(0,.054,-.4965)}
    var projected={}
    for key in points:
        var p:Vector2=lab.vm_camera.unproject_position(view.weapon.to_global(points[key]))/Vector2(lab.vm_camera.get_viewport().size)
        projected[key]=[p.x,p.y]
    var direction:Vector2=lab.vm_camera.unproject_position(lab.vm_camera.global_position-view.weapon.global_basis.z*1000.0)/Vector2(lab.vm_camera.get_viewport().size)
    projected["barrel_direction_vanishing"]=[direction.x,direction.y]
    FileAccess.open(dir+"/framing.json",FileAccess.WRITE).store_string(JSON.stringify({"viewport":[1280,720],"fov_degrees":lab.vm_camera.fov,"projected_normalized":projected,"scope":"actual lab Camera3D projection; visibility separately inspected in screenshot"},"  "))
    print("SUPPORT_REVIEW_DONE ",JSON.stringify({"solver_failures":view.solver_failures,"contact_error":view.contact_error}))
    quit(0)
