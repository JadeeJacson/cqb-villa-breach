extends Node3D
const Room = preload("res://scripts/world/villa_rooms/batch1_builder.gd")
var room: Node3D
var player: Player
var buddy: Buddy
var status: Label
func _ready() -> void:
    room = Room.new()
    add_child(room)
    while not room.ready_for_actors:
        await get_tree().physics_frame
    player = Player.new()
    player.position = Vector3(5.2,3.43,-3.9)
    add_child(player)
    buddy = Buddy.new()
    buddy.position = Vector3(4.65,3.43,-3.65)
    add_child(buddy)
    buddy._player = player
    buddy._nav.set_navigation_map(room.navigation_map)
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    var layer := CanvasLayer.new()
    add_child(layer)
    status = Label.new()
    status.position = Vector2(20,20)
    layer.add_child(status)
    _status()
func _status() -> void:
    var bindings := InputMap.action_get_events("interact")
    var interact := bindings[0].as_text() if not bindings.is_empty() else "unbound"
    status.text = "STANDALONE north bedroom | " + room.quality + "\nF6 local quality / F7 room lamps / " + interact + " production door\nT flashlight (production binding); Esc mouse release only. NOT public villa."
func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        if event.physical_keycode == KEY_F6:
            room.set_quality("Low" if room.quality == "Balanced" else "Balanced")
        elif event.physical_keycode == KEY_F7:
            room.set_lamps(not room.lamps_on)
        elif event.physical_keycode == KEY_ESCAPE:
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _status()
