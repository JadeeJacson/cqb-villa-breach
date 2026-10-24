extends Node
var output:="user://"
func snap(name:String)->void:
    for i in 5:await get_tree().process_frame
    await RenderingServer.frame_post_draw
    var save_error := get_window().get_texture().get_image().save_png(output+"/"+name+".png")
    if save_error != OK:
        push_error("Cannot save capture: %s" % name)
        get_tree().quit(1)
func _ready()->void:
    var win:=get_window();win.size=Vector2i(1280,720);win.content_scale_size=Vector2i(1280,720)
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--out="):output=arg.substr(6)
    var directory_error := DirAccess.make_dir_recursive_absolute(output)
    if directory_error != OK:
        push_error("Cannot create capture output: %s" % output)
        get_tree().quit(1)
        return
    var menu:=MainMenu.new();add_child(menu);await snap("release-main-menu");menu.queue_free();await get_tree().process_frame
    var selection:=preload("res://scenes/dev/motel_ring_select.tscn").instantiate();add_child(selection)
    await snap("release-selection");win.size=Vector2i(960,640);win.content_scale_size=Vector2i(960,640);await snap("release-selection-small")
    win.size=Vector2i(390,844);win.content_scale_size=Vector2i(390,844)
    selection.actions[0].grab_focus();await snap("release-selection-phone")
    selection.back.grab_focus();await snap("release-selection-phone-back")
    win.size=Vector2i(320,568);win.content_scale_size=Vector2i(320,568)
    selection.actions[0].grab_focus();await snap("release-selection-narrow")
    selection.queue_free();await get_tree().process_frame
    win.size=Vector2i(1440,1000);win.content_scale_size=Vector2i(1440,1000)
    GameState.level_variant=1
    var world:=preload("res://scenes/dev/motel_ring_preview.tscn").instantiate();add_child(world)
    world.hud.visible=false;world.update_view(1);await snap("release-cutaway-f1")
    world.update_view(2);await snap("release-cutaway-f2")
    world.update_view(0);world.explorer.set_physics_process(false)
    world.explorer.position=Vector3(-7.1,0,-8.2);world.camera.look_at(Vector3(-9.4,1.1,-10));await snap("release-room101")
    world.explorer.position=Vector3(-9.6,0,-11.45);world.camera.look_at(Vector3(-8.8,1,-12.65));await snap("release-bath101")
    world.explorer.position=Vector3(0,0,3.2);world.camera.look_at(Vector3(-3.5,1.1,-2));await snap("release-courtyard")
    world.queue_free();await get_tree().process_frame
    GameState.level_variant=0
    world=preload("res://scenes/dev/motel_ring_preview.tscn").instantiate();add_child(world);world.hud.visible=false;world.update_view(0);world.explorer.set_physics_process(false)
    world.explorer.position=Vector3(-5,0,17);world.camera.look_at(Vector3(0,2.5,13));await snap("release-exterior-night")
    world.queue_free();AudioManager.stop_all();Effects.level_root=null
    for i in 4:await get_tree().process_frame
    print("[MOTEL-RELEASE-CAPTURE-COMPLETE] views=12; real native renderer; not combat or performance approval")
    get_tree().quit()
