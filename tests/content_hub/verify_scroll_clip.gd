extends SceneTree
const Ui := preload("res://scripts/ui/ui_kit.gd")
func _initialize() -> void:
    var scroll := ScrollContainer.new()
    scroll.size = Vector2(400, 100)
    root.add_child(scroll)
    var label := Label.new()
    label.text = "scroll clipping counterexample"
    label.size = Vector2(250, 30)
    scroll.add_child(label)
    var failed := 0
    label.position.y = 300
    if Ui.drawn_rect(label, label.text).has_area(): failed += 1
    label.position.y = 85
    var clipped := Ui.drawn_rect(label, label.text)
    if not clipped.has_area() or clipped.end.y > 100: failed += 1
    label.position.y = 10
    var visible := Ui.drawn_rect(label, label.text)
    if not visible.has_area() or visible.position.y != 10: failed += 1
    scroll.free()
    print("[SCROLL-CLIP] checks=3 failed=", failed)
    quit(1 if failed > 0 else 0)
