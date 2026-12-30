extends Node3D
## Independent launch only; does not replace the released villa or main menu.
const Builder = preload("res://scripts/world/villa_service_builder.gd")
const Base = preload("res://scripts/world/villa_living_builder.gd")
const Definition = preload("res://scripts/world/level_definition.gd")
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
    status.text = "Service wing preview: building / navigation pending"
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

static func _action_key(action: String) -> String:
    for event in InputMap.action_get_events(action):
        if event is InputEventKey:
            var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
            return OS.get_keycode_string(key)
    return "unbound"

func _status() -> void:
    status.text = "SERVICE WING / isolated art preview, NOT mission\nWASD / %s doors / flashlight: %s | F1 front, F2 rear, F3 side (preview reset)\nF6 practical lights / F7 quality (%s) / Esc return" % [_action_key("interact"), _action_key("flashlight"), "Low" if low else "Balanced"]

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
    var entrance := ""
    match event.keycode:
        KEY_F1: entrance = "front"
        KEY_F2: entrance = "rear"
        KEY_F3: entrance = "side"
        KEY_F6:
            practicals = not practicals
            Base.set_practicals(sample, practicals)
        KEY_F7:
            low = not low
            Builder.apply_quality(sample.environment, sample.lights, low)
        _: return
    if not entrance.is_empty():
        actor.global_position = sample.root.to_global(Definition.vec3(sample.definition.anchors["service." + entrance].position)) + Vector3.UP * .03
        actor.velocity = Vector3.ZERO
    _status()
    get_viewport().set_input_as_handled()
