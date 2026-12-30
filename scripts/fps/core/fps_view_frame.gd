class_name FpsViewFrame
extends RefCounted
## 第一人称画框契约（2026-11-04 视角统一立项）：所有持枪视图共用的取景规则
## 单一来源。各视图/profile 只准从这里读共用数值；逐枪差异只许存在于各枪
## profile 的 `frame` 适配数据里（腰射原点、目镜距、AK 的缩放/前移），且必须
## 落在本契约的包络与容差内。数值检查：tests/verify_view_frame.gd（手动套件，
## 读 tests/capture/capture_view_matrix.gd 产出的矩阵目录）。
##
## 数值依据（矩阵实测，1280x720、实验室口径）：
##   2026-11-04 首版按 ak/ar15 的持枪位反推地标；同日前移修订（制作人裁决：
##   旧画框偏后、枪托大面积入画）改以 ar15 前移后构图定标——腰射里枪托主体
##   出画、仅前端一线留在画面角落，其余枪按同一目视判据逐枪拟合（各枪前移量
##   与实测值见 view_unify/report.md）。AK 按制作人裁决冻结在首版标定
##   （"AK 还行，不动"），与 scar_l（同 AK 视图与 frame 数据）列为明文例外。
##   ADS 瞄具锚点偏心全队 ≤ 0.0006（构造性居中，ADS 由瞄具锚点独立解算、
##   不随腰射原点变）；占比为可见帧减藏枪帧的像素包围盒。

## VM 相机视场角：V4 手臂按 75° 标定，导演线（ak/ar/cs01/smg/special/pistol/knife）
## 全部枪只用这一个数。profile 里不许再写别的 view_fov。
const VM_FOV := 75.0
## 霰弹线（m870/m870_realism，独立导演）例外 72°：制作人 2026-10-25 裁决霰弹在
## 视野里要显得大，且生产实效一直是 WeaponManager._select_director 钉的 72
## （grip_profile 与 FpsShotgunProfile 旧写的 64 从未在生产生效，2026-11-04 对齐到 72）。
const SHOTGUN_VM_FOV := 72.0

## 腰射主握把锚点（WPN_Grip_R）的共用落点：定标枪 ar15 前移后实测 (0.699, 1.007)。
const GRIP_TARGET := Vector2(0.70, 1.01)
## 全队包络（uv）：前移后实测 x 0.626..0.725、y 0.797..1.095，四边各放
## 约 0.03 余量。定标枪另有 ±0.01 的钉死容差（见验证套件）。
const GRIP_BOX := Rect2(0.60, 0.76, 0.17, 0.37)
## 握把落点例外（不查包络、改按各自基线钉死，理由见验证套件 GRIP_PINNED）：
##   ak / scar_l —— 制作人 2026-11-04 裁决 AK 持枪位冻结，scar_l 与 ak 同视图
##     同 frame 数据不可分，一并冻结（基线 (0.685, 1.047)，即首版标定值）；
##   qbz —— 牛犊式布局，握把锚点在机匣后段，全队画框下其投影落到画面下沿外
##     （实测 (0.827, 1.574)），属布局几何而非取景漂移；改按占比带 + ADS 居中判。

## ADS 契约：瞄具锚点（OPTIC_Aperture，无瞄具时 WPN_SightRear）落在屏幕中心，
## 容差 0.01 uv（实测全队 ≤0.0006，留 16 倍余量给瞄具变体）。
## 目镜距（relief）字段口径：ADS 位姿下瞄具锚点到相机的距离（米），存放处
## 逐枪不同——AR 家族在 profile.frame.relief、cs01/vk9/special 在各自 profile
## 的 eye_relief_m、p17 在 PistolProfile、AK 在其冻结视图内、m870 在其独立
## 视图解算。数值不设全队统一数（各家锚点构造不同、数字不可通约），但标定
## 判据全队统一：2026-11-04 包三按「ADS 托顶黑影」逐枪重标定——加大 relief
## 使整枪远离相机、枪托顶部退出瞄具视野下缘（黑影 = ADS 帧内与底边连通的
## 暗色枪体像素占比，像素差口径与占比检查同源）；取黑影消除或显著减轻且
## 瞄具画面仍清晰可读的最小加深量。重标定结果（实测有效值）：ak 0.187
## （冻结例外：其 ADS 无托顶穹影、暗色连通域 1.49% 为机匣/弹匣，不动）、
## ar 0.34→0.44、qbz 0.40→0.50、br01 0.50→0.58、cs01 0.44→0.50、
## vk9 0.30→0.42、special 0.50→0.58、p17 0.30（无黑影，不动）。
## cs01 的上限由臂展决定：0.52 时换弹在高 ADS 混合采样下左腕目标超臂展
## 4.8mm（fps_cs01 的 solver 断言），0.50 黑影同为 0 且全绿，故止于 0.50。
## m870 0.60/0.63（例外：木托顶为带纹理枪体、黑影 ≈0，不硬改）。
## 改 relief 必须同步改对应家族套件的标定钉（ar/cs01/vk9 各有一处）。
const ADS_DEV_TOL := 0.01

## 肘部极点（视图空间，按左右手）：ak V4 / 手枪 / 匕首 / m870（grip_profile.json）
## 早已共用这一组；ar/cs01/smg 三家 2026-11-04 由 (−0.8,−0.5,0)/(0.48,−0.47,−0.20)
## 收编至此。AK V4 再按其整套缩放做相似变换换算（视图内部处理）。
const POLE_R := Vector3(0.45, -0.85, -0.05)
const POLE_L := Vector3(-0.65, -0.85, -0.20)

## AK 家族视图缩放与前移（2026-10-25 制作人裁决的基准值）：逐枪 frame 数据
## 可覆盖，缺省即此值。VM_SHIFT_Z 由视图按 (1−scale)×(眼距+前移) 现算，不单存。
const AK_GUN_SCALE := 0.90
const AK_VIEW_FORWARD_M := 0.06

## 手臂蒙皮网格的视锥剔除余量（米）：引擎按骨骼姿态算的包围盒在手臂伸展
## 姿态下会把整块手套/袖管剔掉（2026-11-04 画框前移标定实测：ar15 握把前移
## 0.05m 即触发，骨骼与接触误差均正常、纯渲染剔除）。视图模型常驻画面，
## 剔除本无收益；余量只放大引擎算出的包围盒，不覆盖它——与 fps_v4_refiner
## 「不设 custom_aabb」的教训不冲突。各视图在手臂实例化后调 widen_arm_culling。
const ARM_CULL_MARGIN := 1.0


## 左肩根后移（制作人 2026-11-04 裁决）：腰射画面左下角的袖根穹顶
## （e19ff249 延伸+穹顶收口的那一团）不该展示出来，左大臂肩膀处整体
## 往后/往下退出画框。实现必须是纯旋转：本项目骨骼契约是 rotation-only
## （verify_*_fps 的 "rotation-only rig" 断言钉死每根骨的姿态位置/缩放
## 恒等于基线，平移骨骼是被明文禁止的 hack）。故不平移任何骨骼，而是给
## clavicle.L 叠加一个视图空间的滚转（轴≈镜头光轴、略向外倾）：锁骨到
## 上臂根的力臂约 0.21m，滚转把上臂根甩向左下——根部出画，手的 IK 目标
## （握把/护木/弹匣/拉机柄）一律不动，纯旋转 IK 从新根部重解。
## 量级受臂展余量约束（ar15 腰射实测：左腕目标已用掉臂展 0.491/0.531、
## 余量仅约 0.04m）：滚转 0.61 rad 时上臂根位移实测（视图空间）
## (+0.047, −0.090, +0.015)m——垂降 90mm 为主、后移 15mm、内收 47mm
## （滚转弧的固有分量），沿臂向投影约 +0.033m，恰在余量内；画面上
## 根部向下内收退出画框下缘（数值由 ar 家族三态捕获标定）。
## cs01 只有穹顶冠部擦入下缘，其视图用更小的本家角度（见其同名常量）。
const ROOT_RECESS_AXIS_L := Vector3(-0.294, 0.0, 0.956)
const ROOT_RECESS_ANGLE_L := 0.61

## IK 解算前调用：给 clavicle.L 的姿态旋转叠加视图空间滚转（轴 axis_view、
## 角 angle，均视图空间）。各视图 sample() 每帧先由动画 seek 重置姿态、
## 再调本函数，故偏移不累积；只改旋转，姿态位置/缩放恒不动。
static func apply_left_root_recess(skeleton: Skeleton3D, view_basis: Basis, axis_view: Vector3, angle: float) -> void:
    var bone := skeleton.find_bone("clavicle.L")
    if bone < 0:
        return
    var parent := skeleton.get_bone_parent(bone)
    if parent < 0:
        return
    var parent_basis := (skeleton.global_transform * skeleton.get_bone_global_pose(parent)).basis
    var r_world := Basis(view_basis * axis_view.normalized(), angle)
    var r_parent := parent_basis.inverse() * r_world * parent_basis
    var q := r_parent.get_rotation_quaternion() * skeleton.get_bone_pose_rotation(bone)
    skeleton.set_bone_pose_rotation(bone, q)
    skeleton.force_update_all_bone_transforms()


static func widen_arm_culling(root: Node) -> void:
    var stack: Array[Node] = [root]
    while not stack.is_empty():
        var n: Node = stack.pop_back()
        if n is MeshInstance3D:
            (n as MeshInstance3D).extra_cull_margin = ARM_CULL_MARGIN
        for c in n.get_children():
            stack.append(c)

## 腰射占比带：枪身像素包围盒宽/高占画面比，按枪类别（2026-11-04 前移后
## 矩阵实测包络，四边各放约 0.03）。步枪带成员为 ar15/ar_longrail/br01/qbz/
## cs01；ak/scar_l 冻结画框的占比 (0.287, 0.500) 在带外，按例外钉死（验证套件
## OCC_PINNED），不进本带。
const OCC_BANDS := {
    "rifle": {"w": Vector2(0.17, 0.38), "h": Vector2(0.31, 0.47)},
    "smg": {"w": Vector2(0.26, 0.35), "h": Vector2(0.48, 0.58)},
    "special": {"w": Vector2(0.38, 0.50), "h": Vector2(0.41, 0.60)},
    "pistol": {"w": Vector2(0.11, 0.19), "h": Vector2(0.34, 0.42)},
    "shotgun": {"w": Vector2(0.12, 0.24), "h": Vector2(0.35, 0.48)},
}

const GUN_CLASS := {
    "ak": "rifle", "scar_l": "rifle", "ar15": "rifle", "ar_longrail": "rifle",
    "br01": "rifle", "qbz": "rifle", "cs01": "rifle",
    "vk9": "smg", "m490": "special", "ir40": "special",
    "p17": "pistol", "m870": "shotgun", "m870_realism": "shotgun",
}


static func occ_band(gun_id: String) -> Dictionary:
    return OCC_BANDS.get(String(GUN_CLASS.get(gun_id, "")), {})


static func expected_fov(gun_id: String) -> float:
    return SHOTGUN_VM_FOV if GUN_CLASS.get(gun_id, "") == "shotgun" else VM_FOV
