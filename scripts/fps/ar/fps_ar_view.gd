extends Node3D
## Visual-only adapter. StateMachine snapshots are the ONLY reload clock.
## No inventory, ammo, fire requests, bone translations or bone scaling here.
const Asset = preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
const IK = preload("res://scripts/characters/ak_integration/ak_contact_ik.gd")
const Hands = preload("res://scripts/fps/ak/fps_hand_pose.gd")
const ArMaterials = preload("res://scripts/fps/ar/fps_ar_materials.gd")
const ArShape = preload("res://scripts/fps/ar/fps_ar_arm_shape.gd")
const ArSleeveSkin = preload("res://scripts/fps/ar/fps_ar_sleeve_skin.gd")
const Refiner = preload("res://scripts/fps/ak/fps_v4_refiner.gd")
const HandAction = preload("res://scripts/fps/ak/fps_hand_action.gd")
const Profile = preload("res://scripts/fps/ar/fps_ar_profile.gd")
const Ar15Timeline = preload("res://scripts/fps/ar/fps_ar15_reload_timeline.gd")
const QbzTimeline = preload("res://scripts/fps/ar/fps_qbz_reload_timeline.gd")
const Br01Timeline = preload("res://scripts/fps/ar/fps_br01_reload_timeline.gd")
const A = preload("res://scripts/fps/core/fps_state_machine.gd").Action
const Frame = preload("res://scripts/fps/core/fps_view_frame.gd")
var arms: Node3D
var arms_rest: Vector3
## 材质精修样板：DQ 袖子蒙皮驱动 + 加粗/指甲掩码报告（结账与诊断读取）。
var sleeve_skin = null
var arm_shape_report := {}
var nail_report := {}
var skeleton: Skeleton3D
var animation: AnimationPlayer
var weapon: Node3D
var optic: Node3D
var magazine: Node3D
var bolt: Node3D
var handle: Node3D
var camera: Camera3D
var use_v4 := true
var optic_id := "sq01_frameless"
var automatic := false
var failure := ""
var motion_strength := 0.7
var trigger_pull := 0.0
var rate := 0.0 # Compatibility only; never advanced.
var pending_begin := false
var hand_action := {}
var prop_kind := ""
var amount := 0.0
var profile := Profile.make()
var snapshot := {}
var contact := {}
var reference := {}
var contact_error := {"R": 0.0, "L": 0.0}
var solver_failures: Array[String] = []
var baseline_positions: Array[Vector3] = []
var baseline_scales: Array[Vector3] = []
var shapes := {}
var support_fingers := {}
var mag_palm := Vector3.ZERO
var mag_basis := Basis.IDENTITY
var mag_rest: Transform3D
var bolt_rest: Vector3
var handle_rest: Vector3
var shot_age := 1.0
var magazine_visible := true
var left_target := Vector3.ZERO
var family := "ar"
## 导演按 WeaponData.id 写入（出厂为空）。命中名单内的枪走各自的专属时间轴
## 数据文件（ar15 / ar_longrail 共用 ar15 数据——同美术同数值，工厂函数只改
## id；qbz / br01 各一份）；名单外（如空 id）保持存量快照路径、行为不变。
var gun_id := ""
var use_timeline := false
## 当前枪的携带段参数（视图空间弧线两端/下沉/肩组位移），_ready 按 gun_id 选表。
var carry_cfg := {}
## Per-family framing (metres): hip_z = hip receiver distance, relief = ADS eye relief.
## The "ar" row is the long-rail calibration datum. Relief rows were re-calibrated
## 2026-11-04 (pkg3) against the ADS stock-shadow criterion, measured on captured
## frames: deepening relief moves the whole weapon away from the camera, so the
## stock top shrinks out of the sight picture (ar15 dome 4.62% -> 0 at 0.44;
## qbz wedge 4.77% -> 0 at 0.50). The older note here claimed the opposite for
## qbz; the frame captures disproved it, so it is removed.
const FAMILY_FRAMING := {
    "ar": {"hip_z": -0.34, "relief": 0.44},
    "br01": {"hip_z": -0.48, "relief": 0.58},
    "qbz": {"hip_z": -0.48, "relief": 0.50},
}
var hip_origin := Vector3(0.12,-0.20,-0.48)

func _ready() -> void:
    hip_origin.z = float(FAMILY_FRAMING.get(family, FAMILY_FRAMING["br01"]).hip_z)
    if optic_id not in ["none","sq01_frameless","sq02_thinframe"]:
        failure = "AR long-rail FPS candidate supports none/sq01_frameless/sq02_thinframe only"
        push_error(failure); return
    var folder := "res://assets/fps/ak/hands_v4/" if use_v4 else "res://assets/fps/ak/hands_v3/"
    arms = load(folder + "arms_ads.gltf").instantiate()
    Frame.widen_arm_culling(arms)
    arms.position.y = -1.62
    add_child(arms)
    skeleton = _find_class(arms, "Skeleton3D")
    animation = _find_class(arms, "AnimationPlayer")
    if skeleton == null or animation == null or not animation.has_animation("fps_ads"):
        failure = "Missing baked FPS hands"; push_error(failure); return
    animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    animation.play("fps_ads"); animation.pause(); animation.seek(0, true)
    skeleton.force_update_all_bone_transforms()
    # Recover anatomical palm-to-wrist contact from the original rig's calibration,
    # NOT by pretending an arbitrary new gun anchor is already inside the glove.
    var calibration := Transform3D(Basis(Vector3.UP,-0.045)*Basis(Vector3.RIGHT,-0.10),Vector3(0.18,-0.27,-0.28))
    var old_targets := {"R": Vector3(0.022,-0.005,0.018), "L": Vector3(-0.027,0.018,-0.255)}
    for side in ["R", "L"]:
        var wrist := IK.world(skeleton,skeleton.find_bone("wrist."+side))
        contact[side] = wrist.affine_inverse() * (global_transform * calibration * old_targets[side])
        reference[side] = (global_basis * calibration.basis).inverse() * wrist.basis
    for b in skeleton.get_bone_count():
        baseline_positions.append(skeleton.get_bone_pose_position(b))
        baseline_scales.append(skeleton.get_bone_pose_scale(b))
    animation.seek(0.4,true)
    for b in skeleton.get_bone_count():
        var label := skeleton.get_bone_name(b)
        if label.ends_with(".L") and (label.begins_with("finger") or label.begins_with("metacarpal")):
            support_fingers[b] = skeleton.get_bone_pose_rotation(b)
    animation.seek(0,true)
    _build_mag_palm()
    arms.position += Vector3(0.02,-0.06,-0.20)
    arms_rest = arms.position
    shapes = Hands.load_shapes(folder+"grip_shapes.json")
    if use_v4:
        ArMaterials.apply(arms)
        Refiner.refine_with_sample(arms,skeleton)
        var sleeves := arms.find_child("FPS_Sleeves", true, false) as MeshInstance3D
        arm_shape_report = ArShape.thicken(sleeves)
        nail_report = ArMaterials.mark_nails(arms.find_child("FPS_Gloves", true, false) as MeshInstance3D)
        sleeve_skin = ArSleeveSkin.new()
        if not sleeve_skin.setup(sleeves, skeleton):
            failure = "AR sleeve DQ skin setup failed"; push_error(failure); return
    var result := Asset.instantiate_checked(family,Asset.BASE,{"optic":optic_id})
    if result.root == null:
        failure = str(result.failures); push_error(failure); return
    weapon = result.root; optic = result.optic; add_child(weapon)
    magazine = Asset.find_named(weapon,"WPN_Magazine")
    bolt = Asset.find_named(weapon,"WPN_Bolt")
    handle = Asset.find_named(weapon,"WPN_ChargeHandle")
    if magazine == null or bolt == null or handle == null:
        failure = "Missing AR-family moving modules"; push_error(failure); return
    # Keep the authored stock and hardware visible in every FPS action.
    var support_doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder+"support_grip.json"))
    var q: Array = support_doc.wrist_weapon_quaternion_xyzw
    var support_basis := Basis(Quaternion(q[0],q[1],q[2],q[3]))
    var old_w: Array = support_doc.wrist_weapon_origin_m
    var adapted_wrist := Vector3(old_w[0],old_w[1],old_w[2])+Vector3(-0.008,0.007,-0.015)
    reference["L"] = support_basis
    contact["L"] = support_basis.inverse()*(Vector3(-0.035,0.025,-0.270)-adapted_wrist)
    var pad: Array = shapes.get("standoff_wrist_local_m",{}).get("grip_R",[0,0,0])
    contact["R"] -= Vector3(pad[0],pad[1],pad[2])
    mag_rest = magazine.transform; bolt_rest = bolt.position; handle_rest = handle.position
    if optic != null: optic.set_process(false)
    _layer(self)
    use_timeline = gun_id in ["ar15", "ar_longrail", "qbz", "br01"]
    carry_cfg = _tl_carry()
    sample(0)

func _build_mag_palm() -> void:
    var wrist := IK.world(skeleton,skeleton.find_bone("wrist.L"))
    var center := Vector3.ZERO
    for k in range(1,5): center += IK.world(skeleton,skeleton.find_bone("metacarpal%d.L"%k)).origin
    center /= 4.0
    var fwd := (IK.world(skeleton,skeleton.find_bone("finger3-1.L")).origin-wrist.origin).normalized()
    var side := IK.world(skeleton,skeleton.find_bone("finger2-1.L")).origin-IK.world(skeleton,skeleton.find_bone("finger5-1.L")).origin
    var normal := side.cross(fwd).normalized()
    # Original baked support palm faces up towards the handguard.
    if normal.dot(Vector3.UP)<0: normal = -normal
    mag_palm = wrist.affine_inverse()*center
    var f := wrist.basis.inverse()*fwd
    var n := wrist.basis.inverse()*normal
    var want_n := Vector3.RIGHT
    var want_f := Vector3(0,0.94,-0.34).normalized()
    mag_basis = Basis(want_n,want_f,want_n.cross(want_f)).orthonormalized()*Basis(n,f,n.cross(f)).orthonormalized().inverse()
## 逐枪时间轴分发：gun_id → 对应数据文件的采样/弧线/携带参数。
## ar_longrail 与 ar15 共用数据（同美术目录、同 interface、同 reload_time）。
func _tl_sample(t: float, dur: float, markers: Dictionary, empty: bool, from_seat: bool) -> Dictionary:
    match gun_id:
        "qbz":
            return QbzTimeline.sample_reload(t, dur, markers, empty, mag_rest.origin, from_seat)
        "br01":
            return Br01Timeline.sample_reload(t, dur, markers, empty, mag_rest.origin, from_seat)
        _:
            return Ar15Timeline.sample_reload(t, dur, markers, empty, mag_rest.origin, from_seat)

## 换弹手指层分发：与 _tl_sample 同名单（ar_longrail 共用 ar15 数据）。
func _tl_fingers(t: float, dur: float, markers: Dictionary, empty: bool, from_seat: bool) -> Dictionary:
    match gun_id:
        "qbz":
            return QbzTimeline.sample_fingers(t, dur, markers, empty, from_seat)
        "br01":
            return Br01Timeline.sample_fingers(t, dur, markers, empty, from_seat)
        _:
            return Ar15Timeline.sample_fingers(t, dur, markers, empty, from_seat)

func _tl_finger_deg() -> Dictionary:
    match gun_id:
        "qbz":
            return {"curl": QbzTimeline.F_CURL_DEG, "thumb": QbzTimeline.F_THUMB_DEG, "handle": QbzTimeline.F_HANDLE_DEG, "trigger": QbzTimeline.F_TRIGGER_DEG}
        "br01":
            return {"curl": Br01Timeline.F_CURL_DEG, "thumb": Br01Timeline.F_THUMB_DEG, "handle": Br01Timeline.F_HANDLE_DEG, "trigger": Br01Timeline.F_TRIGGER_DEG}
        _:
            return {"curl": Ar15Timeline.F_CURL_DEG, "thumb": Ar15Timeline.F_THUMB_DEG, "handle": Ar15Timeline.F_HANDLE_DEG, "trigger": Ar15Timeline.F_TRIGGER_DEG}

## 逐枪机械行程（拉柄/枪机，米）：数据在各枪时间轴（HANDLE_TRAVEL/
## BOLT_TRAVEL）；非时间轴枪走 _tl_sample 的枪同样按 gun_id 取本表。
func _tl_travel() -> Vector2:
    match gun_id:
        "qbz":
            return Vector2(QbzTimeline.HANDLE_TRAVEL, QbzTimeline.BOLT_TRAVEL)
        "br01":
            return Vector2(Br01Timeline.HANDLE_TRAVEL, Br01Timeline.BOLT_TRAVEL)
    return Vector2(Ar15Timeline.HANDLE_TRAVEL, Ar15Timeline.BOLT_TRAVEL)

func _tl_carry() -> Dictionary:
    match gun_id:
        "qbz":
            return {"pull": QbzTimeline.PULL, "dist": QbzTimeline.PULL_DIST, "belt": QbzTimeline.BELT,
                "euler": QbzTimeline.CARRY_EULER, "dip": QbzTimeline.CARRY_DIP, "arms": QbzTimeline.ARMS_SHIFT}
        "br01":
            return {"pull": Br01Timeline.PULL, "dist": Br01Timeline.PULL_DIST, "belt": Br01Timeline.BELT,
                "euler": Br01Timeline.CARRY_EULER, "dip": Br01Timeline.CARRY_DIP, "arms": Br01Timeline.ARMS_SHIFT}
        _:
            return {"pull": Ar15Timeline.PULL, "dist": Ar15Timeline.PULL_DIST, "belt": Ar15Timeline.BELT,
                "euler": Ar15Timeline.CARRY_EULER, "dip": Ar15Timeline.CARRY_DIP, "arms": Ar15Timeline.ARMS_SHIFT}

## 时间轴携带段：弹匣在「拔出位（武器空间）↔ 腰带点（视图空间）」之间的
## 全局弧线。两端都取真实全局变换，弧线在视图空间下沉（数据文件的 arc）。
func _carry_xf(u: float, down: bool) -> Transform3D:
    var parent3d := magazine.get_parent() as Node3D
    var out_local := Transform3D(mag_rest.basis, mag_rest.origin + (carry_cfg.pull as Vector3) * float(carry_cfg.dist))
    var out_global := parent3d.global_transform * out_local
    var belt_global := global_transform * Transform3D(Basis.from_euler(carry_cfg.euler as Vector3), carry_cfg.belt as Vector3)
    var a := out_global if down else belt_global
    var b := belt_global if down else out_global
    return Ar15Timeline.arc(a, b, u, float(carry_cfg.dip))
func _find_class(node: Node, kind: String):
    if node.is_class(kind): return node
    for child in node.get_children():
        var found = _find_class(child,kind)
        if found != null: return found
    return null
func _layer(node: Node) -> void:
    if node is VisualInstance3D: node.layers = 1<<9
    for child in node.get_children(): _layer(child)
func anchor(label: String) -> Node3D:
    return Asset.find_named(weapon,label)
func on_fire_event() -> void:
    shot_age = 0.0
func reset_demo() -> void:
    snapshot = {}; hand_action = {}; shot_age = 1.0; trigger_pull = 0.0
    rate = 0.0; pending_begin = false
    if weapon != null: sample(0)
func sync_fps_snapshot(snap: Dictionary, delta: float) -> void:
    snapshot = snap.duplicate(true)
    shot_age += maxf(delta,0)
    sample(float(snap.get("ads",0)))
func _w(a: float,b: float,x: float) -> float:
    return smoothstep(a,b,x)
## 画框适配来源（画框契约）：逐枪数据在 profile.frame；缺失时回落家族表。
func _framing() -> Dictionary:
    var fr: Dictionary = profile.get("frame", {})
    if fr.has("hip_origin") and fr.has("relief"):
        return fr
    var f: Dictionary = FAMILY_FRAMING.get(family, FAMILY_FRAMING["br01"])
    return {"hip_origin": Vector3(hip_origin.x, hip_origin.y, float(f.hip_z)), "relief": float(f.relief)}

func weapon_pose(value: float) -> Transform3D:
    var fr := _framing()
    var hip := Transform3D(Basis(Vector3.UP,0.047)*Basis(Vector3.RIGHT,-0.02), Vector3(fr.hip_origin))
    # Actual optic aperture; without optic, retain the virtual alignment datum (no rear mesh).
    var aperture := anchor("OPTIC_Aperture") if optic != null else anchor("WPN_SightRear")
    var center: Vector3 = weapon.global_transform.affine_inverse()*aperture.global_position
    var ads := Transform3D(Basis.IDENTITY,Vector3(-center.x,-center.y,-float(fr.relief)-center.z))
    var w := smoothstep(0,1,clampf(value,0,1))
    return Transform3D(hip.basis.slerp(ads.basis,w),hip.origin.lerp(ads.origin,w))
func sample(value: float) -> void:
    if failure != "" or weapon == null: return
    amount = clampf(value,0,1)
    animation.seek(amount*0.4,true)
    skeleton.force_update_all_bone_transforms()
    weapon.transform = weapon_pose(amount)
    var action := int(snapshot.get("action",0))
    var p := float(snapshot.get("action_p",0))
    var reload_on := action in [A.RELOAD_TAC,A.RELOAD_EMPTY]
    var key := "reload_empty" if action == A.RELOAD_EMPTY else "reload_tac"
    var dur: float = profile[key].dur
    var t := p*dur # Progress maps to THIS action definition, including feel/suppressor scale.
    var markers: Dictionary = profile[key].markers
    var release: float = markers.mag_release
    var stow: float = markers.mag_stow
    var draw: float = markers.mag_draw
    var seat: float = markers.mag_seat
    if bool(snapshot.get("charge_only",false)):
        t = lerpf(seat,dur,p)
    # 逐枪时间轴：纯数据采样（锚点 = 同一份 profile markers），存量路径不进。
    var tl := {}
    if use_timeline and reload_on:
        tl = _tl_sample(t, dur, markers, action == A.RELOAD_EMPTY, bool(snapshot.get("charge_only",false)))
    var tuck := sin(p*PI) if reload_on else 0.0
    # Move the shoulder group with the forward presentation; never stretch bones.
    if not tl.is_empty():
        arms.position = arms_rest + (carry_cfg.get("arms", Ar15Timeline.ARMS_SHIFT) as Vector3) * float(tl.present)
        weapon.transform = weapon_pose(amount) * (tl.weapon_offset as Transform3D)
    else:
        arms.position = arms_rest + Vector3(-0.03,0,-0.07)*tuck
        weapon.position += Vector3(-0.20,0.09,-0.12)*tuck
        weapon.basis *= Basis(Vector3.UP,0.65*tuck)*Basis(Vector3.FORWARD,0.55*tuck)
    magazine.transform = mag_rest
    magazine.visible = true
    var support := anchor("WPN_Support_L").global_position
    left_target = support
    var left_rot := 0.0
    var grip_mag := 0.0
    var open_left := 0.0
    if reload_on and tl.is_empty():
        var mag_hand := anchor("WPN_MagazineGrip")
        var seated_hand := mag_hand.global_position
        # Straight removal along local -Y, then out to the belt. No AK rocking hook.
        var belt := Vector3(-0.16,-0.27,0.06)
        var mag_offset := Vector3.ZERO
        if t < release:
            left_target = support.lerp(seated_hand,_w(0,release,t))
            grip_mag = _w(0,release,t)
        elif t < stow:
            var q := _w(release,stow,t)
            mag_offset = Vector3(0,-0.12,0).lerp(belt,_w(0.3,1,q)) * q
            grip_mag = 1.0
        elif t < draw:
            mag_offset = belt
            magazine.visible = false
            grip_mag = 1.0
        elif t < seat:
            mag_offset = belt.lerp(Vector3(0,-0.10,0),_w(draw,seat*0.86,t))
            mag_offset = mag_offset.lerp(Vector3.ZERO,_w(seat*0.86,seat,t))
            grip_mag = 1.0
        else:
            var end_t := dur
            var charge: float = float(markers.get("charge_handle",end_t))
            if action == A.RELOAD_EMPTY:
                var move_to := _w(seat,lerpf(seat,charge,0.6),t)
                var return_to := _w(charge,end_t,t)
                left_target = seated_hand.lerp(anchor("WPN_ChargeHandle").global_position,move_to)
                left_target = left_target.lerp(support,return_to)
                left_rot = move_to*(1.0-return_to)
                grip_mag = 1.0-return_to
            else:
                var back := _w(seat,dur,t)
                left_target = seated_hand.lerp(support,back)
                grip_mag = 1.0-back
        magazine.position += mag_offset
        if t >= release and t < seat: left_target = mag_hand.global_position
    # 时间轴应用：弹匣按数据走（武器空间直拉/视图空间弧线/腰带隐藏），
    # 支撑手目标由 grip 权重在护木↔弹匣握点↔拉机柄之间连续混合。
    if not tl.is_empty():
        grip_mag = float(tl.grip_mag)
        var grip_handle := float(tl.grip_handle)
        match int(tl.mag_mode):
            0:
                magazine.transform = Transform3D(mag_rest.basis, (tl.mag_xf as Transform3D).origin)
            1:
                magazine.global_transform = _carry_xf(float(tl.carry_u), bool(tl.carry_down))
            2:
                magazine.global_transform = global_transform * (tl.mag_xf as Transform3D)
        magazine.visible = bool(tl.mag_visible)
        if grip_mag > 0.0:
            left_target = left_target.lerp(anchor("WPN_MagazineGrip").global_position, grip_mag)
        if grip_handle > 0.0:
            left_target = left_target.lerp(anchor("WPN_ChargeHandle").global_position, grip_handle)
            left_rot = grip_handle
    var stroke := 0.0
    if not tl.is_empty():
        stroke = float(tl.stroke)
    elif reload_on and action == A.RELOAD_EMPTY:
        var charge: float = markers.charge_handle
        var start_t := lerpf(seat,charge,0.6)
        stroke = _w(start_t,charge,t)*(1.0-_w(charge,lerpf(charge,dur,0.65),t))
    var travel := _tl_travel()
    handle.position = handle_rest+Vector3(0,0,travel.x*stroke)
    bolt.position = bolt_rest+Vector3(0,0,travel.y*maxf(stroke,sin(clampf(shot_age/0.075,0,1)*PI)))
    # The hand follows the moving handle, not its pre-stroke position.
    if left_rot > 0:
        left_target += weapon.global_basis*Vector3(0,0,travel.x*stroke*left_rot)
    if reload_on and tl.is_empty() and bool(snapshot.get("charge_only",false)):
        var grip_handle := _w(0,0.28,p)*(1.0-_w(0.64,1,p))
        left_target = support.lerp(handle.global_position,grip_handle)
        grip_mag = grip_handle
    magazine_visible = magazine.visible
    for b in support_fingers:
        skeleton.set_bone_pose_rotation(b,skeleton.get_bone_pose_rotation(b).slerp(support_fingers[b],1.0-grip_mag))
    Hands.apply_shapes(skeleton,shapes.get("shapes",{}),{"grip_R":1.0,"grip_L":1.0-grip_mag,"mag_L":grip_mag})
    # 换弹手指层（数据驱动，见各枪时间轴 sample_fingers）：张开/握力/钩柄/
    # 扳机指四通道叠加在形状混合之上，只写指骨局部旋转、不动 IK 目标；
    # 非时间轴路径 fl 为空、行为与存量逐字一致。
    var fl := {}
    var fdeg := {}
    if use_timeline and reload_on:
        fl = _tl_fingers(t, dur, markers, action == A.RELOAD_EMPTY, bool(snapshot.get("charge_only",false)))
        fdeg = _tl_finger_deg()
    # 保持态握法层（逐枪 profile.grip 数据，见 ArProfile grips 表）：支撑手在
    # 护木上的手指卷曲微调，权重 (1-grip_mag)(1-curl_handle)——手离护木抓匣
    # 或钩拉机柄时让位给换弹手指层，换弹两端 grip_mag/curl_handle 均为 0、
    # 与保持姿势连续。无 grip 数据的枪本块不执行、行为与存量逐字一致。
    var grip_cfg: Dictionary = profile.get("grip", {})
    var hold_w := (1.0 - grip_mag) * (1.0 - float(fl.get("curl_handle", 0.0)))
    if hold_w > 0.001:
        if grip_cfg.has("curl"):
            Hands.curl(skeleton, Hands.FINGERS_L, grip_cfg["curl"], hold_w)
        if grip_cfg.has("thumb"):
            Hands.curl(skeleton, Hands.THUMB_L, grip_cfg["thumb"], hold_w)
    Hands.open_hand(skeleton,"L", float(fl.get("open_L", open_left)))
    if not fl.is_empty():
        if float(fl.squeeze_L) > 0.0:
            Hands.curl(skeleton, Hands.FINGERS_L, fdeg.curl, float(fl.squeeze_L))
            Hands.curl(skeleton, Hands.THUMB_L, fdeg.thumb, float(fl.squeeze_L))
        if float(fl.curl_handle) > 0.0:
            Hands.curl(skeleton, Hands.FINGERS_L, fdeg.handle, float(fl.curl_handle))
    Hands.curl(skeleton,["finger2-1.R","finger2-2.R","finger2-3.R"],[20,28,22],maxf(trigger_pull,clampf(1.0-shot_age/0.065,0,1)))
    if not fl.is_empty() and float(fl.trigger_R) > 0.0:
        Hands.curl(skeleton, Hands.INDEX_R, fdeg.trigger, float(fl.trigger_R))
    # 左肩根后移出画（契约 ROOT_RECESS_*）：纯旋转滚转锁骨，手的 IK 目标不动。
    Frame.apply_left_root_recess(skeleton, global_basis, Frame.ROOT_RECESS_AXIS_L, Frame.ROOT_RECESS_ANGLE_L)
    # 逐枪握法数据（profile.grip）：腕部朝向偏移（武器空间欧拉，度，进 IK 目标
    # 基底、按 grip_mag 向弹匣基底 slerp 时自然衰减）与可选的保持态握点微移
    # （武器空间，米；按保持权重衰减，抓匣/钩柄目标点不受影响）。
    var grip_basis := Basis.IDENTITY
    if grip_cfg.has("wrist_rot"):
        var ge := grip_cfg["wrist_rot"] as Vector3
        grip_basis = Basis.from_euler(Vector3(deg_to_rad(ge.x), deg_to_rad(ge.y), deg_to_rad(ge.z)))
    if grip_cfg.has("support_shift"):
        var shift_w := (1.0 - grip_mag) * (1.0 - clampf(left_rot, 0.0, 1.0))
        if shift_w > 0.001:
            left_target += weapon.global_basis * (grip_cfg["support_shift"] as Vector3) * shift_w
    var extra := HandAction.sample(hand_action)
    for side in ["R","L"]:
        var target: Vector3 = anchor("WPN_Grip_R").global_position if side == "R" else left_target
        var wrist_basis: Basis = weapon.global_basis*reference[side]
        if side == "L" and grip_basis != Basis.IDENTITY:
            wrist_basis = weapon.global_basis * grip_basis * reference[side]
        var palm: Vector3 = contact[side]
        if side == "L":
            wrist_basis = wrist_basis.slerp(weapon.global_basis*mag_basis,grip_mag)
            palm = palm.lerp(mag_palm,grip_mag)
        var goal := Transform3D(wrist_basis,target-wrist_basis*palm)
        if extra.has(side): goal = HandAction.apply_goal(self,goal,extra[side])
        var pole := to_global(Frame.POLE_R if side == "R" else Frame.POLE_L)
        var solved := IK.solve(skeleton,side,goal,pole)
        if not solved.ok:
            var label := "%s a%d p%.3f ads%.3f goal%s shoulder%s: %s"%[side,action,p,amount,str(to_local(goal.origin)),str(to_local(IK.world(skeleton,skeleton.find_bone("upperarm01."+side)).origin)),str(solved)]
            if not solver_failures.has(label): solver_failures.append(label)
        else: Hands.distribute_twist(skeleton,side,goal.basis)
        contact_error[side] = IK.world(skeleton,skeleton.find_bone("wrist."+side)).origin.distance_to(goal.origin)
    if sleeve_skin != null: sleeve_skin.update()
    if optic != null and camera != null:
        optic.camera = camera; optic.update_optic()

## Transactional view-layer attachment swap. No gameplay or save-state mutation.
func select_optic(id: String) -> bool:
    if weapon == null or id not in ["none", "sq01_frameless", "sq02_thinframe"]:
        return false
    var result := Asset.set_optic(weapon,id)
    if not result.failures.is_empty():
        return false
    optic = result.node
    optic_id = id
    if optic != null:
        optic.set_process(false)
    _layer(self)
    sample(amount)
    return true
