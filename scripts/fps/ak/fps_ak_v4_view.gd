extends "res://scripts/fps/ak/fps_ak_reload_view.gd"
## Independent first-person remodel adapter. v3/Stage02 and world characters remain separate.
const V4Materials=preload("res://scripts/fps/ak/fps_v4_materials.gd")
const Refiner=preload("res://scripts/fps/ak/fps_v4_refiner.gd")
var refine_report:Dictionary={}
## W3c：整副手臂相对视图后移/下沉，肩膀不再贴在眼前 —— 左臂能伸开，前臂从画面左下斜着伸向护木，
## 托护木的手腕不用硬折（腕部弯折 ~75° → ~10°，手套腕口不再从袖口里戳出来）。
## 只在 _ready 里 contact/reference 标定之后挪，枪与手的接触关系不受影响。
const Frame=preload("res://scripts/fps/core/fps_view_frame.gd")
## 画框数据（画框契约 FpsViewFrame）：导演在 add_child 前按 Profiles.ak() 的
## frame 写入本变量；实验室直用时为空 → 用契约基准值，与旧常数逐值相同。
## view_forward_m：整副手臂相对视图后移量（Camera-space -Z，物理网格与骨骼
## 尺寸不动）；gun_scale：整套视图模型等比缩放（2026-10-25 制作人观感裁决：
## 视角与距离不动、枪身整体缩小一点——缩整套而非只缩枪，是因为接触标定 /
## 换弹时间轴 / 支撑手 profile 全按原尺寸互相标定，等比缩放是相似变换、
## 内部关系一个不破；只缩枪身实测会让弹匣钩点偏 41mm、前臂连续性超 45° 闸）。
var frame_data:Dictionary={}
var gun_scale:=Frame.AK_GUN_SCALE
var view_forward_m:=Frame.AK_VIEW_FORWARD_M
var vm_scale_node:Node3D
## 前移补偿：把缩放壳沿 -Z 推 (1-缩放)×ADS 眼距，ADS 的镜-眼距离与表观大小基准不变
func _vm_shift_z() -> float:
    return -(1.0-gun_scale)*(TARGET_EYE_DISTANCE+view_forward_m)
func _get_arms_asset() -> String:
    return "res://assets/fps/ak/hands_v4/arms_ads.gltf"
func _ready() -> void:
    super._ready()
    if not failure.is_empty():return
    shapes=HandPose.load_shapes("res://assets/fps/ak/hands_v4/grip_shapes.json")
    support_profile=JSON.parse_string(FileAccess.get_file_as_string("res://assets/fps/ak/hands_v4/support_grip.json"))
    if not frame_data.is_empty():
        gun_scale=float(frame_data.get("gun_scale",gun_scale))
        view_forward_m=float(frame_data.get("view_forward_m",view_forward_m))
    arms.position+=Vector3(0.0,-0.03,0.22-view_forward_m)
    _wrap_viewmodel_scale()
    twist_center_override={"L":0.0,"R":0.0}
    # 极点（契约共用集）按同一相似变换换算：to_global 在视图根上算，手臂已挪进
    # 缩放壳，不换算的话肘部摆向会漂（W*pole = gun_scale*pole + z 前移量）
    pole_offset["L"]=Frame.POLE_L*gun_scale+Vector3(0,0,_vm_shift_z())
    pole_offset["R"]=Frame.POLE_R*gun_scale+Vector3(0,0,_vm_shift_z())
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
    if gun_scale>=0.999:return
    vm_scale_node=Node3D.new()
    vm_scale_node.name="ViewModelScale"
    vm_scale_node.scale=Vector3.ONE*gun_scale
    vm_scale_node.position.z=_vm_shift_z()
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
    pose.origin.z-=view_forward_m
    return pose
