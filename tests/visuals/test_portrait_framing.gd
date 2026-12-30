extends Node
## Project real animated anatomy through the actual review camera.
const LabScene := preload("res://scenes/labs/character_v2_lab.tscn")
var checks := 0
var failed := 0
var lab: Node3D
var sk: Skeleton3D

func ck(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("PORTRAIT_FRAME_FAIL ", label)

func eyes() -> Array[Vector3]:
    var left := sk.to_global(sk.get_bone_global_pose(sk.find_bone("eye.L")).origin)
    var right := sk.to_global(sk.get_bone_global_pose(sk.find_bone("eye.R")).origin)
    return [left, right]

func pixels() -> float:
    var p := eyes()
    return lab.camera.unproject_position(p[0]).distance_to(lab.camera.unproject_position(p[1]))

func eye_mid_pixel() -> Vector2:
    var p := eyes()
    return lab.camera.unproject_position((p[0]+p[1])*.5)

func key_press(code: Key, repeated := false) -> void:
    var e := InputEventKey.new()
    e.keycode = code
    e.pressed = true
    e.echo = repeated
    lab._unhandled_input(e)

func wheel(code: MouseButton) -> void:
    var e := InputEventMouseButton.new()
    e.button_index = code
    e.pressed = true
    lab._unhandled_input(e)

func _ready() -> void:
    lab = LabScene.instantiate()
    add_child(lab)
    await get_tree().process_frame
    ck(lab.actor.load_failure.is_empty(), "all original skinned modules loaded")
    if not lab.actor.load_failure.is_empty():
        finish(); return
    sk = lab.actor.skeleton
    ck(sk.find_bone("eye.L") >= 0 and sk.find_bone("eye.R") >= 0, "both neutral eye pivots exist")
    lab._select("finger_articulation")
    lab.actor.animation_player.seek(.3,true)
    lab.actor.animation_player.pause()
    lab.paused = true
    await get_tree().process_frame
    var standard := pixels()
    var full: Transform3D = lab.camera.transform
    var fov: float = lab.camera.fov
    var pose: Transform3D = sk.get_bone_global_pose(sk.find_bone("head"))
    var label: Button = lab.find_child("PortraitFraming",true,false) as Button
    ck(label != null, "discoverable portrait toggle in the original viewer")
    ck(lab.has_method("set_portrait_view"), "framing mode is implemented")
    print("PORTRAIT_FRAMING default_eye_px=%.2f" % standard)
    if label == null or not lab.has_method("set_portrait_view"):
        finish(); return
    ck(label.focus_mode == Control.FOCUS_ALL and not label.disabled, "focusable keyboard control")
    ck(label.get_global_rect().size.x >= 110 and label.get_global_rect().size.y >= 34, "usable target")
    ck(get_viewport().get_visible_rect().encloses(label.get_global_rect()), "inside viewport")
    ck(label.text == "Frame face  [F]" and label.tooltip_text.contains("F"), "action and shortcut visible")
    label.pressed.emit()
    ck(lab.portrait_view and label.text == "Full figure  [F]", "button enters face framing with return action")
    await get_tree().process_frame
    var close := pixels()
    print("PORTRAIT_FRAMING portrait_eye_px=%.2f" % close)
    ck(close > standard*5 and close > 88.0, "actual eye spacing increases sufficiently")
    var pane := get_viewport().get_visible_rect().size
    var mid := eye_mid_pixel()
    ck(absf(mid.x - pane.x/2.0) < pane.x*.05 and mid.y > pane.y*.28 and mid.y < pane.y*.52,
        "eyes stay centered horizontally and in the upper portrait")
    ck(sk.get_bone_global_pose(sk.find_bone("head")).is_equal_approx(pose), "framing never writes the pose")
    ck(lab.paused and not lab.actor.animation_player.is_playing(), "pause and clip are untouched")
    var drag := InputEventMouseMotion.new()
    drag.button_mask = MOUSE_BUTTON_MASK_LEFT
    drag.relative = Vector2(25,55)
    lab._unhandled_input(drag)
    ck(absf(lab.camera.position.distance_to(lab.focus) - lab.distance) < .00001,
        "portrait orbit keeps its radius during vertical drag")
    ck(absf(eye_mid_pixel().x - pane.x*.5) < pane.x*.06, "orbit preserves the face pivot")
    ck(lab.camera.near < lab.distance*.3, "camera near plane is well in front of the face")
    var distance: float = lab.distance
    wheel(MOUSE_BUTTON_WHEEL_UP)
    ck(lab.distance < distance and lab.distance < 1.0, "wheel adjusts portrait distance, never snaps to body minimum")
    for i in 35: wheel(MOUSE_BUTTON_WHEEL_UP)
    ck(lab.distance >= .35 and lab.distance < .6, "near bound retains clearance")
    for i in 35: wheel(MOUSE_BUTTON_WHEEL_DOWN)
    ck(lab.distance <= 1.1 and lab.distance > .75, "far bound remains a portrait")
    key_press(KEY_F,true)
    ck(lab.portrait_view, "echo cannot bounce out of portrait mode")
    key_press(KEY_F)
    ck(not lab.portrait_view and label.text == "Frame face  [F]", "F restores full-body mode")
    ck(lab.camera.transform.is_equal_approx(full) and is_equal_approx(lab.camera.fov,fov),
        "original camera transform and lens are restored exactly")
    ck(absf(standard - pixels()) < .05, "restored view projects original size")
    # Save a non-default body orbit, not merely the defaults.
    lab.yaw = -.31; lab.elevation = .16; lab.distance = 3.15; lab._place_camera()
    var custom: Transform3D = lab.camera.transform
    key_press(KEY_F)
    ck(lab.portrait_view, "keyboard shortcut enters portrait")
    for t in [0.0, .4, .8]:
        lab.actor.animation_player.seek(t,true)
        await get_tree().process_frame
        await get_tree().process_frame
        ck(absf(eye_mid_pixel().x-pane.x*.5) < pane.x*.05, "animated eye pivot stays framed at %s" % t)
    # Simulate moving the whole display mannequin. Following a rest coordinate
    # instead of the live skeleton would leave both eyes outside the frame.
    lab.actor.position += Vector3(.26,-.31,.07)
    await get_tree().process_frame
    await get_tree().process_frame
    ck(absf(eye_mid_pixel().x-pane.x*.5) < pane.x*.05 and absf(eye_mid_pixel().y-mid.y)<15,
        "camera follows live skeleton in world space")
    ck(lab.actor.current_clip == "finger_articulation", "no clip changes")
    label.pressed.emit()
    ck(lab.camera.transform.is_equal_approx(custom), "custom body orbit also restored")
    finish()

func finish() -> void:
    print("[PORTRAIT-FRAMING] checks=%d failed=%d" % [checks, failed])
    lab.free()
    get_tree().quit(int(failed != 0))
