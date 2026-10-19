extends Node3D
## F6 independent playable M1 B1 slice. F1/F2/F4 restart the ENTIRE slice.
## Keep 1/2/3 and R exclusively for production weapon selection/reload.
const Ui = preload("res://scripts/ui/ui_kit.gd")
const Encounter = preload("res://scripts/world/villa_basement_encounter.gd")
var session: Node3D
var label: Label
var ammo_label: Label
var reticle: SliceReticle
class SliceReticle extends Control:
    var spread := 8.0
    func _draw() -> void:
        var center := size*.5
        for direction in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
            var a: Vector2 = center+direction*spread
            var b: Vector2 = a+direction*6.0
            draw_line(a,b,Color(0,0,0,.85),4.0)
            draw_line(a,b,Color(.95,.96,.98,.9),2.0)
var busy := false
var entry := "inside"
var failure := ""

func _ready() -> void:
    var canvas := CanvasLayer.new()
    canvas.name="CombatOverlay"
    canvas.layer=10  # Above the production viewmodel CanvasLayer (5).
    add_child(canvas)
    label=Label.new()
    label.position=Vector2(24,24)
    label.size=Vector2(1232,150)
    label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    label.mouse_filter=Control.MOUSE_FILTER_IGNORE
    Ui.ink(label,Ui.S_TINY,Ui.INK,false,3)
    canvas.add_child(label)
    ammo_label=Label.new()
    ammo_label.name="Ammo"
    ammo_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
    canvas.add_child(ammo_label)
    ammo_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
    ammo_label.offset_left=-384
    ammo_label.offset_top=-104
    ammo_label.offset_right=-24
    ammo_label.offset_bottom=-24
    ammo_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
    Ui.ink(ammo_label,Ui.S_BODY,Ui.INK,false,3)
    reticle=SliceReticle.new()
    reticle.name="Reticle"
    reticle.mouse_filter=Control.MOUSE_FILTER_IGNORE
    canvas.add_child(reticle)
    reticle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
    ammo_label.visible=not busy and failure.is_empty() and is_instance_valid(session) and session.ready_for_play
    reticle.visible=ammo_label.visible and not session.finished
    if ammo_label.visible:
        var weapon: Weapon = session.actor.weapon_mgr.current()
        ammo_label.text=weapon.data.display_name+"\n%d / %d%s\nR 换弹 · 1/2/3 切枪 · X 喊话" % [weapon.ammo_in_mag,weapon.reserve_rounds()," · 换弹中" if weapon.is_reloading else ""]
        reticle.visible=reticle.visible and not session.actor.weapon_mgr.ads_active
        reticle.spread=session.actor.weapon_mgr.current_spread_px()
        reticle.queue_redraw()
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
