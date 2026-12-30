class_name HumanoidRig
extends Node3D
## CQB 方块人关节树（方案 A：Node3D 关节树 + 程序化姿势）。
##
## 为什么是 Node3D 而不是 Skeleton3D：
##   方块风每个方块 100% 权重绑一根骨头，关节树和骨骼蒙皮在画面上没有区别，
##   但 Node3D 完全绕开了 Godot 4.7 刚改掉的 Skeleton3D / Animation 烘焙那批 API。
##   以后真要升级成 Skeleton3D，这套骨名与比例可以原样搬过去。
##
## 骨表与比例来自 cqb_anim 套件里已通过 27 项数值验证的 BONE_TABLE，
## 左右命名沿用 Godot 约定：角色朝 -Z，右手边 = +X，所以 _L 在 -X、_R 在 +X。
##
## 旋转符号（txt 里那条，别弄反）：
##   四肢默认垂下指向 -Y。绕 X 轴转 θ 后 (0,-1,0) → (0,-cosθ,-sinθ)，
##   角色正面是 -Z，所以 **rotation.x 为正 = 肢体向前抬**。
##   膝盖往身后折 → shin.rotation.x 为负；手肘往前折 → lowerarm.rotation.x 为正。

# ================================================================ 骨表

## {name, parent, pos}。pos 是该关节**在父关节空间**里的位置（米）。
## 这里只列中轴 + 左半边，右半边由 _build_side 镜像生成。
## 人形总高 1.78m，脚底在 y≈0，髋关节在 y=0.86。
const SKELETON := [
    {"name": "Root",       "parent": "",            "pos": Vector3(0, 0.00, 0)},
    {"name": "Hips",       "parent": "Root",        "pos": Vector3(0, 0.86, 0)},
    {"name": "Spine",      "parent": "Hips",        "pos": Vector3(0, 0.16, 0)},
    {"name": "Chest",      "parent": "Spine",       "pos": Vector3(0, 0.16, 0)},
    {"name": "Neck",       "parent": "Chest",       "pos": Vector3(0, 0.22, 0)},
    {"name": "Head",       "parent": "Neck",        "pos": Vector3(0, 0.10, 0)},
    {"name": "Shoulder_L", "parent": "Chest",       "pos": Vector3(-0.10, 0.18, 0)},
    {"name": "UpperArm_L", "parent": "Shoulder_L",  "pos": Vector3(-0.17, 0.00, 0)},
    {"name": "LowerArm_L", "parent": "UpperArm_L",  "pos": Vector3(0, -0.34, 0)},
    {"name": "Hand_L",     "parent": "LowerArm_L",  "pos": Vector3(0, -0.30, 0)},
    {"name": "Thigh_L",    "parent": "Hips",        "pos": Vector3(-0.12, -0.02, 0)},
    {"name": "Shin_L",     "parent": "Thigh_L",     "pos": Vector3(0, -0.38, 0)},
    {"name": "Foot_L",     "parent": "Shin_L",      "pos": Vector3(0, -0.34, 0)},
]

# ================================================================ 部件表

## {bone, size, offset, group}。offset = 相对该关节原点的位移。
## 网格挂在关节下但重心按骨长往前挪，这样旋转才绕真正的关节走 ——
## 原来整条腿是一个方块、绕自己的中心转，髋是原地不动的，腿在地板里划。
const PARTS := [
    {"bone": "Head",  "size": Vector3(0.34, 0.30, 0.34), "offset": Vector3(0, 0.13, 0),    "group": "skin"},
    {"bone": "Head",  "size": Vector3(0.38, 0.12, 0.38), "offset": Vector3(0, 0.27, 0),    "group": "helmet"},
    {"bone": "Chest", "size": Vector3(0.42, 0.34, 0.25), "offset": Vector3(0, 0.10, 0),    "group": "cloth"},
    {"bone": "Chest", "size": Vector3(0.46, 0.28, 0.30), "offset": Vector3(0, 0.09, 0.02), "group": "vest"},
    {"bone": "Spine", "size": Vector3(0.32, 0.18, 0.22), "offset": Vector3(0, 0.08, 0),    "group": "cloth"},
    {"bone": "Hips",  "size": Vector3(0.38, 0.24, 0.26), "offset": Vector3(0, 0.04, 0),    "group": "cloth"},
]

const SIDE_PARTS := [
    {"bone": "UpperArm", "size": Vector3(0.15, 0.34, 0.17), "offset": Vector3(0, -0.17, 0),     "group": "cloth"},
    {"bone": "LowerArm", "size": Vector3(0.14, 0.30, 0.16), "offset": Vector3(0, -0.15, 0),     "group": "skin"},
    {"bone": "Hand",     "size": Vector3(0.14, 0.13, 0.17), "offset": Vector3(0, -0.07, -0.01), "group": "skin"},
    {"bone": "Thigh",    "size": Vector3(0.18, 0.38, 0.20), "offset": Vector3(0, -0.19, 0),     "group": "cloth"},
    {"bone": "Shin",     "size": Vector3(0.16, 0.34, 0.19), "offset": Vector3(0, -0.17, 0),     "group": "cloth"},
    {"bone": "Foot",     "size": Vector3(0.19, 0.11, 0.28), "offset": Vector3(0, -0.06, -0.05), "group": "boots"},
]

## 手铐／束带共同的挂点：**身后**腰窝（Hips 局部，+Z 才是背后）。
## 嫌犯上铐与人质被绑共用这一个常量 —— 两处本来就是同一个「双手并到身后」的姿势，
## 分头写死就会出现一处改对了、另一处还浮在小腹上。与 POSE_CUFFED 的解算目标同一点。
const BIND_LOCAL := Vector3(0.0, -0.02, 0.21)

# ================================================================ 姿势库
#
# 单位是度，写成度数好对照着调，运行时转弧度。

## 低姿持枪：枪口朝下前方，室内移动常用。
##
## 手臂角度**不是拍脑袋写的**，是 solve_gunhold.gd 用坐标下降反解出来的：
## 让 Hand_R / Hand_L 精确落在 HumanoidRig.GRIP_LOCAL / FORE_LOCAL 上，残差 0.2mm。
## 肘部夹角因此是自然的 97.6°（右手）/ 139.2°（左手）。
## 改动 WEAPON_MOUNT 或臂长之后**必须重跑那个求解器并把数字贴回来**，
## probe_gunhold.gd 会立刻报出来。
##
## 顺带说明：relaxed 和 aim 的解**完全一样** —— 因为肩点和握持点都刚性挂在 Chest 上，
## Chest 俯仰会把两者一起转掉，手臂的局部解不受影响。
const POSE_RELAXED := {
    "UpperArm_L": [35.1, 0.0, 34.3], "LowerArm_L": [40.8, 0.0, 0.0],
    "UpperArm_R": [-3.1, 0.0, -35.4], "LowerArm_R": [82.4, 0.0, 0.0],
    "Chest": [3.0, 0.0, 0.0], "Head": [-2.0, 0.0, 0.0],
}

## 举枪瞄准：**两条上臂各往前抬 ~19°，小臂与肘角一个字不动**（solve_poses.gd 解的）。
##
## 为什么只有这一种改法：枪刚性挂在右手上，手的朝向 = 肩+肘绕 X 的累积角。
## 试过让求解器自由找姿势，三种都废 ——
##   · 锁「手到某个高点」→ 肘关节反折 -180°~-225°（断臂）
##   · 再锁上「枪口朝向」→ 手就够不高了（4 个自由度对 5 个约束）
##   · 锁「ua.x + la.x 之和」→ 看着保住了 X，但 z 角一转枪就偏 40°
## 只锁**偏航与翻滚**、把俯仰交给运行时的 `_set_gun_pitch` 伺服之后，解变成：
## 上臂抬 19.4° → 枪口从 1.15m 抬到 1.40m（眼线 1.65m），偏航 0.0°、肘 R98°/L139°，
## 唯一多出来的是 21.6° 的初始仰角，伺服在 ~0.3s 内压回目标 —— 读起来正是"抬枪压向你"。
##
## 旧版这里的手臂角度与 relaxed **逐字相同**（当时的理由是"解一样"），于是敌人散步和
## 朝你开枪是同一个姿势，而 `set_pose_named("aim")` 全项目没有任何运行时代码调用过。
const POSE_AIM := {
    "UpperArm_L": [54.5, 0.0, 33.8], "LowerArm_L": [40.9, 0.0, 1.0],
    "UpperArm_R": [16.3, 0.0, -35.4], "LowerArm_R": [82.4, 0.0, 0.0],
    "Chest": [5.0, 0.0, 0.0], "Head": [-7.0, 0.0, 0.0],
}

## 双膝跪地的**腿部**。这是整套跪姿的地基，kneel / cuffed 共用。
##
## 数字不是拍出来的，是 tests/solve_kneel.gd 用坐标下降搜出来的：
## 代价函数直接量真实 MeshInstance3D 包围盒的世界坐标，让胫骨和脚掌同时贴地、
## 脚踝落在髋正下方（重心不前倾）。闭式初值实测把整条腿扎进地下 9.3cm，搜出来的这组：
##   膝盖 y=0.113 / 脚踝 y=0.134 / 胫骨最低 0.015 / 脚掌最低 0.016 —— 全部贴地不插地。
##
## 三个容易踩的坑：
##   1. 小腿局部角是 **-157.5°**（不是世界角）。它大到看着离谱是对的：
##      坐着往后折的膝盖本来就接近对折，真实感来自这里。
##   2. **Foot 关节必须单独给 93.6°**。小腿转到接近水平后，脚掌盒的「厚度方向」
##      会跟着转成竖直 —— 不补偿的话脚会像踩高跷一样立起来。抵消掉才平贴。
##   3. 膝盖要略外张（Z ±4°），理由同 POSE_HANDS_UP 的外展符号。
const POSE_KNEEL_LEGS := {
    "Thigh_L": [63.8, 0.0, -4.0], "Shin_L": [-157.5, 0.0, 0.0], "Foot_L": [93.6, 0.0, 0.0],
    "Thigh_R": [63.8, 0.0, 4.0], "Shin_R": [-157.5, 0.0, 0.0], "Foot_R": [93.6, 0.0, 0.0],
}

## 双膝跪 + 双手高举：敌人投降、平民获救都用这一个姿势。
##
## 原来这里是「单膝跪 + 举手」，平民获救是「两腿对称下蹲」—— 后者玩家一眼看不出
## 是蹲是跪（髋降了但腿的角度没跟着改，人只是矮了一截）。既然规则要统一，
## 就全部收敛成**双膝跪**：投降的敌人举着枪跪下，获救的平民举着手跪下。
## 两人靠「头上有没有白旗 / 手上有没有枪」区分，不靠腿。
const POSE_KNEEL := {
    "UpperArm_L": [150.0, 0.0, -24.0], "LowerArm_L": [25.0, 0.0, 0.0],
    "UpperArm_R": [150.0, 0.0, 24.0], "LowerArm_R": [25.0, 0.0, 0.0],
    "Chest": [-4.0, 0.0, 0.0], "Head": [-8.0, 0.0, 0.0],
}

## 上铐 / 被绑：双膝跪 + **两只手腕并到身后腰窝**。
##
## 角度是 solve_poses.gd 反解的（目标：Hips 局部 x ±0.10 / y −0.02 / z **+0.22**，
## +Z 才是身后），残差 0.2mm、肘部 131°。
## 旧版写成了 [28, 0, ∓10] + [82, 0, ±18] —— 那两个正 X 角是把前臂往**身前**折，
## 探针量出来两手在髋前方 0.42m、彼此张开 0.85m（比肩还宽）、还高出髋 0.35m。
## 根因记在案：这轮重构把 `cuffs.position` 的 z 从 +0.26（身后）改成了 −0.20（身前），
## 然后新写的注释把"本来就挂在身前"当成既定事实来解释姿势 —— 符号读反了一次，
## 于是「双手背后」的玩法与注释，配上了一副摊在身前的小臂。现在三处一起回到身后。
const POSE_CUFFED := {
    "UpperArm_L": [-2.8, 0.0, 16.0], "LowerArm_L": [-48.7, 0.0, 4.3],
    "UpperArm_R": [-2.8, 0.0, -16.0], "LowerArm_R": [-48.7, 0.0, -4.3],
    "Chest": [6.0, 0.0, 0.0], "Head": [5.0, 0.0, 0.0],
}

## 倒地：整个 rig 根节点会被转躺平，这里只把手脚收一点。
## 腿保持接近伸直 —— 根节点转 90° 之后，垂着的腿正好躺在地上。
const POSE_DOWNED := {
    "UpperArm_L": [24.0, 0.0, 34.0], "LowerArm_L": [40.0, 0.0, 0.0],
    "UpperArm_R": [24.0, 0.0, -34.0], "LowerArm_R": [40.0, 0.0, 0.0],
    "Thigh_L": [12.0, 0.0, 0.0], "Shin_L": [-26.0, 0.0, 0.0],
    "Thigh_R": [6.0, 0.0, 0.0], "Shin_R": [-34.0, 0.0, 0.0],
}

# ================================================================ 五官挂点

## 眼睛在**头关节局部空间**里的位置。三处角色（嫌犯／队友／人质的蒙眼布）共用这一份，
## 别再各自写死：原来各自挂 y=0.02，而头颅方块在 y ∈ [-0.02, 0.28]（PARTS 里 offset 0.13、
## 高 0.30），0.02 只到头颅下沿往上 13% —— 制作人实机指出「眼睛长在嘴上」。
## 0.155 = 头高 58%，落在鼻梁上方、且仍在头盔下沿（0.21）以内。
const EYE_LOCAL_X := 0.065
const EYE_LOCAL_Y := 0.155
const EYE_LOCAL_Z := -0.185
const EYE_SIZE := Vector3(0.06, 0.035, 0.02)

## 头颅方块在头关节局部空间的 y 区间，由 PARTS 里那块 cloth 头的 offset 与尺寸算出来 ——
## 回归断言眼睛落在这段的哪一档就靠它，改方块尺寸时断言会跟着动。
static func head_span_local() -> Vector2:
    for p in PARTS:
        if String(p["bone"]) == "Head" and String(p["group"]) == "cloth":
            var off := float(p["offset"].y)
            var half := float(p["size"].y) * 0.5
            return Vector2(off - half, off + half)
    return Vector2(-0.02, 0.28)

# ================================================================ 持枪挂点
#
# 枪挂在**右手 Hand_R 上**，不是挂在胸口 —— 手举起来，枪自然跟着手走。
#
# 原来挂 Chest 时，手是姿势算出来的、枪是挂上去的，两者之间**没有任何约束**：
# 于是「人已经双手举过头了，枪还扶在胸口」这种矛盾迟早会在别的姿势上再犯一次。
# 挂到手上之后这个矛盾从根上消失：枪的变换 = 手链的世界变换 × 下面这个常量。
#
# WEAPON_MOUNT 保留下来是**参考位置**（枪在 Chest 空间里的等效落点），
# 挂点常量就是由它反解出来的 —— 见 tests/solve_gunhand.gd。
# 反解保证了 relaxed/aim 两个持枪姿势下枪的世界位置和挂 Chest 时**分毫不差**，
# 所以瞄准方向、枪口朝向、俯仰补偿都不用重算。
const WEAPON_MOUNT := Vector3(0.05, -0.06, -0.28)   ## 参考落点（Chest 局部，米）
const WEAPON_BODY_OFFSET := Vector3(0, 0, -0.16)    ## 枪身相对挂点往前挪：枪托在身后、枪管朝前
const GRIP_LOCAL := Vector3(0.0, -0.085, 0.0)      ## 右手握持点（枪局部）
## 左手护木握持点（枪局部）。2026-11-04 随正式枪模重校：真枪的
## WPN_Support_L 锚点距握把 ak 0.273 / br01 0.293 / smg(vk9) 0.303 /
## m870 0.375（m），但臂链总长只有 0.64 且持枪位已用掉约 98% 行程——
## probe_gunhold 实测目标摆到 -0.28 时左手差 0.133 够不到（IK 夹在极限上）。
## 故 z 只前移到实测可达带内的 -0.165（-0.19 时静态误差 0.047、走路漂移
## 0.163 双双出探针线）：左手落在弹匣前/护木后段（握弹匣井的握法），
## y 按锚点高差（握把上方约 0.02~0.05）取 -0.05。旧值（-0.03, -0.15）是
## 方块枪时代按枪身中心 -0.16 定的。
const FORE_LOCAL := Vector3(0.0, -0.05, -0.165)

static var _weapon_hand_local := Transform3D()

## 枪在 Hand_R 局部空间里的变换（位置 + 朝向）。改动手臂解算角度后必须重跑
## solve_gunhand.gd 并把数字贴回来 —— probe_gunhold.gd 会立刻报出来。
##
## 注意这个基底**不是单位矩阵**：里面已经包含了 relaxed 姿势下手臂自身的朝向。
## 所以要改枪的俯仰时不能直接写 `_gun.rotation.x`（那会把整个基底冲掉），
## 必须在这个基底上再叠一个绕 X 的旋转，见 enemy.gd 的 _set_gun_pitch。
static func weapon_hand_local() -> Transform3D:
    if _weapon_hand_local == Transform3D():
        _weapon_hand_local = Transform3D(
            Basis.from_euler(Vector3(-79.72, 10.11, 25.41) * (PI / 180.0)),
            Vector3(-0.0493, 0.0139, -0.0680))
    return _weapon_hand_local

## 枪在右手上的基准变换（俯仰 0）。给 _set_gun_pitch 用：
## 实际基底 = 这个基底 × 绕 X 转 local_pitch。
static func weapon_hand_basis() -> Basis:
    return weapon_hand_local().basis


## 俯仰 θ 时枪在 Hand_R 空间里的完整变换 —— **绕右手握点转**，不是绕枪的局部原点。
## GRIP_LOCAL 在枪原点下方 8.5cm，绕原点转 30° 会把握把本身挪开 4.3cm（连右手都脱把）。
## 运行时（enemy.gd / buddy.gd 的 _set_gun_pitch）与探针共用这一个式子：
## 两边各写一份的话，探针量到的就是探针自己的枪，不是游戏里那把。
## 方块人零件工厂：原 enemy / buddy 各有一份逐字相同的 _part（P4-3 S1 收口至此）。
static func box_part(mat: StandardMaterial3D, size: Vector3, pos: Vector3) -> MeshInstance3D:
    var m := MeshInstance3D.new()
    var b := BoxMesh.new()
    b.size = size
    m.mesh = b
    m.material_override = mat
    m.position = pos
    return m


static func weapon_pitch_transform(pitch: float) -> Transform3D:
    var base := weapon_hand_local()
    var b2 := base.basis * Basis.from_euler(Vector3(pitch, 0.0, 0.0))
    var g := GRIP_LOCAL
    return Transform3D(b2, base.origin + base.basis * g - b2 * g)

## 姿势名 → 髋部整体高度（米）。跪姿靠降这个，比整体缩放靠谱得多。
## kneel/cuffed 的 -0.56 是 solve_kneel.gd 搜出来的：髋落到 0.30m，
## 配合 POSE_KNEEL_LEGS 才刚好让胫骨和脚掌同时贴地。
const POSE_HIPS_Y := {
    "relaxed": 0.0, "aim": 0.0, "downed": 0.0,
    "kneel": -0.56, "cuffed": -0.56,
}

# ================================================================ 运行时

var joints := {}              ## 骨名 -> Node3D
var _current := {}            ## 骨名 -> Vector3，已平滑（弧度）
var _target := {}             ## 骨名 -> Vector3，目标姿势（弧度）
var _additive := {}           ## 骨名 -> Vector3，每帧重算的叠加层
var _pose_name := "relaxed"
var _frozen := {}             ## 骨名 -> true，被一次性动作占住、本帧不插值的关节

@export var blend_speed := 9.0        ## 姿势切换的指数平滑速度
@export var walk_speed_ref := 3.2     ## 走路摆幅涨到 1 的速度阈值（米/秒）
@export var recoil_decay := 7.0       ## 后坐力衰减速度
@export var flinch_decay := 3.2       ## 受击硬直衰减速度
@export var aim_weight := 0.6         ## 瞄准叠加权重 0~1

var walk_phase := 0.0        ## 走路周期相位
var step_serial := 0         ## 每跨过一个 π（半步）加 1，外部靠它判断该不该响脚步
var recoil := 0.0            ## 开枪时置 1，随后衰减
var flinch := 0.0            ## 被击中时置 1，随后衰减
var flinch_roll := 0.0        ## 受击侧倾方向 -1 / 0 / +1
var aim_pitch := 0.0         ## 瞄准前俯，度
var aim_yaw := 0.0           ## 瞄准侧转，度
var tremble := 0.0           ## 抖动强度 0~1（被绑着的人会发抖）

## 蹲与探头：**连续叠加层，不是命名姿势**。
## 命名姿势会被 `Enemy._sync_pose()` 每帧按 state 抢回去（探针第一次就是这么错的：
## 外部 `set_pose_named("kneel")` 下一帧就变回 `relaxed`），而叠加层走 `update()` 的
## `_additive` 通道，与状态机各写各的，谁也不覆盖谁。
## 腿部四个数**是 solve_crouch.gd 搜出来的**（代价函数直接量真实盒子的世界坐标）：
## 脚掌平贴地面 0.020、胫骨不插地、膝盖前伸到 z=-0.285、脚踝留在髋下方 0.043m。
## 闭式初值当年把整条腿扎进地下 9.3cm，这条教训写在 POSE_KNEEL_LEGS 上面。
var crouch := 0.0            ## 0 站 ~ 1 深蹲（外部每帧写目标值，内部自己平滑）
var lean := 0.0              ## -1 左探 ~ +1 右探：上半身侧倾，配合脚下次横移就是探头
const CROUCH_HIPS_DROP := 0.360   ## 蹲下髋部降多少米（0.86 → 0.50，比跪的 0.56 高）
const CROUCH_THIGH := 48.8        ## 大腿前抬，度
const CROUCH_SHIN := -123.5       ## 小腿局部角（大到看着离谱是对的，与跪的 -157.5 同理）
const CROUCH_FOOT := 74.4         ## 脚掌单独补偿角，不给人就踩高跷（跪姿同款坑）
const CROUCH_TORSO := 12.0        ## 躯干前倾配平
const CROUCH_HEAD_LIFT := 8.0     ## 头反向抬，否则前倾 12° 变成"盯着地面"
const LEAN_TORSO := 18.0          ## 上半身侧倾，度（原文要 0.3~0.4rad ≈ 17~23°）
const LEAN_HEAD_COUNTER := 6.0    ## 头反向回一点，眼睛才不会跟着歪到地板上
var _crouch_cur := 0.0
var _lean_cur := 0.0
@export var crouch_blend := 9.0   ## 蹲/探头的平滑速度（比姿势插值快，玩家要读得出"他缩回去了"）

var _loco := {}              ## 走路腿部叠加（度）
var _loco_amp := 0.0
var _tremble_phase := 0.0
const _HIP_Y := 0.86

# --- 静止即跳过 ---
# 关节树要跟着每个角色每帧跑（场上十几个角色），而绝大多数帧里什么都没变：
# 站着不动的巡逻兵、跪着的俘虏、躺着的尸体。每帧都重算一遍 20 个关节纯属浪费，
# 而这份开销会挤占主循环时间 —— main.tscn 的门/导航判定是**逐物理步**量的，
# 帧时间一变，「物理服务器里的坐标落后场景树一帧」这件事就会咬人。
# 所以记一个版本号：只有姿势、瞄准参数、冻结集合或衰减项真的在动时才重算。
var _rev := 0
var _last_rev := -1
var _last_aim := Vector3(999.0, 999.0, 999.0)   # pitch, yaw, weight
var _last_moving := false
var _settling := false          ## 姿势还在往目标走（早退要放行，否则姿势永远平滑不到位）

# ================================================================ 构建

## materials: {"cloth":…, "skin":…, "vest":…, "helmet":…, "boots":…, "eyes":…}
func build(materials: Dictionary) -> void:
    for b in SKELETON:
        _add_joint(String(b["name"]), String(b["parent"]), b["pos"])
    _build_right_side()

    for p in PARTS:
        _box(String(p["bone"]), p["size"], p["offset"], String(p["group"]), materials)
    for p in SIDE_PARTS:
        for s in ["L", "R"]:
            var off: Vector3 = p["offset"]
            if s == "R":
                off.x = -off.x
            _box("%s_%s" % [p["bone"], s], p["size"], off, String(p["group"]), materials)

    for b in joints:
        _current[b] = Vector3.ZERO
        _additive[b] = Vector3.ZERO
        _target[b] = Vector3.ZERO
    set_pose(POSE_RELAXED)
    _snap_to_target()


func _add_joint(name: String, parent: String, pos: Vector3) -> void:
    var j := Node3D.new()
    j.name = name
    j.position = pos
    if parent == "":
        add_child(j)
    else:
        joints[parent].add_child(j)
    joints[name] = j


## 镜像出右半边：父级若是 _L 结尾就映射到 _R，保证先建父再建子。
## 注意是取反 x（SKELETON 里 _L 的 x 已经是负的），不是乘。
func _build_right_side() -> void:
    for b in SKELETON:
        var name := String(b["name"])
        if not name.ends_with("_L"):
            continue
        var parent := String(b["parent"])
        if parent.ends_with("_L"):
            parent = parent.substr(0, parent.length() - 2) + "_R"
        var pos: Vector3 = b["pos"]
        _add_joint(name.substr(0, name.length() - 2) + "_R", parent,
            Vector3(-pos.x, pos.y, pos.z))


func _box(bone: String, size: Vector3, offset: Vector3, group: String,
        materials: Dictionary) -> void:
    if group == "cloth" and (bone.begins_with("Thigh_") or bone.begins_with("Shin_")) and materials.has("pants"):
        group = "pants"
    var j: Node3D = joints.get(bone)
    if j == null:
        push_warning("[HumanoidRig] 部件引用了不存在的骨：" + bone)
        return
    var mi := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    mi.mesh = box
    mi.position = offset
    var mat: StandardMaterial3D = materials.get(group)
    if mat != null:
        mi.material_override = mat
    j.add_child(mi)


func _group_of(bone: String) -> String:
    for p in PARTS:
        if String(p["bone"]) == bone:
            return String(p["group"])
    return "cloth"

# ================================================================ 姿势

## 传字典（一般是 POSE_* 常量）。角度单位是度。
func set_pose(p: Dictionary) -> void:
    _target.clear()
    for k in p:
        var v: Array = p[k]
        _target[String(k)] = Vector3(deg_to_rad(v[0]), deg_to_rad(v[1]), deg_to_rad(v[2]))
    _rev += 1
    _settling = true


## 切到具名姿势。名字决定髋部高度。
##
## kneel / cuffed 共用 POSE_KNEEL_LEGS：**所有「非战斗的地面姿态」都是双膝跪**。
## 这不是省事，是玩家提的要求 —— 原来的「下蹲」既不像蹲也不像跪（髋降了但腿的角度
## 没跟着改），现在统一成一种，一眼就能读出「他不在战斗姿态」。
func set_pose_named(n: String) -> void:
    _pose_name = n
    match n:
        "kneel":
            set_pose(_with_kneel_legs(POSE_KNEEL))
        "cuffed":
            set_pose(_with_kneel_legs(POSE_CUFFED))
        "downed":
            set_pose(POSE_DOWNED)
        "aim":
            set_pose(POSE_AIM)
        _:
            set_pose(POSE_RELAXED)


## 把跪姿的腿并进上半身姿势。腿部参数是搜出来的、上半身是手调的，分开放正好各自维护。
func _with_kneel_legs(upper: Dictionary) -> Dictionary:
    var out := upper.duplicate()
    for k in POSE_KNEEL_LEGS:
        out[k] = POSE_KNEEL_LEGS[k]
    return out


func pose_name() -> String:
    return _pose_name


## 一次性动作期间占住某些关节，姿势插值不再覆盖它们。
## txt 里点名的坑：Tween 和每帧的姿势插值抢同一个 rotation 会打架。
func freeze(joint_names: Array) -> void:
    for n in joint_names:
        _frozen[String(n)] = true
    _rev += 1


func unfreeze(joint_names: Array = []) -> void:
    if joint_names.is_empty():
        _frozen.clear()
    else:
        for n in joint_names:
            _frozen.erase(String(n))
    _rev += 1


func is_frozen(joint_name: String) -> bool:
    return _frozen.has(joint_name)


## 立刻到位，不做平滑（生成时用，免得第一帧从零插值弹一下）
func _snap_to_target() -> void:
    for name in joints:
        _current[name] = _target.get(name, Vector3.ZERO)
        joints[name].rotation = _current[name]
    _settling = false


# ================================================================ 两骨解析 IK
#
# 为什么必须有（2026-10-12 第 3 批 3C）：枪是 Hand_R 的子节点，`_set_gun_pitch` 转的是
# 枪自己的 basis —— 握点跟着枪走、手不动。俯仰 30° 时左手离护木实测约 7cm，
# 画面上就是"托着空气开枪"。老姿势表是 solve_gunhold.gd 反解出来的（残差 0.2mm），
# 但它只解了**俯仰 0°** 那一帧，而 probe_gunhold 也只在 0° 量手，所以这个洞从来没红过。
#
# 解法：给定肩（固定）与目标手位，余弦定理解出肘的位置，极向量决定肘往哪边弯，
# 再把两条骨的对齐转成各自的局部欧拉。骨长从 SKELETON 取，不在这里写第二份。

## 左手被"钉"在哪支枪的护木上。存**引用**不存快照 —— 枪挂在 Hand_R 下，走路摆臂时
## 整条手链每帧都在动，存快照量到的就是"手慢一帧"（实测巡逻中左手离护木 3.9cm，站住才归零）。
var _ik_gun: Node3D = null
## 上一次解算时枪的世界变换：只有它真的变了才置 _rev。不做这个判断就得每帧 _rev += 1，
## 那等于把 update() 的静止早退整个废掉 —— idle 的人本来一帧都不用算。
var _ik_gun_xf := Transform3D()
## 左肘要偏向的方向，在**角色自己的**局部系里（-X 是他的左外侧、-Y 向下、+Z 略靠后）。
## 不能用世界轴：人朝南站着时世界 -X 是他背后，肘会被拽进身子里侧。
const GUN_POLE_LOCAL := Vector3(-0.45, -0.55, 0.15)


static func _bone_len(name: String) -> float:
    for b in SKELETON:
        if String(b["name"]) == name:
            return absf((b["pos"] as Vector3).y)
    push_warning("[HumanoidRig] 量不到的骨长：" + name)
    return 0.3


## 「左手托护木」这一条规矩的唯一落点：哪几个姿势双手在枪上、肘往哪边弯、枪不在手里怎么办。
## 敌人、队友、探针、出图脚本全调这一句 —— 各抄一份正是接管收口那轮抓的「同族漏修」形状：
## 改了一边，另两边悄悄留在旧行为上，而且旧行为看起来也是绿的。
func support_hand_on(gun: Node3D) -> void:
    if gun == null or not gun.visible:
        clear_hand_targets()      # 枪收起来了还把手拴在原地，等于对着空气托枪
        return
    if _pose_name != "relaxed" and _pose_name != "aim":
        clear_hand_targets()      # 跪/铐/倒地时双手本来不在枪上，交回姿势表
        return
    if _ik_gun != gun or gun.global_transform != _ik_gun_xf:
        _ik_gun = gun
        _rev += 1                 # 枪挪了（servo 转了俯仰，或手链带着它动）才要重解


## 取消这条约束。两句不能省：
## ① 把骨头**当下**的朝向（IK 那一帧写进去的）扣掉叠加层、折算回基准值塞进 _current，
##    下一帧才从"手还搭在枪上"这个位置走回姿势表 —— 不然 _current 仍是姿势表的老值，
##    手臂会瞬移（交战中转跪地时左手凭空弹一下，就是在地上打滚的人质看得到的那种）。
## ② _rev += 1：否则姿势再没别的变化时 update() 直接静止早退，
##    手臂永远冻在 IK 解出的那一帧上 —— 跪下了左手还举在枪的位置。
func clear_hand_targets() -> void:
    if _ik_gun == null:
        return
    _ik_gun = null
    for jn in ["UpperArm_L", "LowerArm_L"]:
        var b: Node3D = joints.get(jn)
        if b == null:
            continue
        _current[jn] = b.rotation - _additive.get(jn, Vector3.ZERO)
    _rev += 1


## 两骨解析解：余弦定理解出肘的位置、极向量定它往哪边弯，再把两条骨的对齐转成局部欧拉。
## 骨长从 SKELETON 取（_bone_len），这里不写第二份数字。
func _solve_ik_arms() -> void:
    if _ik_gun == null:
        return
    if not is_instance_valid(_ik_gun):
        _ik_gun = null            # 枪被释放（换枪/收枪）：下一句 support_hand_on 自会接手
        return
    # 一次性动作（举手、中弹抖动）freeze 住的骨头不抢：freeze 说了谁算，
    # 不然绑定动画播到一半会被 IK 拽回枪上 —— 和 _sync_pose 抢命名姿势是同一类架。
    if is_frozen("UpperArm_L") or is_frozen("LowerArm_L"):
        return
    var ua: Node3D = joints.get("UpperArm_L")
    var la: Node3D = joints.get("LowerArm_L")
    if ua == null or la == null:
        return
    var l1 := _bone_len("LowerArm_L")             # 上臂：LowerArm 挂在 UpperArm 下 -0.34
    var l2 := _bone_len("Hand_L")                 # 前臂：Hand 挂在 LowerArm 下 -0.30
    var shoulder := ua.global_position
    var target := _ik_gun.to_global(FORE_LOCAL)   # 现算：这一帧枪在哪儿，手就去哪儿
    _ik_gun_xf = _ik_gun.global_transform         # 记下"这次解的是枪的哪个姿态"
    var dir := target - shoulder
    var d := dir.length()
    if d < 1e-4:
        return
    dir /= d
    # 超出可达范围就贴着极限解（不报错：枪比臂长时手该拉直去够，而不是回退到姿势表乱跳）
    d = clampf(d, absf(l1 - l2) + 0.01, (l1 + l2) * 0.995)
    var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
    var bend := sqrt(maxf(0.0, l1 * l1 - along * along))
    # 极向量是"从肩出发的方向"，不是世界坐标里的一个点 —— 直接把点当方向用，
    # 肘往哪弯就取决于角色站在地图的哪一格（回归里「肘在肩的外下方」第一次跑就红：0.02 < 0.10）。
    var pole_dir := global_transform.basis * GUN_POLE_LOCAL
    pole_dir = pole_dir - pole_dir.dot(dir) * dir          # 只取与臂轴垂直的分量
    if pole_dir.length_squared() < 1e-6:
        pole_dir = ua.global_transform.basis.x
    var elbow := shoulder + dir * along + pole_dir.normalized() * bend
    _align_bone(ua, elbow - shoulder, -dir)
    _align_bone(la, target - elbow, -dir)


## 让这根骨的 -Y 轴（子节点所在方向）指向 want，翻滚由 ref 定。
## 局部欧拉 = inv(父世界基) × 想要的世界基 —— 骨表的 rest 方向是 -Y，别记反。
func _align_bone(b: Node3D, want: Vector3, ref: Vector3) -> void:
    if want.length_squared() < 1e-8:
        return
    var y := -want.normalized()
    var x := ref - ref.dot(y) * y
    if x.length_squared() < 1e-8:
        x = b.global_transform.basis.x - b.global_transform.basis.x.dot(y) * y
    x = x.normalized()
    var z := x.cross(y).normalized()
    var want_world := Basis(x, y, z)
    var par: Node3D = b.get_parent() as Node3D
    # 4.7 的 Basis 没有 affine_inverse()；这里的基都是正交旋转阵，转置就是逆。
    var local: Basis = par.global_transform.basis.transposed() * want_world
    b.rotation = local.get_euler()

# ================================================================ 驱动

## 每帧调一次。speed 是水平速度（米/秒）。
func update(delta: float, speed: float, pose_full: bool = true) -> void:
    ## pose_full 是接口位：子类 gameplay_rig 的姿态降频实验（2026-10-24）证明
    ## 骨骼降频会经命中框陈旧破坏 hitscan/全局流确定性而回退；参数保留防再犯。
    # 静止早退：姿势到位、没在走、没有任何衰减项在跑、瞄准参数没变 → 这一帧什么都不用算。
    # 走路时 walk_phase 每帧都在变，所以 speed 一进来就必然落到重算分支。
    # 「上一帧在走、这一帧站住」这一帧也必须算：髋部要从起伏高度落回基准，
    # 不然人会僵在半抬腿的高度上。
    var aim_now := Vector3(aim_pitch, aim_yaw, aim_weight)
    var moving := speed > 0.25
    # 蹲/探头的目标。地面姿态（跪/铐/倒地）下一律归零：
    # POSE_KNEEL_LEGS 已经把腿折到 -157.5°，再叠一层蹲的 -123.5° 就是把膝盖对折两次。
    var standing := _pose_name == "relaxed" or _pose_name == "aim"
    var crouch_t := clampf(crouch, 0.0, 1.0) if standing else 0.0
    var lean_t := clampf(lean, -1.0, 1.0) if standing else 0.0
    # 平滑还没到位也算"在动"，否则早退会把蹲到一半的动作永远冻在那里
    var easing := absf(_crouch_cur - crouch_t) > 0.0005 or absf(_lean_cur - lean_t) > 0.0005
    var decaying := recoil > 0.001 or flinch > 0.001 or tremble > 0.001 or easing
    if (not moving and not decaying and not _settling
            and _rev == _last_rev and aim_now == _last_aim and not _last_moving):
        return
    _last_rev = _rev
    _last_aim = aim_now
    _last_moving = moving

    var ctf := 1.0 - exp(-delta * crouch_blend)
    _crouch_cur = lerpf(_crouch_cur, crouch_t, ctf)
    _lean_cur = lerpf(_lean_cur, lean_t, ctf)
    if absf(_crouch_cur - crouch_t) <= 0.0005:
        _crouch_cur = crouch_t
    if absf(_lean_cur - lean_t) <= 0.0005:
        _lean_cur = lean_t

    _update_locomotion(delta, speed)
    recoil = maxf(0.0, recoil - delta * recoil_decay)
    flinch = maxf(0.0, flinch - delta * flinch_decay)
    _build_additive(delta)

    var t := 1.0 - exp(-delta * blend_speed)
    for name in joints:
        if _frozen.has(name):
            continue
        var goal: Vector3 = _target.get(name, Vector3.ZERO)
        var cur: Vector3 = _current.get(name, Vector3.ZERO)
        cur = cur.lerp(goal, t)
        _current[name] = cur
        joints[name].rotation = cur + _additive.get(name, Vector3.ZERO)

    _apply_hips()
    # IK 放在最后：它覆盖姿势表写进去的手臂角，所以顺序不能反
    # （反过来的话平滑会把握点又拽回静态姿势，等于没解）。
    _solve_ik_arms()
    _settling = not _pose_reached()


## 姿势是否已经全部到位（用于静止早退的放行判断）
func _pose_reached() -> bool:
    for name in joints:
        if _frozen.has(name):
            continue
        if (_current.get(name, Vector3.ZERO) - _target.get(name, Vector3.ZERO)).length_squared() > 1e-8:
            return false
    return true


## 走路：髋/膝摆动。注意膝盖只在腿**往后**摆时弯，方向是负 x。
func _update_locomotion(delta: float, speed: float) -> void:
    if speed > 0.25:
        walk_phase += delta * (3.4 + speed * 1.6)
        # 跨过一个 π 就是半步。记在 rig 里而不是外部比较相位：
        # walk_phase 会一直累加，外部用 sin/相位取模判断迟早会失灵。
        step_serial += int(floor(walk_phase / PI)) - int(floor((walk_phase
            - delta * (3.4 + speed * 1.6)) / PI))
    _loco_amp = clampf(speed / walk_speed_ref, 0.0, 1.0)
    var s := sin(walk_phase)
    _loco = {
        "Thigh_L": s * 34.0 * _loco_amp,
        "Thigh_R": -s * 34.0 * _loco_amp,
        "Shin_L": -maxf(0.0, -s) * 46.0 * _loco_amp,
        "Shin_R": -maxf(0.0, s) * 46.0 * _loco_amp,
    }


## 每帧重算的叠加层：走路摆臂 + 身体起伏 + 呼吸 + 后坐力 + 受击 + 瞄准。
## 走路腿部（_loco）也要并进来，它不在 _additive 里单独算。
func _build_additive(delta: float) -> void:
    for name in joints:
        _additive[name] = Vector3.ZERO

    var s := sin(walk_phase)
    # 摆臂与腿反相，摆幅约腿的 1/3
    _add("UpperArm_L", Vector3(deg_to_rad(-s * 11.0 * _loco_amp), 0, 0))
    _add("UpperArm_R", Vector3(deg_to_rad(s * 11.0 * _loco_amp), 0, 0))
    _add("LowerArm_L", Vector3(deg_to_rad(absf(s) * 7.0 * _loco_amp), 0, 0))
    _add("LowerArm_R", Vector3(deg_to_rad(absf(s) * 7.0 * _loco_amp), 0, 0))
    # 身体起伏 + 左右晃
    _add("Hips", Vector3(0, deg_to_rad(s * 2.6 * _loco_amp), deg_to_rad(s * 2.2 * _loco_amp)))
    _add("Chest", Vector3(0, deg_to_rad(-s * 3.2 * _loco_amp), 0))
    # 呼吸
    var breath := sin(float(Time.get_ticks_msec()) * 0.0016) * 0.6
    _add("Chest", Vector3(deg_to_rad(breath * 1.4), 0, 0))

    for k in _loco:
        _add(k, Vector3(deg_to_rad(float(_loco[k])), 0, 0))

    # 瞄准叠加：只动上半身
    _add("Chest", Vector3(deg_to_rad(aim_pitch * aim_weight), deg_to_rad(aim_yaw * aim_weight), 0))
    _add("Neck", Vector3(deg_to_rad(aim_pitch * 0.45 * aim_weight), deg_to_rad(aim_yaw * aim_weight), 0))
    _add("Head", Vector3(deg_to_rad(aim_pitch * 0.55 * aim_weight),
        deg_to_rad(aim_yaw * 0.4 * aim_weight), 0))

    # 蹲：髋往下走（唯一的平移项，见 _apply_hips）+ 大腿前抬 + 膝后折 + 脚掌补偿，
    # 躯干前倾配平、头反向抬以保持平视。四个腿部数是 solve_crouch.gd 搜出来的，
    # 按 _crouch_cur 线性缩放，所以 0.4 就是"半蹲"，不需要再造第二个姿势。
    if _crouch_cur > 0.0005:
        var c := _crouch_cur
        _add("Thigh_L", Vector3(deg_to_rad(CROUCH_THIGH * c), 0, deg_to_rad(-4.0 * c)))
        _add("Thigh_R", Vector3(deg_to_rad(CROUCH_THIGH * c), 0, deg_to_rad(4.0 * c)))
        _add("Shin_L", Vector3(deg_to_rad(CROUCH_SHIN * c), 0, 0))
        _add("Shin_R", Vector3(deg_to_rad(CROUCH_SHIN * c), 0, 0))
        _add("Foot_L", Vector3(deg_to_rad(CROUCH_FOOT * c), 0, 0))
        _add("Foot_R", Vector3(deg_to_rad(CROUCH_FOOT * c), 0, 0))
        _add("Chest", Vector3(deg_to_rad(CROUCH_TORSO * c), 0, 0))
        _add("Head", Vector3(deg_to_rad(-CROUCH_HEAD_LIFT * c), 0, 0))

    # 探头：上半身侧倾（Spine 打底、Chest 跟上、头反向回一点让视线别跟着歪到地板上）。
    # 真正把身体移出遮挡的是脚那一步横移（AI 侧的 0.55m 侧移），这里只负责"看得出来他在探"。
    # lean > 0 = 往他自己的右手侧倒：角色朝 -Z，右舷是 +X，而绕 +Z 的正角把头顶推向 -X，
    # 所以这里带的是**负号**。这条符号是探针量出来的（probe_crouch 断言"头往哪边走"），不是推的。
    if absf(_lean_cur) > 0.0005:
        _add("Spine", Vector3(0, 0, deg_to_rad(-LEAN_TORSO * 0.45 * _lean_cur)))
        _add("Chest", Vector3(0, 0, deg_to_rad(-LEAN_TORSO * 0.55 * _lean_cur)))
        _add("Head", Vector3(0, 0, deg_to_rad(LEAN_HEAD_COUNTER * _lean_cur)))

    # 后坐力：双臂后顶 + 上身后仰
    if recoil > 0.001:
        var r := deg_to_rad(9.0) * recoil
        _add("UpperArm_L", Vector3(-r, 0, 0))
        _add("UpperArm_R", Vector3(-r, 0, 0))
        _add("LowerArm_L", Vector3(r * 0.5, 0, 0))
        _add("LowerArm_R", Vector3(r * 0.5, 0, 0))
        _add("Chest", Vector3(-r * 0.5, 0, 0))

    # 受击硬直：上身后仰、头前伸，并朝射手那一侧歪
    if flinch > 0.001:
        _add("Chest", Vector3(-deg_to_rad(14.0) * flinch, 0,
            deg_to_rad(9.0) * flinch * flinch_roll))
        _add("Head", Vector3(deg_to_rad(10.0) * flinch, 0, 0))

    # 抖动：被绑着的人会一直微微发抖。原来是整个 _visual 横向平移，
    # 现在只让上半身轻微抖，腿不动 —— 腿平移看着像整个人在滑。
    if tremble > 0.001:
        _tremble_phase += delta * 7.5
        var t := tremble
        _add("Spine", Vector3(0, 0, sin(_tremble_phase) * 0.02 * t))
        _add("Chest", Vector3(sin(_tremble_phase * 1.3) * 0.012 * t, 0,
            sin(_tremble_phase * 0.7) * 0.02 * t))
        _add("Head", Vector3(0, sin(_tremble_phase * 1.7) * 0.03 * t, 0))


func _add(bone: String, v: Vector3) -> void:
    if _additive.has(bone):
        _additive[bone] += v


## 髋部整体高度（蹲/跪靠这个，而不是缩放整个身体）
func _apply_hips() -> void:
    var base := float(POSE_HIPS_Y.get(_pose_name, 0.0))
    var bob := absf(sin(walk_phase)) * 0.035 * _loco_amp
    # 蹲的降幅是叠加层里唯一的**平移**项：髋往下走，整条链跟着走。
    # 判定框挂在关节下（hitboxes.gd:33-44）、视线起点挂在 Head 关节上（enemy.gd 的 _eye_pos），
    # 所以这两件事自动跟着降 —— "矮掩体后蹲下"能从一句动画话变成一条真判据，靠的就是这一行。
    joints["Hips"].position.y = _HIP_Y + base - CROUCH_HIPS_DROP * _crouch_cur + bob

# ================================================================ 查询

## 取关节节点（判定盒、枪口这类要跟着骨头走的都用它）
func joint(bone: String) -> Node3D:
    return joints.get(bone)


## 某个身体部位的当前世界坐标。比写死坐标可靠：姿势变了判定框跟着变。
func point_of(bone: String) -> Vector3:
    var j: Node3D = joints.get(bone)
    return j.global_position if j != null else global_position


## 从 rig 根到某根骨的**累积**俯仰（弧度）。枪挂在 Chest 上时，
## 射击代码要减掉这一项，否则躯干前倾 + 枪自身俯仰 = 俯仰算两遍。
func chain_pitch(bone: String) -> float:
    var total := 0.0
    var n: Node = joints.get(bone)
    while n != null and n != self:
        if n is Node3D:
            total += (n as Node3D).rotation.x
        n = n.get_parent()
    return total


## 供编译探针断言用：骨名列表
func bone_names() -> PackedStringArray:
    var out := PackedStringArray()
    for k in joints:
        out.append(String(k))
    return out
