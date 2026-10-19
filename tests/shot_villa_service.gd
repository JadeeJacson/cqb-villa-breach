extends Node3D
## Native renderer inspection; output frames are evidence, not FPS certification.
const Builder = preload("res://scripts/world/villa_service_builder.gd")
const Base = preload("res://scripts/world/villa_living_builder.gd")
var actor: Player
var qa_camera: Camera3D
func _ready() -> void:
    _run.call_deferred()
func _run() -> void:
    var output := "user://villa-service-shots"
    var args := OS.get_cmdline_user_args()
    var shot_filter := PackedStringArray()
    for index in range(0, args.size(), 2):
        if index + 1 >= args.size():
            push_error("capture options require values")
            get_tree().quit(2)
            return
        if args[index] == "--output-dir":
            output = args[index + 1]
        elif args[index] == "--shot-filter":
            shot_filter = args[index + 1].split(",")
        else:
            push_error("unknown capture option: " + args[index])
            get_tree().quit(2)
            return
    DirAccess.make_dir_recursive_absolute(output)
    var sample: Dictionary = Builder.create(self)
    if not sample.ok:
        push_error(sample.error)
        get_tree().quit(1)
        return
    for door in sample.doors.values():
        door.restore_to(door.global_position,Door.FULL_ANGLE,1)
    actor = Player.new()
    add_child(actor)
    actor.set_physics_process(false)
    actor.set_process(false)
    # Freeze only the QA camera's dynamic FOV controller; production actors stay unchanged.
    actor.weapon_mgr.set_process(false)
    # Scene-art capture only: omit the production viewmodel overlay, not its assets.
    actor.weapon_mgr.vm.set_process(false)
    actor.weapon_mgr.vm.vm_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
    for child in actor.weapon_mgr.vm.get_children():
        if child is CanvasLayer:
            child.visible = false
    qa_camera = Camera3D.new()
    qa_camera.fov = 75.0
    qa_camera.near = actor.cam.near
    qa_camera.far = actor.cam.far
    qa_camera.cull_mask = actor.cam.cull_mask
    add_child(qa_camera)
    actor.flashlight.reparent(qa_camera, false)
    qa_camera.make_current()
    var shots := [
        ["floor_lamp_balanced",Vector3(-7.1,1.62,1.3),Vector3(-6.35,1.75,.15),false,true,false],
        ["floor_lamp_low",Vector3(-7.1,1.62,1.3),Vector3(-6.35,1.75,.15),true,true,false],
        ["entry_balanced",Vector3(-1.2,1.62,6.1),Vector3(-3.4,2.25,6.55),false,true,false],
        ["entry_low",Vector3(-1.2,1.62,6.1),Vector3(-3.4,2.25,6.55),true,true,false],
        ["gallery_balanced",Vector3(3,1.62,5.0),Vector3(2.75,2.5,7.65),false,true,false],
        ["gallery_low",Vector3(3,1.62,5.0),Vector3(2.75,2.5,7.65),true,true,false],
        ["stair_a_balanced",Vector3(7.4,1.7,3.6),Vector3(8.72,2.05,2.6),false,true,false],
        ["stair_b_low",Vector3(7.1,3.5,.5),Vector3(8.72,4.1,-.1),true,true,false],
        ["garden_balanced",Vector3(-9.6,1.6,3.8),Vector3(-8.0,1.5,3.9),false,true,false],
        ["kitchen_balanced",Vector3(1.5,1.62,-3.9),Vector3(3.6,1.25,-6.0),false,true,false],
        ["kitchen_low",Vector3(1.5,1.62,-3.9),Vector3(3.6,1.25,-6.0),true,true,false],
        ["kitchen_dark",Vector3(1.5,1.62,-3.9),Vector3(3.6,1.25,-6.0),false,false,false],
        ["kitchen_torch",Vector3(1.5,1.62,-3.9),Vector3(3.6,1.25,-6.0),false,false,true],
        ["utility_balanced",Vector3(7.5,1.62,-7.7),Vector3(8.0,1.3,-9.4),false,true,false],
        ["garage_balanced",Vector3(1.6,1.62,-8.1),Vector3(4.25,1.15,-11.8),false,true,false],
        ["sink_balanced",Vector3(2.0,1.62,-3.8),Vector3(.46,1.05,-5.1),false,true,false],
        ["upper_hall_repro",Vector3(3.5,5.02,-3.65),Vector3(3.5,4.6,-5.0),false,true,false],
        ["living_balanced",Vector3(-7.7,1.62,4.7),Vector3(-4.2,1.3,1.5),false,true,false],
        ["living_low",Vector3(-7.7,1.62,4.7),Vector3(-4.2,1.3,1.5),true,true,false],
        ["living_balanced_return",Vector3(-7.7,1.62,4.7),Vector3(-4.2,1.3,1.5),false,true,false],
        ["living_torch",Vector3(-7.7,1.62,4.7),Vector3(-4.2,1.3,1.5),true,false,true],
        ["upper_sconce_balanced",Vector3(7.5,5.02,-3.2),Vector3(7.5,5.6,-4.7),false,true,false],
        ["upper_sconce_low",Vector3(7.5,5.02,-3.2),Vector3(7.5,5.6,-4.7),true,true,false],
        ["upper_sconce_balanced_return",Vector3(7.5,5.02,-3.2),Vector3(7.5,5.6,-4.7),false,true,false],
        ["upper_sconce_rear",Vector3(7.5,5.02,-6.0),Vector3(7.5,5.1,-4.7),true,true,false],
        ["upper_gallery_balanced",Vector3(3.0,5.02,-3.2),Vector3(3.0,5.6,-4.6),false,true,false],
        ["upper_gallery_low",Vector3(3.0,5.02,-3.2),Vector3(3.0,5.6,-4.6),true,true,false],
        ["upper_gallery_balanced_return",Vector3(3.0,5.02,-3.2),Vector3(3.0,5.6,-4.6),false,true,false],
        ["upper_gallery_rear",Vector3(3.0,5.02,-6.0),Vector3(3.0,5.1,-4.6),true,true,false],
    ]
    var records: Array = []
    for row in shots:
        if not shot_filter.is_empty() and row[0] not in shot_filter:
            continue
        var policy: Dictionary = Builder.apply_quality(sample.environment,sample.lights,row[3])
        Base.set_practicals(sample,row[4])
        actor.flashlight.visible = row[5]
        actor.global_position = row[1]-Vector3.UP*1.62
        qa_camera.global_position = row[1]
        qa_camera.look_at(row[2],Vector3.UP)
        var intended_transform: Transform3D = qa_camera.global_transform
        await get_tree().create_timer(0.4).timeout
        for _settle in 12:
            await RenderingServer.frame_post_draw
        if not qa_camera.global_transform.is_equal_approx(intended_transform) or not is_equal_approx(qa_camera.fov, 75.0):
            push_error("capture camera drift: " + row[0])
            get_tree().quit(3)
            return
        var image := get_viewport().get_texture().get_image()
        var path: String = output.path_join(row[0]+".png")
        var error := image.save_png(path)
        print("[SERVICE-SHOT] ",row[0]," code=",error," size=",image.get_size())
        records.append({"id":row[0],"file":row[0]+".png","save_error":error,"width":image.get_width(),"height":image.get_height(),
            "position":str(row[1]),"target":str(row[2]),"low":row[3],"practicals":row[4],"flashlight":row[5],"lighting_policy":policy,"camera_fov":qa_camera.fov,"actual_position":str(actor.cam.global_position),"actual_transform":str(qa_camera.global_transform),"camera_drift_rejected":true,"capture_mode":"dedicated_scene_art_camera_production_flashlight_no_weapon_overlay","active_camera_matches":get_viewport().get_camera_3d() == qa_camera})
        if error != OK:
            get_tree().quit(1)
            return
    if records.is_empty() or (not shot_filter.is_empty() and records.size() != shot_filter.size()):
        push_error("capture filter did not match every requested shot")
        get_tree().quit(2)
        return
    var file := FileAccess.open(output.path_join("captures.json"),FileAccess.WRITE)
    file.store_string(JSON.stringify({"engine":Engine.get_version_info(),"adapter":RenderingServer.get_video_adapter_name(),
        "method":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"shots":records},"  ")+"\n")
    file.close()
    AudioManager.stop_all()
    await get_tree().process_frame
    get_tree().quit()
