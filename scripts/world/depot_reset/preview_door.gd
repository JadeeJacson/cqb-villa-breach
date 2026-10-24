extends Node3D
## Standalone spatial preview only. Never substitutes the production CQB Door.
var pivot: Node3D
var open := false
var portal: Dictionary
func setup(p: Dictionary) -> void:
    portal = p
    var geo = preload("res://scripts/world/depot_reset/geometry.gd")
    position = geo.v(p.center)
    if p.axis == "z":
        rotation.y = -PI*.5
    position -= basis.x*float(p.width)*.5
    pivot = Node3D.new()
    add_child(pivot)
    var size := Vector3(float(p.width)-.06,2.15,.055)
    geo.shape_box(pivot,size,Vector3(float(p.width)*.5,1.095,0),"metal_dark",true,"wood_door")
    # Door excluded from the nav bake by living outside NavRegion. Same as host.
    add_to_group("depot_preview_doors")
func toggle() -> void:
    open = not open
    var tween := create_tween()
    tween.tween_property(pivot,"rotation:y",(deg_to_rad(-100) if portal.axis == "x" else deg_to_rad(100)) if open else 0.0,.35)
func force_open(reverse: bool = false) -> void:
    open = true
    pivot.rotation.y = (deg_to_rad(-100) if portal.axis == "x" else deg_to_rad(100)) * (-1 if reverse else 1)
