class_name Door
extends Node3D
var open_frac := 0.0
static func create(parent: Node,at: Vector3,_width: float,_yaw: float) -> Door:
    var door := Door.new()
    parent.add_child(door)
    door.position = at
    return door
