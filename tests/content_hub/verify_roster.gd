extends Node
const Roster := preload("res://scripts/weapons/labs/weapon_roster_lab.gd")
const Ui := preload("res://scripts/ui/ui_kit.gd")
var checks := 0
var failed := 0
func ok(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("FAIL ", label)
func _ready() -> void:
    var destination := ""
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--out="): destination = arg.trim_prefix("--out=")
    if not destination.is_empty(): DirAccess.make_dir_recursive_absolute(destination)
    var roster := Roster.new()
    add_child(roster)
    await get_tree().process_frame
    for family in ["ar", "ak", "smg", "shotgun", "br01", "cs01", "qbz"]:
        ok(roster.load_family(family), "loads real asset " + family)
        ok(roster.family == family and roster.model != null, "selected real family " + family)
        ok(roster.magazine == null if family == "shotgun" else roster.magazine != null, "supply type " + family)
        roster.set_out(true)
        roster.set_out(false)
        ok(not roster.out, "magazine reset " + family)
        for view in ["side", "hero", "well"]:
            roster.select_view(view)
            ok(roster.camera != null and roster.camera.current, "camera selected " + family + "/" + view)
        roster.select_view("hero")
        for _i in range(5): await get_tree().process_frame
        var issues := Ui.audit(roster)
        for issue in issues: print("ROSTER-AUDIT ", issue)
        ok(issues.is_empty(), "roster layout " + family)
        if not destination.is_empty():
            await RenderingServer.frame_post_draw
            var error := get_viewport().get_texture().get_image().save_png(destination.path_join("roster-" + family + ".png"))
            ok(error == OK, "native capture " + family)
    var event := InputEventKey.new()
    event.pressed = true
    event.keycode = KEY_B
    roster._unhandled_key_input(event)
    ok(roster.family == "br01", "B switches real BR01")
    event.keycode = KEY_C
    roster._unhandled_key_input(event)
    ok(roster.family == "cs01", "C switches real CS01")
    event.keycode = KEY_Z
    roster._unhandled_key_input(event)
    ok(roster.family == "qbz", "Z switches real QBZ")
    roster.queue_free()
    await get_tree().process_frame
    print("[CONTENT-ROSTER] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(1 if failed > 0 else 0)
