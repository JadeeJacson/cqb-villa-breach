extends Node3D
## Isolated decorative menu camera with a GameState preference double.
const Cam := preload("res://scripts/ui/menu_cam.gd")
var checks := 0
var failed := 0

func check(ok:bool, label:String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("MENU_FOCUS_FAIL ", label)

func motion(enabled: bool) -> void:
    # Don't touch saved user preferences; send the real setting signal.
    GameState.menu_background_motion = enabled
    GameState.menu_motion_changed.emit(GameState.menu_motion_enabled())

func _ready() -> void:
    exercise.call_deferred()

func exercise() -> void:
    await get_tree().physics_frame
    var saved := bool(GameState.menu_background_motion)
    var reduced := bool(GameState.ui_reduced_motion)
    GameState.ui_reduced_motion = false
    motion(true)
    var window := get_window()
    for key in ["villa_living", "blank"]:
        var c := Cam.new()
        add_child(c)
        c.setup(self, key)
        window.focus_entered.emit()
        check(c._fallback == (key == "blank"), "fixture covers both path modes")
        check(c.is_processing(), "animation enabled")
        c._process(0.05)
        c._process(0.13)
        var stamp := [c._t, c._index, c._orbit, c._fade.color, c.cam.transform]
        window.focus_exited.emit()
        check(not c.is_processing(), "hidden window gets no idle processing")
        for frame in 3: await get_tree().process_frame
        check(stamp == [c._t, c._index, c._orbit, c._fade.color, c.cam.transform], "fade, clock and pose frozen")
        window.focus_entered.emit()
        check(c.is_processing(), "focus resumes")
        c._process(18.0)
        check(stamp == [c._t, c._index, c._orbit, c._fade.color, c.cam.transform], "discard stale first delta")
        c._process(0.03)
        check(stamp != [c._t, c._index, c._orbit, c._fade.color, c.cam.transform], "next normal frame advances")
        window.focus_exited.emit()
        motion(false)
        check(not c.is_processing() and is_zero_approx(c._fade.color.a), "still preference clears transition")
        window.focus_entered.emit()
        check(not c.is_processing(), "focus does not override still preference")
        window.focus_exited.emit()
        motion(true)
        check(not c.is_processing(), "preference alone cannot wake background camera")
        window.focus_entered.emit()
        check(c.is_processing(), "both gates enabled")
        c.free()
    GameState.ui_reduced_motion = reduced
    motion(saved)
    print("[MENU-FOCUS] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(int(failed > 0))
