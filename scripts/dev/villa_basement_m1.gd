extends Node3D
## F6 this independent scene. It does not replace the F5 game or baseline M1.
const Builder = preload("res://scripts/world/villa_basement_builder.gd")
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
    label.text = "B1 blockout / building navigation..."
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
    var nav: Dictionary = await Builder.bake(sample.root)
    if not nav.get("ready", false):
        _fail(str(nav))
        return
    actor = Player.new()
    actor.position = Builder.Geometry.Definition.vec3(sample.definition.anchors["b1.a.inside_top"].position) + Vector3.UP*.03
    add_child(actor)
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    ready_for_input = true
    _status()

func _status() -> void:
    label.text = "VILLA M1 + B1 / structural blockout, NOT mission or combat acceptance\n" \
        + "F1 indoor stair top | F2 outdoor stair top | F4 B1 arrival | F5 target\n" \
        + "F6 practicals | F7 Low/Balanced | Esc return | WASD / mouse / F door / T flashlight"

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
    var spawns := {KEY_F1:"b1.a.inside_top", KEY_F2:"b1.a.outside_top", KEY_F4:"b1.a.arrival", KEY_F5:"b1.a.target"}
    if spawns.has(event.keycode):
        actor.global_position = sample.root.to_global(Builder.Geometry.Definition.vec3(sample.definition.anchors[spawns[event.keycode]].position)) + Vector3.UP*.03
        actor.set("velocity", Vector3.ZERO)
    elif event.keycode == KEY_F6:
        practicals = not practicals
        var living: Script = load("res://scripts/world/villa_living_builder.gd")
        living.set_practicals(sample, practicals)
    elif event.keycode == KEY_F7:
        low = not low
        var service: Script = load("res://scripts/world/villa_service_builder.gd")
        service.apply_quality(sample.environment, sample.lights, low)
    else:
        return
    get_viewport().set_input_as_handled()
