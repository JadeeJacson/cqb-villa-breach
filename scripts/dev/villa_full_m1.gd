extends Node3D
## Independent M1 whole-villa launch. Does not replace released maps or menu.
## Grey-box rooms are structural; lighting/detail pass comes later.
const Builder = preload("res://scripts/world/villa_full_builder.gd")
const Base = preload("res://scripts/world/villa_living_builder.gd")
const Definition = preload("res://scripts/world/level_definition.gd")
const SPAWNS := {KEY_F1: "service.front", KEY_F2: "service.rear", KEY_F3: "service.side",
    KEY_F4: "m1.west_yard", KEY_F5: "m1.master", KEY_F8: "m1.terrace"}
var sample: Dictionary = {}
var actor: Player
var status: Label
var low := false
var practicals := true
var ready_for_input := false

func _ready() -> void:
    var canvas := CanvasLayer.new()
    add_child(canvas)
    status = Label.new()
    status.position = Vector2(20, 18)
    canvas.add_child(status)
    status.text = "Villa M1 full structure: building / navigation pending"
    _build.call_deferred()

func _build() -> void:
    sample = Builder.create(self)
    if not sample.ok:
        status.text = "BUILD FAILED: " + sample.error + " | Esc: return"
        push_error(status.text)
        return
    var result: Dictionary = await Builder.bake(sample.root)
    if not result.ready:
        status.text = "NAV FAILED: " + str(result) + " | Esc: return"
        return
    actor = Player.new()
    actor.position = Definition.vec3(sample.definition.anchors["service.front"].position) + Vector3.UP * .03
    add_child(actor)
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    ready_for_input = true
    _status()

func _status() -> void:
    var room: String = sample.definition.locate(actor.global_position).get("room_id", "-") if actor else "-"
    status.text = "VILLA M1 / full structure preview (grey-box + imported wings), NOT mission\n" \
        + "F1 front  F2 rear  F3 side  F4 west yard  F5 master  F8 terrace | F6 practicals  F7 quality (%s) | Esc return\nroom: %s" % ["Low" if low else "Balanced", room]

func _physics_process(_delta: float) -> void:
    if ready_for_input and Engine.get_physics_frames() % 30 == 0:
        _status()

func _unhandled_input(event: InputEvent) -> void:
    if not event is InputEventKey or not event.pressed or event.echo:
        return
    if event.keycode == KEY_ESCAPE:
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        get_viewport().set_input_as_handled()
        get_tree().change_scene_to_file("res://scenes/main.tscn")
        return
    if not ready_for_input:
        return
    if SPAWNS.has(event.keycode):
        actor.global_position = sample.root.to_global(Definition.vec3(sample.definition.anchors[SPAWNS[event.keycode]].position)) + Vector3.UP * .03
        actor.velocity = Vector3.ZERO
    elif event.keycode == KEY_F6:
        practicals = not practicals
        Base.set_practicals(sample, practicals)
    elif event.keycode == KEY_F7:
        low = not low
        Builder.ServiceBuilder.apply_quality(sample.environment, sample.lights, low)
    else:
        return
    _status()
    get_viewport().set_input_as_handled()
