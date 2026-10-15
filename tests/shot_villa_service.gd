extends Node3D
## Native renderer inspection; output frames are evidence, not FPS certification.
const Builder = preload("res://scripts/world/villa_service_builder.gd")
const Base = preload("res://scripts/world/villa_living_builder.gd")
var actor: Player
func _ready() -> void:
    _run.call_deferred()
func _run() -> void:
    var output := "user://villa-service-shots"
    var args := OS.get_cmdline_user_args()
    if args.size() == 2 and args[0] == "--output-dir":
        output = args[1]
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
    var shots := [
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
        var policy: Dictionary = Builder.apply_quality(sample.environment,sample.lights,row[3])
        Base.set_practicals(sample,row[4])
        actor.flashlight.visible = row[5]
        actor.global_position = row[1]-Vector3.UP*1.62
        actor.cam.global_position = row[1]
        actor.cam.look_at(row[2],Vector3.UP)
        for _settle in 8:
            await RenderingServer.frame_post_draw
        var image := get_viewport().get_texture().get_image()
        var path: String = output.path_join(row[0]+".png")
        var error := image.save_png(path)
        print("[SERVICE-SHOT] ",row[0]," code=",error," size=",image.get_size())
        records.append({"id":row[0],"file":row[0]+".png","save_error":error,"width":image.get_width(),"height":image.get_height(),
            "position":str(row[1]),"target":str(row[2]),"low":row[3],"practicals":row[4],"flashlight":row[5],"lighting_policy":policy})
        if error != OK:
            get_tree().quit(1)
            return
    var file := FileAccess.open(output.path_join("captures.json"),FileAccess.WRITE)
    file.store_string(JSON.stringify({"engine":Engine.get_version_info(),"adapter":RenderingServer.get_video_adapter_name(),
        "method":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"shots":records},"  ")+"\n")
    file.close()
    AudioManager.stop_all()
    await get_tree().process_frame
    get_tree().quit()
