extends Node3D
## Isolated V2 × pinned PR7 AK. Does not inherit/mutate production actors or ammo.
## Ordered writer: manual base AnimationPlayer -> rotations-only arm solve -> sockets.
signal action_event(token: int, event_name: String)
const Actor = preload("res://scripts/characters/v2/character_v2.gd")
const Asset = preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
const IK = preload("res://scripts/characters/ak_integration/ak_contact_ik.gd")
const PLAYBACK_RATE := 0.85 # 5.1 authored seconds / 6.0 wall seconds; prototype timing.
const Timeline = preload("res://scripts/characters/ak_integration/ak_action_timeline.gd")
@export var automatic := true
var actor: Node3D
var weapon: Node3D
var magazine: Node3D
var spare_magazine: Node3D
var body: Node3D
var left_socket: Node3D
var pouch_old: Node3D
var pouch_new: Node3D
var failure := ""
var mode := "ready"
var action_time := 0.0
var action_token := 0
var event_cursor := 0
var events: Array[String] = []
var loaded_rounds := 17
var spare_rounds := 30
var stowed_rounds := 0
var aim_weight := 0.0
var aim_target := 0.0
var right_error := 0.0
var left_error := 0.0
var solver_failures: Array[String] = []
var hand_contact: Dictionary = {}
var wrist_reference: Dictionary = {}
var hand_mount := Transform3D.IDENTITY
var reparent_errors: Array[Dictionary] = []
var contract: Dictionary = {}
var old_seated := Transform3D.IDENTITY
var new_seated := Transform3D.IDENTITY
var initial_magazine: Node3D
var base_positions: Array[Vector3] = []
var base_rotations: Array[Quaternion] = []
var base_scales: Array[Vector3] = []
var cancel_hand := Transform3D.IDENTITY
var cancel_weapon := Transform3D.IDENTITY

func _ready() -> void:
    actor = Actor.new()
    actor.initial_clip = "aim_idle"
    add_child(actor)
    if not actor.load_failure.is_empty():
        failure = actor.load_failure
        return
    actor.animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    actor.animation_player.pause()
    actor.animation_player.seek(0.0,true)
    actor.skeleton.force_update_all_bone_transforms()
    for bone in actor.skeleton.get_bone_count():
        base_positions.append(actor.skeleton.get_bone_pose_position(bone))
        base_rotations.append(actor.skeleton.get_bone_pose_rotation(bone))
        base_scales.append(actor.skeleton.get_bone_pose_scale(bone))
    # The replacement is visible: hide only the superseded training prop/cuffs.
    for mesh in actor.weapon_meshes + actor.cuff_meshes: mesh.visible = false
    for side in ["R","L"]:
        var wrist := IK.world(actor.skeleton,actor.skeleton.find_bone("wrist."+side))
        var fingers := Vector3.ZERO
        for digit in [2,3,4,5]:
            fingers += IK.world(actor.skeleton,actor.skeleton.find_bone("finger%d-1.%s"%[digit,side])).origin
        fingers /= 4.0
        # Palm surface marker tied to actual skeleton, not a magic world wrist point.
        var surface := wrist.origin.lerp(fingers,0.55) + Vector3(-0.018 if side=="R" else 0.018,0,0)
        hand_contact[side] = wrist.affine_inverse()*surface
        wrist_reference[side] = global_basis.inverse()*wrist.basis
    var result := Asset.instantiate_checked("ak")
    if result["root"] == null:
        failure = "; ".join(result["failures"])
        return
    contract = result["contract"]
    if contract.get("interface_version","") != "realism-ak-v1":
        result["root"].free()
        failure = "AK interface required"
        return
    weapon = result["root"]
    add_child(weapon)
    body = Asset.find_named(weapon,"WPN_Body")
    magazine = Asset.find_named(weapon,"WPN_Magazine")
    initial_magazine = magazine
    old_seated = magazine.transform
    new_seated = old_seated
    left_socket = Node3D.new()
    left_socket.name = "LeftWristMagazineSocket"
    add_child(left_socket)
    pouch_old = Node3D.new()
    pouch_old.name = "RetainedMagazineSocket"
    add_child(pouch_old)
    pouch_old.transform = Transform3D(Basis.IDENTITY,Vector3(-0.35,1.12,-0.21))
    pouch_new = Node3D.new()
    pouch_new.name = "SpareMagazineSocket"
    add_child(pouch_new)
    pouch_new.transform = Transform3D(Basis.IDENTITY,Vector3(-0.24,1.12,-0.21))
    spare_magazine = magazine.duplicate() as Node3D
    spare_magazine.name = "WPN_SpareMagazine"
    pouch_new.add_child(spare_magazine)
    spare_magazine.transform = Transform3D.IDENTITY
    sample_pose()

func _process(delta: float) -> void:
    if automatic: advance_action(delta)

func set_aim(value: bool) -> void:
    aim_target = 1.0 if value else 0.0

func begin_reload() -> bool:
    if not failure.is_empty() or mode!="ready" or spare_rounds<=0 or loaded_rounds>=30:
        return false
    # This slice has one real spare. A later inventory adapter supplies another.
    mode = "reload"
    action_time = 0.0
    action_token += 1
    event_cursor = 0
    events.clear()
    sample_pose()
    return true

func cancel_reload() -> bool:
    if mode != "reload" or action_time >= 0.70:
        return false  # explicit bounded contract; no teleport recovery after detaching.
    cancel_hand = Transform3D(global_basis.inverse()*IK.world(actor.skeleton,actor.skeleton.find_bone("wrist.L")).basis,to_local(contact_world("L")))
    cancel_weapon = weapon.transform
    mode = "return"
    action_time = 0.0
    sample_pose()
    action_event.emit(action_token,"cancelled_before_detach")
    return true

func advance_action(delta: float) -> void:
    if not failure.is_empty() or delta < 0.0: return
    aim_weight = move_toward(aim_weight,aim_target,delta*3.0)
    if mode == "return":
        action_time = minf(action_time+delta,0.35)
        sample_pose()
        if action_time >= 0.35: mode = "ready"
        return
    if mode != "reload":
        sample_pose()
        return
    var next := minf(action_time+delta*PLAYBACK_RATE,Timeline.DURATION)
    # Sample each real boundary before ownership/inventory changes, even at low FPS.
    while event_cursor < Timeline.EVENTS.size() and float(Timeline.EVENTS[event_cursor][0]) <= next:
        action_time = float(Timeline.EVENTS[event_cursor][0])
        sample_pose()
        var event_name: String = Timeline.EVENTS[event_cursor][1]
        if not _apply_event(event_name):
            failure = "rejected internal action boundary " + event_name
            return
        event_cursor += 1
        events.append(event_name)
        action_event.emit(action_token,event_name)
    action_time = next
    sample_pose()

func _apply_event(event_name: String) -> bool:
    if mode != "reload" or event_cursor >= Timeline.EVENTS.size() or events.has(event_name): return false
    if event_name != Timeline.EVENTS[event_cursor][1] or absf(action_time-float(Timeline.EVENTS[event_cursor][0])) > 0.00001: return false
    match event_name:
        "release_latch": _attach_to_hand(magazine)
        "stow_old": _reparent_preserving(magazine,pouch_old)
        "grasp_new": _attach_to_hand(spare_magazine)
        "lock_magazine":
            _reparent_preserving(spare_magazine,body.get_parent())
            spare_magazine.transform = new_seated
            # One semantic commit; repeated pose sampling never enters this path.
            stowed_rounds = loaded_rounds
            loaded_rounds = spare_rounds
            spare_rounds = 0
        "finished":
            magazine = spare_magazine
            mode = "ready"
    return true

func _attach_to_hand(node: Node3D) -> void:
    _update_wrist_socket()
    _reparent_preserving(node,left_socket)
    hand_mount = node.transform

func _reparent_preserving(node: Node3D, parent: Node3D) -> void:
    var before := node.global_transform
    node.reparent(parent,true)
    var after := node.global_transform
    reparent_errors.append({"time":action_time,"position_m":before.origin.distance_to(after.origin),
        "angle_rad":before.basis.get_rotation_quaternion().angle_to(after.basis.get_rotation_quaternion())})

func _update_wrist_socket() -> void:
    left_socket.global_transform = IK.world(actor.skeleton,actor.skeleton.find_bone("wrist.L"))

func _weapon_pose() -> Transform3D:
    var stock := Vector3(0.13,1.476,-0.016)
    var basis := Basis(Vector3.RIGHT,lerpf(-0.32,0.0,aim_weight))
    var pose := Transform3D(basis,stock-basis*Vector3(0,0.016,0.336))
    if mode == "reload":
        var blend := Timeline.between(action_time,0.0,0.45)*(1.0-Timeline.between(action_time,4.35,5.10))
        var reload_basis := Basis(Vector3.BACK,0.12)*Basis(Vector3.RIGHT,-0.10)
        pose = Timeline.mix(pose,Transform3D(reload_basis,Vector3(0.16,1.41,-0.37)),blend)
    if mode == "return": pose = Timeline.mix(cancel_weapon,pose,Timeline.between(action_time,0.0,0.35))
    return pose

func sample_pose() -> void:
    if not failure.is_empty() or weapon==null: return
    # Re-evaluate full source pose, then write only arm rotations. No competing player.
    # Reset even source-pruned/untracked bones; seek alone does not reset those.
    for bone in actor.skeleton.get_bone_count():
        actor.skeleton.set_bone_pose_position(bone,base_positions[bone])
        actor.skeleton.set_bone_pose_rotation(bone,base_rotations[bone])
        actor.skeleton.set_bone_pose_scale(bone,base_scales[bone])
    actor.skeleton.force_update_all_bone_transforms()
    # Natural support-side shoulder protraction, rotation only; no reach stretching.
    var clavicle: int = actor.skeleton.find_bone("clavicle.L")
    IK.set_world_basis(actor.skeleton,clavicle,Basis(global_basis*Vector3.UP,-0.20)*IK.world(actor.skeleton,clavicle).basis)
    weapon.transform = _weapon_pose()
    var seated := weapon.transform*old_seated
    var left_basis: Basis = weapon.basis*wrist_reference["L"]
    var left_point := to_local(Asset.find_named(body,"WPN_Support_L").global_position)
    if mode == "return":
        var blend := Timeline.between(action_time,0.0,0.35)
        left_point = cancel_hand.origin.lerp(left_point,blend)
        left_basis = cancel_hand.basis.slerp(left_basis,blend)
    var desired_old := seated
    var desired_new := pouch_new.transform
    if mode == "reload":
        desired_old = Timeline.old_mag(action_time,seated,pouch_old.transform)
        desired_new = Timeline.new_mag(action_time,seated,pouch_new.transform)
        var grasp_basis: Basis = Basis(Vector3.FORWARD,deg_to_rad(70.0))*wrist_reference["L"]
        var old_grip := desired_old*Vector3(-0.024,-0.04,-0.025)
        var new_grip := desired_new*Vector3(-0.024,-0.04,-0.025)
        var support := left_point
        if action_time <= 0.55:
            var blend := Timeline.between(action_time,0.0,0.55)
            left_point = support.lerp(old_grip,blend)
            left_basis = left_basis.slerp(desired_old.basis*grasp_basis,blend)
        elif action_time <= 2.10:
            left_point = old_grip
            left_basis = desired_old.basis*grasp_basis
        elif action_time <= 2.55:
            var blend := Timeline.between(action_time,2.10,2.55)
            left_point = old_grip.lerp(new_grip,blend)
            left_basis = desired_old.basis.slerp(desired_new.basis,blend)*grasp_basis
        elif action_time <= 4.15:
            left_point = new_grip
            left_basis = desired_new.basis*grasp_basis
        else:
            var blend := Timeline.between(action_time,4.15,4.85)
            left_point = new_grip.lerp(support,blend)
            left_basis = (desired_new.basis*grasp_basis).slerp(weapon.basis*wrist_reference["L"],blend)
    var right_point := to_local(Asset.find_named(body,"WPN_Grip_R").global_position)
    var right_basis: Basis = weapon.basis*wrist_reference["R"]
    _solve_hand("R",right_point,right_basis)
    _solve_hand("L",left_point,left_basis)
    # First procedural grasp pass; full skin-to-surface contact remains a visual gate.
    _shape_fingers("R",0.70,true)
    _shape_fingers("L",0.85 if mode=="reload" and action_time>=0.45 and action_time<=4.30 else 0.55,false)
    _update_wrist_socket()
    # During hand ownership the actual bone socket, not the display path, drives mesh.
    if mode == "reload":
        if magazine.get_parent()==left_socket:
            magazine.transform = hand_mount
        elif action_time < 0.70:
            magazine.global_transform = global_transform*desired_old
        elif magazine.get_parent()==pouch_old:
            magazine.global_transform = global_transform*desired_old
        if spare_magazine.get_parent()==left_socket:
            spare_magazine.transform = hand_mount
        elif spare_magazine.get_parent()==pouch_new:
            spare_magazine.global_transform = global_transform*desired_new
    var actual_right := contact_world("R")
    right_error = actual_right.distance_to(global_transform*right_point)
    left_error = contact_world("L").distance_to(global_transform*left_point)

func _solve_hand(side: String, point: Vector3, basis: Basis) -> void:
    var world_basis := global_basis*basis
    var goal := Transform3D(world_basis,to_global(point)-world_basis*hand_contact[side])
    var sign_x := 1.0 if side=="R" else -1.0
    var pole := to_global(Vector3(sign_x*0.48,1.15,-0.20))
    var result := IK.solve(actor.skeleton,side,goal,pole)
    if not result["ok"]:
        var label := "%s t=%.3f %s"%[side,action_time,str(result)]
        if not solver_failures.has(label): solver_failures.append(label)

func contact_world(side: String) -> Vector3:
    return IK.world(actor.skeleton,actor.skeleton.find_bone("wrist."+side))*hand_contact[side]

func inventory_total() -> int:
    return loaded_rounds+spare_rounds+stowed_rounds

func _shape_fingers(side: String, amount: float, keep_index: bool) -> void:
    for digit in [2,3,4,5]:
        var weight := 0.08 if keep_index and digit==2 else amount
        for segment in [1,2]:
            var bone: int = actor.skeleton.find_bone("finger%d-%d.%s"%[digit,segment,side])
            var angle := weight*(0.58 if segment==1 else 0.76)
            actor.skeleton.set_bone_pose_rotation(bone,base_rotations[bone]*Quaternion(Vector3.RIGHT,angle))
    actor.skeleton.force_update_all_bone_transforms()
