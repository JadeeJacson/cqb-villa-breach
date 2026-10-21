extends "res://scripts/fps/ak/fps_ak_reload_view.gd"
## Independent first-person remodel adapter. v3/Stage02 and world characters remain separate.
const V4Materials=preload("res://scripts/fps/ak/fps_v4_materials.gd")
const Refiner=preload("res://scripts/fps/ak/fps_v4_refiner.gd")
var refine_report:Dictionary={}
func _get_arms_asset() -> String:
    return "res://assets/fps/ak/hands_v4/arms_ads.gltf"
func _ready() -> void:
    super._ready()
    if not failure.is_empty():return
    shapes=HandPose.load_shapes("res://assets/fps/ak/hands_v4/grip_shapes.json")
    support_profile=JSON.parse_string(FileAccess.get_file_as_string("res://assets/fps/ak/hands_v4/support_grip.json"))
    V4Materials.apply(arms)
    refine_report=Refiner.refine(arms,skeleton)
    sample(amount)
