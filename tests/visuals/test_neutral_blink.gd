extends SceneTree
## One native, opt-in facial expression; the paused body clip is an independent control.
const Lab = preload("res://scenes/labs/character_v2_lab.tscn")

var checks := 0
var failed := 0

func _initialize() -> void:
    _run.call_deferred()

func _ok(result: bool, label: String) -> void:
    checks += 1
    if not result:
        failed += 1
        print("NEUTRAL_BLINK_FAIL ", label)

func _key(lab: Node, code: Key, echo := false) -> void:
    var event := InputEventKey.new()
    event.keycode = code
    event.pressed = true
    event.echo = echo
    lab._unhandled_input(event)

func _run() -> void:
    var lab: Node = Lab.instantiate()
    root.add_child(lab)
    await process_frame
    lab.set_process(false)
    var actor: Node = lab.actor
    _ok(actor.load_failure == "" and actor.skeleton.get_bone_count() == 164, "actual neutral actor and skeleton")
    var head: MeshInstance3D
    var count := 0
    for item in actor.meshes:
        var mesh := item as MeshInstance3D
        if mesh.get_blend_shape_count() > 0 and mesh.find_blend_shape_by_name("NeutralBlink") >= 0:
            head = mesh
            count += 1
    _ok(count == 1, "one real head owns the authored morph")
    var button := lab.find_child("BlinkOnce", true, false) as Button
    _ok(button != null, "actual viewer button")
    if head == null or button == null:
        lab.free()
        _finish()
        return
    var shape := head.find_blend_shape_by_name("NeutralBlink")
    var player := actor.animation_player as AnimationPlayer
    var clips_present: bool = actor.manifest.clips.size() == 9
    for clip_name in actor.manifest.clips:
        clips_present = clips_present and player.has_animation(clip_name)
    _ok(clips_present, "all nine authored body clips still load")
    var twin: Node = actor.get_script().new()
    root.add_child(twin)
    var other_head: MeshInstance3D
    for item in twin.meshes:
        var candidate := item as MeshInstance3D
        if candidate.get_blend_shape_count() > 0 and candidate.find_blend_shape_by_name("NeutralBlink") >= 0:
            other_head = candidate
            break
    _ok(other_head != null, "second real instance also imports the morph")
    _ok(is_zero_approx(head.get_blend_shape_value(shape)), "rest is unchanged at load")
    _ok(button.disabled and not button.visible, "no face control in full-figure view")
    _key(lab, KEY_V)
    lab._process(.1)
    _ok(is_zero_approx(head.get_blend_shape_value(shape)), "full-figure V is a no-op")
    lab._select("finger_articulation")
    player.seek(.30, true)
    _key(lab, KEY_SPACE)
    var clip := str(actor.current_clip)
    var position := player.current_animation_position
    var skull: Skeleton3D = actor.skeleton
    var bones := []
    for i in skull.get_bone_count(): bones.append(skull.get_bone_pose(i))
    var art_mesh_count: int = actor.meshes.size()
    _key(lab, KEY_F)
    _ok(lab.portrait_view and button.visible and not button.disabled, "portrait exposes button")
    _ok(button.focus_mode == Control.FOCUS_ALL, "keyboard-focusable control")
    lab._process(12.0)
    _ok(is_zero_approx(head.get_blend_shape_value(shape)), "no automatic blink")
    _key(lab, KEY_V, true)
    lab._process(.045)
    _ok(is_zero_approx(head.get_blend_shape_value(shape)), "ignore key-repeat when idle")
    _key(lab, KEY_V)
    lab._process(.045)
    _ok(is_equal_approx(head.get_blend_shape_value(shape), .5), "halfway through closing")
    _key(lab, KEY_V)
    lab._process(.045)
    _ok(is_equal_approx(head.get_blend_shape_value(shape), 1.0), "repeated request does not restart eyelids")
    lab._process(.03)
    _ok(is_equal_approx(head.get_blend_shape_value(shape), 1.0), "brief fully closed hold")
    _ok(other_head != null and is_zero_approx(other_head.get_blend_shape_value(shape)),
        "closing this face leaves the other instance open")
    lab._process(.0775)
    _ok(is_equal_approx(head.get_blend_shape_value(shape), .5), "reopen more slowly than close")
    lab._process(.10)
    _ok(is_zero_approx(head.get_blend_shape_value(shape)), "finishes open")
    lab._process(4.0)
    _ok(is_zero_approx(head.get_blend_shape_value(shape)), "does not loop")
    button.pressed.emit()
    lab._process(.09)
    _ok(is_equal_approx(head.get_blend_shape_value(shape), 1.0), "button triggers identical native morph")
    _key(lab, KEY_F)
    _ok(not button.visible and button.disabled and is_zero_approx(head.get_blend_shape_value(shape)), "exit portrait cancels and restores")
    _key(lab, KEY_F)
    lab._process(.11)
    _ok(is_zero_approx(head.get_blend_shape_value(shape)), "re-entering is neutral")
    _key(lab, KEY_V)
    lab._process(2.0)
    _ok(is_zero_approx(head.get_blend_shape_value(shape)), "long frame cannot leave a closed face")
    _ok(lab.paused and not player.is_playing() and str(actor.current_clip) == clip, "keeps the paused clip")
    _ok(is_equal_approx(player.current_animation_position, position), "no clip time advance")
    var bone_ok := true
    for i in skull.get_bone_count():
        bone_ok = bone_ok and skull.get_bone_pose(i).is_equal_approx(bones[i])
    _ok(bone_ok, "every paused local bone pose preserved")
    _ok(actor.meshes.size() == art_mesh_count and head.visible, "no mesh replacement or hiding")
    _ok(head.mesh.get_surface_count() == 2, "retains original lip and skin surfaces")
    twin.free()
    lab.free()
    _finish()

func _finish() -> void:
    print("[NEUTRAL-BLINK] checks=%d failed=%d" % [checks, failed])
    quit(1 if failed else 0)
