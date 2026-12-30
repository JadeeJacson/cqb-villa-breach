extends Node3D
const Room = preload("res://scripts/world/villa_rooms/batch1_builder.gd")
var room: Node3D
var camera: Camera3D
var output := "user://bedroom-shots"
func _ready() -> void:
    if DisplayServer.get_name() == "headless":
        push_error("Native rendered screenshots require a real renderer")
        get_tree().quit(2)
        return
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
    DirAccess.make_dir_recursive_absolute(output)
    room=Room.new()
    add_child(room)
    for i in 300:
        if room.ready_for_actors:break
        await get_tree().physics_frame
    if not room.ready_for_actors:
        get_tree().quit(3)
        return
    camera=Camera3D.new()
    camera.fov=76
    add_child(camera)
    camera.make_current()
    room.door.swing_open(Vector3(5.2,3.4,-3.8))
    camera.position=Vector3(5.25,5.02,-6.4)
    camera.look_at(Vector3(2.8,4.25,-9.15))
    await shot("01_bed_balanced")
    room.set_quality("Low")
    await shot("02_bed_low")
    room.set_quality("Balanced")
    camera.position=Vector3(5.35,5.10,-9.65)
    camera.look_at(Vector3(2.3,4.25,-6.1))
    await shot("03_wardrobe_desk_door")
    camera.position=Vector3(1.3,5.10,-6.1)
    camera.look_at(Vector3(4.3,4.8,-9.3))
    await shot("04_window_desk_lamps")
    camera.position=Vector3(5.25,5.02,-6.4)
    camera.look_at(Vector3(2.8,4.25,-9.15))
    room.set_lamps(false)
    await shot("05_lamps_off")
    # Real production flashlight; no replacement cone or diagnostic fill light.
    var p:=Player.new()
    p.position=Vector3(5.2,3.4,-5.85)
    add_child(p)
    p.set_physics_process(false)
    p.set_process(false)
    p._yaw=atan2(-(2.8-5.2),-(-9.15+5.85))
    p.rotation.y=p._yaw
    # Camera's actual flashlight follows this camera transform in the fixture.
    p.cam.global_transform=camera.global_transform
    p.flashlight.visible=true
    p.flashlight_on=true
    # Hide only QA viewmodel presentation overlay, not weapon scripts/assets.
    for child in p.weapon_mgr.vm.get_children():
        if child is CanvasLayer:child.visible=false
    camera.make_current()
    await shot("06_production_flashlight")
    p.queue_free()
    print("NATIVE_ROOM_SHOTS_OK renderer=",RenderingServer.get_video_adapter_name())
    get_tree().quit()
func shot(label: String) -> void:
    for i in 6:await get_tree().process_frame
    await RenderingServer.frame_post_draw
    var image:=get_viewport().get_texture().get_image()
    var code:=image.save_png(output.path_join(label+".png"))
    print("SHOT ",label," exit=",code," resolution=",image.get_size())
