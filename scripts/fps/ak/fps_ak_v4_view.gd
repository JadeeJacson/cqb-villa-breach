extends "res://scripts/fps/ak/fps_ak_reload_view.gd"
## Independent first-person remodel adapter. v3/Stage02 and world characters remain separate.
const V4Materials=preload("res://scripts/fps/ak/fps_v4_materials.gd")
const Refiner=preload("res://scripts/fps/ak/fps_v4_refiner.gd")
var refine_report:Dictionary={}
## W3c：整副手臂相对视图后移/下沉，肩膀不再贴在眼前 —— 左臂能伸开，前臂从画面左下斜着伸向护木，
## 托护木的手腕不用硬折（腕部弯折 ~75° → ~10°，手套腕口不再从袖口里戳出来）。
## 只在 _ready 里 contact/reference 标定之后挪，枪与手的接触关系不受影响。
const VIEW_FORWARD_M:=0.06 # Camera-space -Z. Preserve physical mesh and bone scale.
const ARMS_OFFSET:=Vector3(0.0,-0.03,0.22-VIEW_FORWARD_M)
const POLE_L:=Vector3(-0.65,-0.85,-0.20)   # 左肘朝左下撑开
func _get_arms_asset() -> String:
    return "res://assets/fps/ak/hands_v4/arms_ads.gltf"
func _ready() -> void:
    super._ready()
    if not failure.is_empty():return
    shapes=HandPose.load_shapes("res://assets/fps/ak/hands_v4/grip_shapes.json")
    support_profile=JSON.parse_string(FileAccess.get_file_as_string("res://assets/fps/ak/hands_v4/support_grip.json"))
    arms.position+=ARMS_OFFSET
    twist_center_override={"L":0.0,"R":0.0}
    pole_offset["L"]=POLE_L
    pole_offset["R"]=Vector3(0.45,-0.85,-0.05)
    # V4 pouches carry magazines upright. The legacy floorplate-up pouch forced
    # an unnecessary half-turn of the support wrist during stow/draw.
    for slot in pouch_slots:slot.rotation=Vector3(0.25,0.20,0.0)
    reset_demo()
    V4Materials.apply(arms)
    refine_report=Refiner.refine(arms,skeleton)
    sample(amount)

## Move gun and calibrated shoulders forward together. ADS stays on its original ray.
func _presentation_pose(ads:float) -> Transform3D:
    var pose:Transform3D=super._presentation_pose(ads)
    pose.origin.z-=VIEW_FORWARD_M
    return pose
