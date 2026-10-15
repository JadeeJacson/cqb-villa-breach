extends Node
const Lab = preload("res://scenes/labs/carbine_model_lab.tscn")
var checks := 0
var failures: Array[String] = []
func check(good: bool, label: String) -> void:
    checks += 1
    if not good:
        failures.append(label)
        print("FAIL: " + label)
func key(code: Key) -> void:
    var press := InputEventKey.new()
    press.keycode = code
    press.pressed = true
    Input.parse_input_event(press)
    await get_tree().process_frame
    await get_tree().process_frame
    var release := InputEventKey.new()
    release.keycode = code
    release.pressed = false
    Input.parse_input_event(release)
    await get_tree().process_frame
func _ready() -> void:
    var lab = Lab.instantiate()
    add_child(lab)
    await get_tree().process_frame
    check(lab.model != null, "lab loads actual imported scene")
    var initial: Transform3D = lab.magazine.transform
    var body: Node3D = lab.model.find_child("WPN_Body",true,false)
    var body_initial := body.transform
    check(lab.studio_viewport.own_world_3d, "independent studio world")
    check(lab.studio_viewport.size == Vector2i(1216,480), "model viewport excludes UI")
    for k in [KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6]:
        await key(k)
        check(lab.camera.current and lab.camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "view key accepted %d" % k)
        check(body.transform.is_equal_approx(body_initial), "camera key does not alter body %d" % k)
    check(lab.view_name == "sight", "real key6 selects sight")
    await key(KEY_M)
    check(lab.show_out and lab.magazine.position.distance_to(initial.origin + Vector3.DOWN*.22)<0.00001, "real M key removes magazine")
    check(body.transform.is_equal_approx(body_initial), "M leaves body unchanged")
    await key(KEY_M)
    check(not lab.show_out and lab.magazine.transform.is_equal_approx(initial), "real M key reseats exactly")
    await key(KEY_SPACE)
    check(lab.animate_pull, "real space key starts pull animation")
    var advanced := false
    for i in range(20):
        await get_tree().process_frame
        if lab.magazine.position.y < initial.origin.y - 0.00001:
            advanced = true
    check(advanced, "actual process frames advance independent magazine")
    await key(KEY_R)
    check(not lab.animate_pull and lab.magazine.transform.is_equal_approx(initial), "real R resets magazine")
    check(body.transform.is_equal_approx(body_initial), "demo never writes body transform")
    check(lab.model.find_children("*","Skeleton3D",true,false).is_empty(), "lab does not create or alter skeleton")
    check(lab.model.find_children("*","CollisionObject3D",true,false).is_empty(), "visual lab does not add gameplay collision")
    print("CARBINE_LAB_DONE checks=%d failures=%d" % [checks,failures.size()])
    lab.queue_free()
    await get_tree().process_frame
    get_tree().quit(0 if failures.is_empty() else 1)
