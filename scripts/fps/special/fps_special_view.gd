extends Node3D

const Asset = preload("res://scripts/weapons/labs/special_weapon_asset.gd")
const Shared = preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
const IK = preload("res://scripts/characters/ak_integration/ak_contact_ik.gd")
const Hands = preload("res://scripts/fps/ak/fps_hand_pose.gd")
const Refiner = preload("res://scripts/fps/ak/fps_v4_refiner.gd")
const ArmMaterials = preload("res://scripts/fps/arms/fps_arm_materials.gd")
const ArmShape = preload("res://scripts/fps/arms/fps_arm_shape.gd")
const ArmSleeveSkin = preload("res://scripts/fps/arms/fps_arm_sleeve_skin.gd")
const Effects = preload("res://scripts/world/effects.gd")
const HandAction = preload("res://scripts/fps/ak/fps_hand_action.gd")
const BreakPresent = preload("res://scripts/fps/shotgun/m490_break_present.gd")
const DrumPresent = preload("res://scripts/fps/launcher/ir40_drum_present.gd")
const M490Timeline = preload("res://scripts/fps/special/fps_m490_reload_timeline.gd")
const Ir40Timeline = preload("res://scripts/fps/special/fps_ir40_reload_timeline.gd")
const Frame = preload("res://scripts/fps/core/fps_view_frame.gd")
const A = preload("res://scripts/fps/core/fps_state_machine.gd").Action

var family := "m490"
var optic_id := "sq01_frameless"
var camera: Camera3D
var automatic := false
var failure := ""
var arms: Node3D
var skeleton: Skeleton3D
var animation: AnimationPlayer
var weapon: Node3D
var optic: Node3D
var moving: Node3D
var moving_rest := Transform3D.IDENTITY
var extractor: Node3D
var extractor_rest := Vector3.ZERO
var arms_rest := Vector3.ZERO
## 材质精修推广：加粗/指甲掩码报告 + DQ 袖子蒙皮驱动（结账与诊断读取）。
var sleeve_skin = null
var arm_shape_report := {}
var nail_report := {}
## 退壳表现计数（视图侧，不参与弹药结算——结算仍归状态机 markers）：
## chambered = 当前膛内/巢内待退壳数（enter 时由导演弹药数赋值、每次
## 射击事件 -1、落账后回满）；开膛退壳走世界弹壳池 Effects.eject_casing
## （与盒式枪同一系统：同初速/重力/落地声/2.6s 寿命/24 枚上限）。
var chambered := 0
var ejected_count := 0
var last_eject_attack := -1
var last_load_attack := -1
## 两把 special 枪都走各自的专属时间轴数据（m490 折管 / ir40 转轮，动作
## 原语不同、同一数据驱动框架）；profile 未下发时 tl 为空、回落存量路径。
var use_timeline := true
var snapshot := {}
var profile := {}
var palms := {}
var reference := {}
var hand_profile := {}
var contact_error := {"R": 0.0, "L": 0.0}
var solver_failures: Array[String] = []
var baseline_positions: Array[Vector3] = []
var baseline_scales: Array[Vector3] = []
var shapes := {}
var hand_action := {}
var trigger_pull := 0.0
var amount := 0.0
var shot_age := 1.0
var drum_index := 0

func _ready() -> void:
    arms = load("res://assets/fps/ak/hands_v4/arms_ads.gltf").instantiate()
    Frame.widen_arm_culling(arms)
    arms.position = Vector3(0, -1.62, 0.0)
    add_child(arms)
    skeleton = _find(arms, "Skeleton3D")
    animation = _find(arms, "AnimationPlayer")
    if skeleton == null or animation == null or not animation.has_animation("fps_ads"):
        failure = "missing V4 hands"
        return
    animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    animation.play("fps_ads")
    animation.pause()
    animation.seek(0.4, true)
    skeleton.force_update_all_bone_transforms()
    ArmMaterials.apply(arms)
    Refiner.refine_with_sample(arms, skeleton)
    var sleeves := arms.find_child("FPS_Sleeves", true, false) as MeshInstance3D
    arm_shape_report = ArmShape.thicken(sleeves)
    nail_report = ArmMaterials.mark_nails(arms.find_child("FPS_Gloves", true, false) as MeshInstance3D)
    sleeve_skin = ArmSleeveSkin.new()
    if not sleeve_skin.setup(sleeves, skeleton):
        failure = "special sleeve DQ skin setup failed"
        return
    shapes = Hands.load_shapes("res://assets/fps/ak/hands_v4/grip_shapes.json")
    var result := Asset.instantiate_checked(family)
    if result.root == null:
        failure = str(result.failures)
        return
    weapon = result.root
    add_child(weapon)
    var optic_result := Shared.set_optic(weapon, optic_id)
    if not optic_result.failures.is_empty():
        failure = str(optic_result.failures)
        return
    optic = optic_result.node
    moving = Shared.find_named(weapon, "M490_HingePivot" if family == "m490" else "IR40_Drum")
    if moving == null:
        failure = "missing special moving node"
        return
    moving_rest = moving.transform
    if family == "m490":
        extractor = Shared.find_named(weapon, "M490_Extractor")
        if extractor != null:
            extractor_rest = extractor.position
    hand_profile = JSON.parse_string(FileAccess.get_file_as_string("res://assets/fps/m870/grip_profile.json"))
    arms.position = _vec(hand_profile.arms_origin_m)
    arms_rest = arms.position
    for side in ["R", "L"]:
        var wrist := IK.world(skeleton, skeleton.find_bone("wrist." + side))
        var palm := Vector3.ZERO
        for finger in [1, 2, 3, 4]:
            palm += wrist.affine_inverse() * IK.world(skeleton, skeleton.find_bone("metacarpal%d.%s" % [finger, side])).origin
        palm /= 4.0
        palms[side] = palm
        var forward := (wrist.affine_inverse() * IK.world(skeleton, skeleton.find_bone("finger3-1." + side)).origin - palm).normalized()
        var across := (wrist.affine_inverse() * IK.world(skeleton, skeleton.find_bone("finger5-1." + side)).origin - wrist.affine_inverse() * IK.world(skeleton, skeleton.find_bone("finger2-1." + side)).origin).normalized()
        var normal := forward.cross(across).normalized()
        if side == "L":
            normal = -normal
        var hand_frame := Basis(normal, forward, normal.cross(forward)).orthonormalized()
        var wanted_forward := _vec(hand_profile[side].forward).normalized()
        var wanted_normal := _vec(hand_profile[side].normal)
        wanted_forward = (wanted_forward - wanted_normal * wanted_forward.dot(wanted_normal)).normalized()
        reference[side] = Basis(wanted_normal, wanted_forward, wanted_normal.cross(wanted_forward)).orthonormalized() * hand_frame.inverse()
    for b in skeleton.get_bone_count():
        baseline_positions.append(skeleton.get_bone_pose_position(b))
        baseline_scales.append(skeleton.get_bone_pose_scale(b))
    _layers(self)
    if optic != null:
        optic.set_process(false)
    sample(0)

func _find(node: Node, kind: String):
    if node.is_class(kind):
        return node
    for child in node.get_children():
        var found = _find(child, kind)
        if found != null:
            return found
    return null

func _vec(row: Array) -> Vector3:
    return Vector3(float(row[0]), float(row[1]), float(row[2]))


func _layers(node: Node) -> void:
    if node is VisualInstance3D:
        node.layers = 1 << 9
    if node is GeometryInstance3D:
        node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    for child in node.get_children():
        _layers(child)

func anchor(label: String) -> Node3D:
    return Shared.find_named(weapon, label)

func weapon_pose(value: float) -> Transform3D:
    # 腰射原点走 profile.frame（画框契约，含 FOV 72→75 相似变换补偿）；缺失时回落旧字面量。
    var fr: Dictionary = profile.get("frame", {})
    var hip := Transform3D(Basis(Vector3.UP, 0.045) * Basis(Vector3.RIGHT, -0.02), Vector3(fr.get("hip_origin", Vector3(0.14, -0.20, -0.50))))
    var aperture := anchor("OPTIC_Aperture") if optic != null else anchor("WPN_SightRear")
    var center: Vector3 = weapon.global_transform.affine_inverse() * aperture.global_position
    var relief := float(profile.get("eye_relief_m", 0.50))
    var ads := Transform3D(Basis.IDENTITY, Vector3(-center.x, -center.y, -relief - center.z))
    var w := smoothstep(0.0, 1.0, clampf(value, 0.0, 1.0))
    return Transform3D(hip.basis.slerp(ads.basis, w), hip.origin.lerp(ads.origin, w))

func enter(ammo_now: int) -> void:
    reset_demo()
    chambered = clampi(ammo_now, 0, 2 if family == "m490" else DrumPresent.CHAMBERS)


func on_fire_event() -> void:
    shot_age = 0.0
    chambered = maxi(0, chambered - 1)
    if family == "ir40":
        drum_index += 1

func reset_demo() -> void:
    snapshot = {}
    hand_action = {}
    shot_age = 1.0
    trigger_pull = 0.0
    if moving != null:
        moving.transform = moving_rest
    if extractor != null:
        extractor.position = extractor_rest
    if weapon != null:
        sample(0)

func sync_fps_snapshot(snap: Dictionary, delta: float) -> void:
    snapshot = snap.duplicate(true)
    shot_age += maxf(delta, 0.0)
    sample(float(snap.get("ads", 0.0)))

func sample(value: float) -> void:
    if not failure.is_empty() or weapon == null:
        return
    amount = clampf(value, 0.0, 1.0)
    animation.seek(amount * 0.4, true)
    skeleton.force_update_all_bone_transforms()
    weapon.transform = weapon_pose(amount)
    var action := int(snapshot.get("action", 0))
    var progress := float(snapshot.get("action_p", 0.0))
    var reload_on := action in [A.RELOAD_TAC, A.RELOAD_EMPTY]
    # 专属时间轴：纯数据采样（锚点 = SpecialProfile 的 open/load/close markers，
    # 由导演随 profile 下发）；profile 未就绪时 tl 为空、走存量铃形路径。
    var tl := {}
    var fl := {}
    if use_timeline and reload_on:
        var key := "reload_empty" if action == A.RELOAD_EMPTY else "reload_tac"
        var def: Dictionary = profile.get(key, {})
        var ddur := float(def.get("dur", 0.0))
        if ddur > 0.0:
            if family == "m490":
                tl = M490Timeline.sample_reload(progress * ddur, ddur, def.get("markers", {}))
                fl = M490Timeline.sample_fingers(progress * ddur, ddur, def.get("markers", {}))
            else:
                tl = Ir40Timeline.sample_reload(progress * ddur, ddur, def.get("markers", {}))
                fl = Ir40Timeline.sample_fingers(progress * ddur, ddur, def.get("markers", {}))
    var bell := sin(progress * PI) if reload_on and tl.is_empty() else 0.0
    if not tl.is_empty():
        arms.position = arms_rest + (M490Timeline.ARMS_SHIFT if family == "m490" else Ir40Timeline.ARMS_SHIFT) * float(tl.present)
        weapon.transform *= tl.weapon_offset as Transform3D
    else:
        weapon.transform *= Transform3D(Basis(Vector3.UP, 0.28 * bell) * Basis(Vector3.RIGHT, 0.12 * bell), Vector3(-0.06, -0.04, 0.04) * bell)
    moving.transform = moving_rest
    if family == "m490":
        if not tl.is_empty():
            moving.rotation.x = float(tl.hinge)
        else:
            moving.rotation.x = BreakPresent.angle(progress) if reload_on else 0.0
        if extractor != null:
            extractor.position = extractor_rest + Vector3(0, 0, float(tl.get("extractor", 0.0)))
    else:
        var eased := DrumPresent.eased(shot_age / DrumPresent.SPIN_TIME)
        var from_angle := DrumPresent.target_angle(maxi(drum_index - 1, 0))
        var to_angle := DrumPresent.target_angle(drum_index)
        moving.rotation.z = lerpf(from_angle, to_angle, eased)
        if not tl.is_empty():
            moving.rotation.z += float(tl.drum_angle)
        elif reload_on:
            moving.rotation.z += sin(progress * PI) * 0.35
    Hands.apply_shapes(skeleton, shapes.get("shapes", {}), {"grip_R": 1.0, "grip_L": 1.0})
    Hands.curl(skeleton, ["finger2-1.R", "finger2-2.R", "finger2-3.R"], [20, 28, 22], maxf(trigger_pull, clampf(1.0 - shot_age / 0.065, 0.0, 1.0)))
    # 换弹手指层（数据驱动，见时间轴 sample_fingers）：张开/压壳收拢/扳机指
    # 三通道叠加在形状之上，只写指骨局部旋转、不动 IK 目标；fl 为空行为不变。
    if not fl.is_empty():
        Hands.open_hand(skeleton, "L", float(fl.open_L))
        if float(fl.curl_L) > 0.0:
            Hands.curl(skeleton, Hands.FINGERS_L, M490Timeline.F_CURL_DEG if family == "m490" else Ir40Timeline.F_CURL_DEG, float(fl.curl_L))
            Hands.curl(skeleton, Hands.THUMB_L, M490Timeline.F_THUMB_DEG if family == "m490" else Ir40Timeline.F_THUMB_DEG, float(fl.curl_L))
        if float(fl.trigger_R) > 0.0:
            Hands.curl(skeleton, Hands.INDEX_R, M490Timeline.F_TRIGGER_DEG if family == "m490" else Ir40Timeline.F_TRIGGER_DEG, float(fl.trigger_R))
    var extra := HandAction.sample(hand_action)
    for side in ["R", "L"]:
        var target: Vector3 = anchor("WPN_Grip_R" if side == "R" else "WPN_Support_L").global_position
        target += weapon.global_basis * _vec(hand_profile[side].palm_offset_m)
        if side == "L" and reload_on:
            target += weapon.global_basis * Vector3(0.0, -0.055, 0.045) * bell
        if side == "L" and not tl.is_empty():
            if family == "m490" and float(tl.hand_breech) > 0.0:
                # 膛尾点挂在铰链枢轴系下（= 抽壳器静止位），管身开铰时手跟管走
                var breech := moving.global_transform * Vector3(0, 0.075, -0.017)
                breech += weapon.global_basis * _vec(hand_profile[side].palm_offset_m)
                target = target.lerp(breech, float(tl.hand_breech))
            elif family == "ir40" and float(tl.hand_drum) > 0.0:
                # 转轮后脸顶巢位（巢心 (0,0.092,0.025) + 半径 0.043 + 后脸外侧）
                var drum := weapon.global_transform * Vector3(0.0, 0.135, 0.075)
                drum += weapon.global_basis * _vec(hand_profile[side].palm_offset_m)
                drum += weapon.global_basis * Vector3(0, 0, -Ir40Timeline.PRESS_DEPTH) * float(tl.hand_press)
                target = target.lerp(drum, float(tl.hand_drum))
        var wrist_basis: Basis = weapon.global_basis * reference[side]
        var palm: Vector3 = palms[side]
        var goal := Transform3D(wrist_basis, target - wrist_basis * palm)
        if extra.has(side):
            goal = HandAction.apply_goal(self, goal, extra[side])
        var pole := to_global(_vec(hand_profile[side].pole_m))
        var solved := IK.solve(skeleton, side, goal, pole)
        if not solved.ok:
            var label := "%s %s p%.3f: %s" % [family, side, progress, str(solved)]
            if not solver_failures.has(label):
                solver_failures.append(label)
        else:
            Hands.distribute_twist(skeleton, side, goal.basis)
        contact_error[side] = IK.world(skeleton, skeleton.find_bone("wrist." + side)).origin.distance_to(goal.origin)
    # ---- 退壳实体（每动作一次；口径见 chambered 注释） ----
    # 置于 sample() 末尾（IK/接触已解算）：退壳是纯表现副作用，纵有异常
    # 也不许打断本帧姿态管线。
    # m490：抽壳器顶壳达峰时把膛内壳（≤2）自膛尾向上后弹出；ir40：枪身
    # present 亮出转轮后脸、支撑手抵达转轮（hand_drum≥0.9）时整排退壳
    # ——模型无星形退壳器零件，逐壳自转轮后脸同点同向生成（视觉上即整
    # 排退出，口径如实）。
    if use_timeline and reload_on and not tl.is_empty():
        var attack := int(snapshot.get("attack_id", -2))
        var key2 := "reload_empty" if action == A.RELOAD_EMPTY else "reload_tac"
        var def2: Dictionary = profile.get(key2, {})
        var mk2: Dictionary = def2.get("markers", {})
        var tt2 := progress * float(def2.get("dur", 0.0))
        if chambered > 0 and attack != last_eject_attack:
            var fire := false
            if family == "m490":
                # extractor 通道是米制（峰值 EXTRACTOR_TRAVEL=12mm），按行程比判达峰
                fire = float(tl.get("extractor", 0.0)) >= M490Timeline.EXT_TRAVEL * 0.85
            else:
                fire = float(tl.get("hand_drum", 0.0)) >= 0.9
            if fire:
                last_eject_attack = attack
                var from: Vector3
                var dir: Vector3
                if family == "m490":
                    # 出膛点抬出膛面 25mm 免被手/机匣遮挡；方向以向上抛为主
                    # （直冲镜头会在两帧间穿出画面，见包二结账的捕获核验）
                    from = extractor.global_position + weapon.global_basis * Vector3(0, 0.025, 0.02)
                    dir = weapon.global_basis * Vector3(0.30, 1.0, 0.42)
                else:
                    from = weapon.global_transform * Vector3(0.0, 0.135, 0.075) + weapon.global_basis * Vector3(0, 0, 0.055)
                    dir = weapon.global_basis * Vector3(0.2, 0.8, -0.35)
                for i in chambered:
                    Effects.eject_casing(from, dir.normalized(), true)
                ejected_count += chambered
                chambered = 0
        if attack != last_load_attack:
            var commit := float(mk2.get("load", -1.0)) if family == "m490" else float(mk2.get("close", -1.0))
            if commit >= 0.0 and tt2 >= commit:
                last_load_attack = attack
                chambered = 2 if family == "m490" else DrumPresent.CHAMBERS
    if sleeve_skin != null: sleeve_skin.update()
    if optic != null and camera != null:
        optic.camera = camera
        optic.update_optic()
