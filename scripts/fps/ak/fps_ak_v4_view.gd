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
## 2026-10-25 制作人观感裁决：视角与距离不动，**枪身整体缩小一点** → 整套视图模型
## （枪 + 手臂 + 弹匣 + 弹匣包）×0.90，再前移 (1-0.90)×ADS 眼距 把表观距离补回来
## ——只变小、不拉近。为什么缩整套而不是只缩枪：接触标定 / 换弹时间轴 / 支撑手
## profile 全按原尺寸互相标定，整套等比缩放是相似变换、内部关系一个不破；
## 只缩枪身实测会让弹匣钩点偏 41mm、前臂连续性超 45° 闸（红过一轮，已回退）。
## 手会跟着小 10%，观感上读作「枪小了」。
const GUN_SCALE:=0.90
## 前移补偿：把缩放壳沿 -Z 推 (1-缩放)×ADS 眼距，ADS 的镜-眼距离与表观大小基准不变
const VM_SHIFT_Z:=-(1.0-GUN_SCALE)*(TARGET_EYE_DISTANCE+VIEW_FORWARD_M)
var vm_scale_node:Node3D
const POLE_L:=Vector3(-0.65,-0.85,-0.20)   # 左肘朝左下撑开
func _get_arms_asset() -> String:
    return "res://assets/fps/ak/hands_v4/arms_ads.gltf"
func _ready() -> void:
    super._ready()
    if not failure.is_empty():return
    shapes=HandPose.load_shapes("res://assets/fps/ak/hands_v4/grip_shapes.json")
    support_profile=JSON.parse_string(FileAccess.get_file_as_string("res://assets/fps/ak/hands_v4/support_grip.json"))
    arms.position+=ARMS_OFFSET
    _wrap_viewmodel_scale()
    twist_center_override={"L":0.0,"R":0.0}
    # 极点常量按同一相似变换换算：to_global 在视图根上算，手臂已挪进缩放壳，
    # 不换算的话肘部摆向会漂（W*pole = GUN_SCALE*pole + z 前移量）
    pole_offset["L"]=POLE_L*GUN_SCALE+Vector3(0,0,VM_SHIFT_Z)
    pole_offset["R"]=Vector3(0.45,-0.85,-0.05)*GUN_SCALE+Vector3(0,0,VM_SHIFT_Z)
    # V4 pouches carry magazines upright. The legacy floorplate-up pouch forced
    # an unnecessary half-turn of the support wrist during stow/draw.
    for slot in pouch_slots:slot.rotation=Vector3(0.25,0.20,0.0)
    reset_demo()
    V4Materials.apply(arms)
    refine_report=Refiner.refine(arms,skeleton)
    sample(amount)

## 整套视图模型等比缩放壳：arms/weapon 的本地变换一字不动，reparent（不保全局）进壳。
## contact/reference 标定是腕-枪**相对**变换，等比缩放下不变；枪上的换弹锚点
## （弹匣井 / 钩点 / pouch）随枪一起缩，时间轴里的枪本地常量因此一个不用改。
## 弹匣与弹匣包、左手插座也同属这套装具：不一起进壳的话，弹匣在「枪 ↔ 手」之间
## reparent（保全局）时本地变换会膨胀 1/0.9，换弹 settle 的 slerp 当场报
## 「非正交基」、reparent 残差闸红（实测 9.8mm）。弹匣 A 本就是枪的子节点，不用动。
func _wrap_viewmodel_scale() -> void:
    if GUN_SCALE>=0.999:return
    vm_scale_node=Node3D.new()
    vm_scale_node.name="ViewModelScale"
    vm_scale_node.scale=Vector3.ONE*GUN_SCALE
    vm_scale_node.position.z=VM_SHIFT_Z
    add_child(vm_scale_node)
    arms.reparent(vm_scale_node,false)
    weapon.reparent(vm_scale_node,false)
    for id in ["B","C"]:
        if mags.has(id):
            (mags[id] as Node3D).reparent(vm_scale_node,false)
    for slot in pouch_slots:
        (slot as Node3D).reparent(vm_scale_node,false)
    if hand_socket!=null:
        hand_socket.reparent(vm_scale_node,false)

## Move gun and calibrated shoulders forward together. ADS stays on its original ray.
func _presentation_pose(ads:float) -> Transform3D:
    var pose:Transform3D=super._presentation_pose(ads)
    pose.origin.z-=VIEW_FORWARD_M
    return pose
