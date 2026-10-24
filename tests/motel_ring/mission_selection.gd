extends Node
## Layout and keyboard-access contract at actual logical viewport sizes.
const Selection = preload("res://scenes/dev/motel_ring_select.tscn")
var checks: Array = []
func check(label: String, ok: bool, detail: Variant = null) -> void:
    checks.append({"name":label,"ok":ok,"details":detail})
    print("[MOTEL-SELECTION] ", label, ": ", ok, " ", detail)
func settle() -> void:
    for i in 8:
        await get_tree().process_frame
func _ready() -> void:
    GameState.fullscreen = false
    var bytes := FileAccess.get_file_as_bytes(GameState.SETTINGS_PATH)
    var viewport := SubViewport.new()
    viewport.handle_input_locally = true
    add_child(viewport)
    var selection = Selection.instantiate()
    viewport.add_child(selection)
    for extent in [Vector2i(1280,720), Vector2i(960,640), Vector2i(640,480), Vector2i(390,844), Vector2i(320,568)]:
        viewport.size = extent
        await settle()
        var box: PanelContainer = selection.get("panel")
        var sc: ScrollContainer = selection.get("scroll")
        var bounds := Rect2(Vector2.ZERO, Vector2(extent))
        check("panel_inside_%s" % extent, box != null and bounds.encloses(box.get_rect()), box.get_rect() if box != null else null)
        var controls_fit: bool = selection.actions.size() == 4
        for b in selection.actions:
            controls_fit = controls_fit and b.size.y >= 44 and b.get_global_rect().position.x >= 0 and b.get_global_rect().end.x <= extent.x
        check("four_wrapped_actions_%s" % extent, controls_fit)
        if sc != null:
            selection.back.grab_focus()
            await settle()
            check("keyboard_back_reachable_%s" % extent, sc.get_global_rect().encloses(selection.back.get_global_rect()), selection.back.get_global_rect())
            selection.actions[0].grab_focus()
            await settle()
            check("keyboard_first_reachable_%s" % extent, sc.get_global_rect().encloses(selection.actions[0].get_global_rect()))
        else:
            check("keyboard_back_reachable_%s" % extent, false, "missing focus-following scroll")
            check("keyboard_first_reachable_%s" % extent, false, "missing focus-following scroll")
    var corrupt: Array = []
    inspect_text(selection, corrupt)
    check("no_replacement_characters", corrupt.is_empty(), corrupt)
    check("settings_not_written", bytes == FileAccess.get_file_as_bytes(GameState.SETTINGS_PATH))
    selection.queue_free()
    await settle()
    viewport.queue_free()
    await settle()
    var failures := checks.filter(func(x):return not x.ok).size()
    print("[MOTEL-SELECTION-COMPLETE] checks=", checks.size(), " failures=", failures)
    get_tree().quit(0 if failures == 0 else 1)
func inspect_text(node: Node, corrupt: Array) -> void:
    if node is Label or node is Button:
        if node.text.contains(char(0xfffd)):
            corrupt.append(node.text)
    for child in node.get_children():
        inspect_text(child, corrupt)
