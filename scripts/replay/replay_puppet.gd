extends Node3D
## Visual-only placeholder puppet. No physics, navigation, AI or singleton calls.
## Production mesh/skeleton adapters are intentionally a separate integration.
const Format = preload("res://scripts/replay/replay_format.gd")
var replay_identity := ""
func configure(identity: String, color: Color) -> bool:
    if not Format.identifier(identity):
        return false
    for child in get_children():
        child.free()
    replay_identity = identity
    var visual := MeshInstance3D.new()
    var mesh := CapsuleMesh.new()
    mesh.radius = 0.18
    mesh.height = 1.6
    visual.mesh = mesh
    visual.position.y = 0.8
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    visual.material_override = material
    add_child(visual)
    return true
func apply_sample(sample: Dictionary) -> bool:
    if sample.get("id") != replay_identity or Format.pack_actor(sample).is_empty():
        return false
    position = sample["position"]
    quaternion = sample["rotation"].normalized()
    return true
