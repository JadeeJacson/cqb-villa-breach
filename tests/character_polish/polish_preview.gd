extends "res://tests/character_gameplay/weapon_pickup_preview.gd"
func _ready() -> void:
    super._ready()
    var view:=OS.get_environment("POLISH_VIEW")
    camera.position=Vector3(3.2,1.9,-3.7)
    if view=="profile":camera.position=Vector3(4.5,1.5,-.7)
    elif view=="front":camera.position=Vector3(.7,1.65,-4.9)
    camera.look_at(Vector3(.7,.75,-.65))
    for node:Node in get_children():
        if node is CanvasLayer:
            for child:Node in node.get_children():
                if child is Label and child.text.begins_with("PHASE 02"):
                    child.text="CHARACTER POLISH / FINAL — "+("OBLIQUE" if view.is_empty() else view.to_upper())
                elif child is Label and child.text.begins_with("Real Enemy"):
                    child.text="Real rig + physical rifle + nav motor / controlled inputs, not a full mission"
