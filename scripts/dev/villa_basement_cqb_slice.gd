extends Node3D
## F6 independent playable M1 B1 slice. F1/F2/F4 restart the ENTIRE slice.
## Keep 1/2/3 and R exclusively for production weapon selection/reload.
const Encounter = preload("res://scripts/world/villa_basement_encounter.gd")
var session: Node3D
var label: Label
var busy := false
var entry := "inside"
var failure := ""

func _ready() -> void:
    var canvas := CanvasLayer.new()
    add_child(canvas)
    label=Label.new()
    label.position=Vector2(18,18)
    canvas.add_child(label)
    _restart.call_deferred("inside")

func _restart(choice: String) -> void:
    if busy:
        return
    busy=true
    failure=""
    entry=choice
    if is_instance_valid(session):
        session.free()
        AudioManager.stop_all()
        await get_tree().physics_frame
    session=Encounter.new()
    add_child(session)
    var result: Dictionary = await session.build(choice)
    if not result.ok:
        failure=str(result.error)
        push_error(failure)
    else:
        Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
    busy=false

func _process(_delta: float) -> void:
    if busy:
        label.text="B1 CQB slice / building..."
    elif not failure.is_empty():
        label.text="BUILD FAILED: "+failure
    elif is_instance_valid(session) and session.ready_for_play:
        var gm: GameManager = session.manager
        var state := "完成" if session.finished and session.won else ("失败" if session.finished else "进行中")
        label.text="M1 B1 CQB 切片 · "+state+" · 无搭档 / 不写正式战绩\n"+session.spec.brief+"\n" \
            +"已制服 %d/3 | 账本 %d/1 | HP %.0f\n" % [gm._handled.size(),gm.evidence_taken,session.actor.hp] \
            +"F1 内梯重开 | F2 外梯重开 | F4 当前入口重开 | Esc 切换光标\n"+session.actor.current_interact_text

func _unhandled_input(event: InputEvent) -> void:
    if not event is InputEventKey or not event.pressed or event.echo or busy:
        return
    if event.keycode in [KEY_F1,KEY_F2,KEY_F4]:
        _restart("inside" if event.keycode==KEY_F1 else ("outside" if event.keycode==KEY_F2 else entry))
        get_viewport().set_input_as_handled()
    elif event.keycode==KEY_ESCAPE:
        Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if Input.mouse_mode==Input.MOUSE_MODE_VISIBLE else Input.MOUSE_MODE_VISIBLE
        get_viewport().set_input_as_handled()
