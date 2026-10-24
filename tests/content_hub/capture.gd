extends Node
## Real engine UI captures, not offline mockups. Output outside project using --out=.
const Hub := preload("res://scripts/lab/lab_hub.gd")
const Menu := preload("res://scripts/ui/main_menu.gd")
var destination := "/tmp/content-hub-captures"
func _ready() -> void:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--out="): destination = arg.trim_prefix("--out=")
    DirAccess.make_dir_recursive_absolute(destination)
    var menu := Menu.new()
    add_child(menu)
    await shot("main-menu")
    menu._help_panel.visible = true
    await shot("menu-controls")
    menu._help_panel.visible = false
    menu._loadout_panel.visible = true
    await shot("menu-loadout")
    menu.queue_free()
    await get_tree().process_frame
    Engine.set_meta(Hub.META_FROM_GAME, true)
    var hub := Hub.new()
    add_child(hub)
    await shot("hub-featured")
    for category in ["weapons", "character", "maps", "systems", "archive"]:
        hub._select(category)
        await shot("hub-" + category)
    hub._select("weapons")
    hub._search.text = "CS01"
    hub._refresh()
    await shot("hub-search")
    hub._search.text = "missing-content-xyz"
    hub._refresh()
    await shot("hub-empty")
    hub.queue_free()
    await get_tree().process_frame
    print("[CONTENT-CAPTURE] done")
    AudioManager.request_quit()
func shot(label: String) -> void:
    for _i in range(5): await get_tree().process_frame
    await RenderingServer.frame_post_draw
    var error := get_viewport().get_texture().get_image().save_png(destination.path_join(label + ".png"))
    if error != OK:
        push_error("capture failed " + label)
    print("CAPTURE ", label, " error=", error, " renderer=", RenderingServer.get_video_adapter_name())
