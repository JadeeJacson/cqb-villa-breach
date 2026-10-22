extends Node3D
## Dedicated FP throw channel. Does not tween or overwrite weapon reload/sway tracks.
const GrenadeVisual = preload("res://scripts/tactics/grenade_visual.gd")
var _grip: Node3D
var _pull_hand: Node3D
var _grenade: Node3D
var _ring: MeshInstance3D
func setup(kind: String) -> void:
    _grip = _hand(self)
    _pull_hand = _hand(self)
    _grenade = GrenadeVisual.build(_grip, kind)
    _grenade.position = Vector3(0, 0.015, -0.035)
    _ring = MeshInstance3D.new()
    var ring := TorusMesh.new()
    ring.inner_radius = 0.009
    ring.outer_radius = 0.014
    _ring.mesh = ring
    _ring.material_override = Effects.mat(Color(0.4,0.42,0.43), Color.BLACK, 0.4, 0.8)
    _pull_hand.add_child(_ring)
    _ring.position = Vector3(0.0, 0.06, -0.05)
    _set_layer(self)
    pose(0.0)
func _hand(parent: Node3D) -> Node3D:
    var hand := Node3D.new()
    parent.add_child(hand)
    var glove := CharacterMaterials.rigid(Color(0.11,0.13,0.1), true)
    var fabric := CharacterMaterials.fabric(Color(0.12,0.17,0.13))
    _part(hand, Vector3(0.075,0.065,0.06), Vector3.ZERO, glove)
    _part(hand, Vector3(0.085,0.25,0.08), Vector3(0,-0.15,0.035), fabric)
    for i in 4:
        var finger := _part(hand, Vector3(0.015,0.05,0.025), Vector3(-0.027 + i*0.018,0.025,-0.025),glove)
        finger.rotation.x = -0.65
    return hand
func _part(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    node.mesh = box
    node.position = at
    node.material_override = material
    parent.add_child(node)
    return node
func _set_layer(node: Node) -> void:
    if node is VisualInstance3D: node.layers = ViewModelRig.VM_LAYER
    for child in node.get_children(): _set_layer(child)
func pose(clock: float) -> void:
    # Raise, pin pull, forward release, empty-hand recovery; no replay of the live grenade.
    var raise := smoothstep(0.0, 0.18, clock)
    var pull := smoothstep(0.16, 0.32, clock)
    var release := smoothstep(0.33, 0.46, clock)
    var recover := smoothstep(0.48, 0.85, clock)
    _grip.position = Vector3(0.16, lerpf(-0.48,-0.13,raise),-0.42) + Vector3(0, release*0.07-recover*0.5,-release*0.28)
    _grip.rotation.x = -release*0.9
    _pull_hand.position = _grip.position + Vector3(-0.11-pull*0.09,0.05-pull*0.07,0.01+pull*0.1)
    _pull_hand.visible = clock < 0.42
    _ring.visible = clock >= 0.16
    _grenade.visible = clock < 0.42
