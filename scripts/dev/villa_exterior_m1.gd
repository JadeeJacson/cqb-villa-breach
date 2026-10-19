extends Node3D
## F6 this independent scene. It does not replace the F5 game or baseline M1.
const Builder = preload("res://scripts/world/villa_exterior_builder.gd")
const Practicals = preload("res://scripts/world/villa_practical_controller.gd")
var practical_controller: RefCounted
var sample: Dictionary = {}
var actor: Node3D
var label: Label
var ready_for_input := false
var low := false
var practicals := true

func _ready() -> void:
    var canvas := CanvasLayer.new()
    add_child(canvas)
    label = Label.new()
    label.position = Vector2(20, 20)
    canvas.add_child(label)
    label.text = "Exterior furnished preview / building navigation..."
    _build.call_deferred()

func _fail(message: String) -> void:
    label.text = "B1 BUILD FAILED: " + message + "\nEsc: return to main menu"
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    push_error(message)

func _build() -> void:
    sample = Builder.create(self)
    if not sample.ok:
        _fail(str(sample.error))
        return
    practical_controller = Practicals.new(sample)
    var nav: Dictionary = await Builder.bake(sample.root)
    if not nav.get("ready", false):
        _fail(str(nav))
        return
    actor = Player.new()
    actor.position = Builder.D.vec3(sample.definition.anchors["m1.courtyard"].position) + Vector3.UP*.03
    add_child(actor)
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    ready_for_input = true
    _status()

func _status() -> void:
    label.text = "EXTERIOR / furnished preview, NOT full villa art or combat acceptance\n" \
        + "F1 courtyard | F2 west | F3 rear | F4 front | F5 terrace\n" \
        + "F6 practicals: %s | F7 quality: %s | Esc return | WASD / mouse / F door / T flashlight" % ["ON" if practicals else "OFF", "Low" if low else "Balanced"]

func _unhandled_input(event: InputEvent) -> void:
    if not event is InputEventKey or not event.pressed or event.echo:
        return
    if event.keycode == KEY_ESCAPE:
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        get_tree().change_scene_to_file("res://scenes/main.tscn")
        get_viewport().set_input_as_handled()
        return
    if not ready_for_input:
        return
    var spawns := {KEY_F1:"m1.courtyard", KEY_F2:"m1.west_yard", KEY_F3:"service.rear", KEY_F4:"service.front", KEY_F5:"m1.terrace"}
    if spawns.has(event.keycode):
        actor.global_position = sample.root.to_global(Builder.D.vec3(sample.definition.anchors[spawns[event.keycode]].position)) + Vector3.UP*.03
        actor.set("velocity", Vector3.ZERO)
    elif event.keycode == KEY_F6:
        practicals = not practicals
        practical_controller.set_enabled(practicals)
    elif event.keycode == KEY_F7:
        low = not low
        var service: Script = load("res://scripts/world/villa_service_builder.gd")
        service.apply_quality(sample.environment, sample.lights, low)
    else:
        return
    _status()
    get_viewport().set_input_as_handled()
