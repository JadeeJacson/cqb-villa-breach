extends "res://scripts/fps/pistol/pistol_presentation.gd"
## P17 first-person presentation. The FSM supplies time, Weapon confirms shots and
## magazine commits. This scene never advances a second action or changes inventory.
const Machine = preload("res://scripts/fps/core/fps_state_machine.gd")
const WeaponSpecs = preload("res://scripts/weapons/weapon_data.gd")
const SCENE := "res://assets/fps/pistol/g17_v2.gltf"
const REQUIRED := ["Idle","Draw","Holster","AimIn","AimOut","AimIdle","Fire","Last",
    "AimFire","AimLast","Locked","AimLocked","Reload","ReloadEmpty","AimReloadEmpty",
    "Inspect","ChamberCheck","CheckLocked"]
const LEFT_WRIST := Vector3(-0.028, -0.009, 0.055)
const RIGHT_WRIST := Vector3(0.015, -0.043, 0.080)
const INSPECT_TIME := 4.60
const CHECK_TIME := 1.95
const RESET_TIME := 0.16
# Keep the action's start and finish at the actual game pose. These are view-space
# composition offsets, not new weapon/hand trajectories or gameplay timings.
const RELOAD_WORKSPACE := Vector3(0, 0, 0.145)
const INSPECT_WORKSPACE := Vector3(0, 0, 0.112)
const RELOAD_BLEND_START := 0.66
const RELOAD_BLEND_END := 0.94
# View-space grip/body depth (negative is forward in Godot). The imported takes
# were staged for a farther camera; their original translations plus a fixed
# root offset caused a roughly 30cm push-pull during inspection.
const INSPECT_DEPTH := -0.335
const RELOAD_DEPTH := -0.340
const LONG_DEPTH_MARGIN := 0.023
const DEPTH_FOLLOW := 0.90
var suppressed := false
var extended := false
var _scope: Node3D
var _scope_lens: Dictionary
var _light_mount: Node3D
var clip := ""
var clip_time := 0.0
var _check_chamber := false
var _last_round := false
var _fire_ads := false
var _reload_ads := false
var _times := Profile.make()
var _outgoing := false
var _previous_action := Machine.Action.NONE
var _last_progress := 0.0
var _home: Transform3D
var _aim: Transform3D
var _support: Node3D
var _left: Node3D
var _right: Node3D
var _round: Node3D
var _can: Node3D
var _long: Node3D
var _flush: Node3D
var _muzzle: Node3D
var _tip: Node3D
var _trigger: Node3D
var _rear: Node3D
var _socket: Node3D
var _digits: Array[Node3D] = []
var _open: Array[Basis] = []
var _reload_nodes: Array[Node3D] = []
var _from: Dictionary = {}
var _mix_time := RESET_TIME
var _was_recovering := false

func _ready() -> void:
    var scene := load(SCENE) as PackedScene
    if scene == null:
        failure = "Missing G17 scene"
        return
    arms = scene.instantiate() as Node3D
    # Never take over the player's camera, even for the first frame.
    for cam in arms.find_children("*", "Camera3D", true, false):
        cam.free()
    add_child(arms)
    var players := arms.find_children("*", "AnimationPlayer", true, false)
    if players.size() != 1:
        failure = "Missing or ambiguous G17 animation player"
        return
    animation = players[0]
    animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    for item in REQUIRED:
        for prefix in ["", "SD_"]:
            if not animation.has_animation(prefix + item):
                failure = "Missing G17 clip " + prefix + item
                return
    var nodes := {}
    var contract = JSON.parse_string(FileAccess.get_file_as_string(Asset.BASE + "interface.json"))
    if not contract is Dictionary or contract.get("interface_version") != "realism-pistol-v1":
        failure = "Invalid pistol interface"
        return
    for key in ["WPN_Body","WPN_Magazine","WPN_Slide","WPN_Trigger","WPN_Barrel",
            "Forearm_L","Forearm_R","Hand_L","Option_Long","Option_Suppressor",
            "Option_Flush","FX_Muzzle_Long","FX_Casing","Round_Display"]:
        nodes[key] = Shared.find_named(arms, key)
        if nodes[key] == null:
            failure = "Missing G17 node " + key
            return
    weapon = nodes.WPN_Body
    var errors := Asset.validate_anchors(weapon, contract)
    if not errors.is_empty():
        failure = str(errors)
        return
    magazine = nodes.WPN_Magazine
    slide = nodes.WPN_Slide
    barrel = nodes.WPN_Barrel
    _trigger = nodes.WPN_Trigger
    _left = nodes.Forearm_L
    _right = nodes.Forearm_R
    _support = nodes.Hand_L
    _round = nodes.Round_Display
    _long = nodes.Option_Long
    _flush = nodes.Option_Flush
    _can = nodes.Option_Suppressor
    _tip = nodes.FX_Muzzle_Long
    # Weapon.try_fire already ejects one case from WPN_EjectionPort.
    nodes.FX_Casing.hide()
    _muzzle = Shared.find_named(weapon, "WPN_Muzzle")
    _rear = Shared.find_named(weapon, "WPN_SightRear")
    _socket = Shared.find_named(weapon, "WPN_OpticSocket")
    seated_transform = Shared.find_named(weapon, "WPN_MagazineSeated").transform
    for d in _support.find_children("Finger_L*", "Node3D", true, false):
        _digits.append(d)
    var thumb := Shared.find_named(_support, "Thumb_L")
    if _digits.size() != 12 or thumb == null:
        failure = "Incomplete G17 support hand"
        return
    _digits.append(thumb)
    # The imported clips animate local transforms (including finger joints).
    # Blend the complete animated chains, not just the gun and the wrist.
    for target_node in [weapon, magazine, slide, barrel, _trigger, _left, _right, _support]:
        _reload_nodes.append(target_node)
    _reload_nodes.append_array(_digits)
    for name_key in ["Index_R", "Thumb_R", "Index_R_Curl"]:
        var joint := Shared.find_named(arms, name_key)
        if joint == null:
            failure = "Missing G17 grip joint " + name_key
            return
        _reload_nodes.append(joint)
    _layers(arms)
    if not set_optic(optic_id):
        failure = "Unsupported G17 optic " + optic_id
        return
    _seek("Inspect", 2.45)
    for d in _digits:
        _open.append(d.basis)
    _seek("AimIdle", 0.0)
    _aim = weapon.transform
    _seek("Idle", 0.0)
    _home = weapon.transform
    sample(0.0)

func _seek(name_key: String, seconds: float) -> void:
    # In the source takes the long magazine and suppressor appear together.
    # On a mixed loadout follow the magazine for motion that touches its base.
    var long_take := extended if name_key in ["Reload", "ReloadEmpty", "AimReloadEmpty", "Inspect"] else suppressed
    var key := ("SD_" if long_take else "") + name_key
    if key != clip:
        clip = key
        animation.play(clip, 0.0)
    clip_time = clampf(seconds, 0, animation.current_animation_length)
    animation.seek(clip_time, true)

func configure_pistol(data, on: bool) -> Vector3:
    extended = int(data.mag_size) > int(_times.capacity)
    var sight := "none"
    if "optic" in data:
        sight = "scope" if int(data.optic) == WeaponSpecs.OPTIC_SCOPE else "sq02_thinframe"
    if OS.get_environment("CQB_PISTOL_OPTIC") == "none":
        sight = "none"
    if sight != optic_id and not set_optic(sight):
        push_warning("Cannot mount P17 optic " + sight)
    var has_light: bool = "flash_mounted" in data and bool(data.flash_mounted)
    if has_light and _light_mount == null:
        # The existing Weapon node owns and toggles the actual spotlight at the muzzle.
        _light_mount = Node3D.new()
        _light_mount.name = "PistolLightMount"
        weapon.add_child(_light_mount)
        var kit = load("res://scripts/weapons/gun_kit.gd")
        kit.build_flash_mount(_light_mount, "pistol")
        var base := _light_mount.get_child(0) as Node3D
        base.position = _muzzle.position + Vector3(0, -0.041, 0.039)
        _layers(_light_mount)
    if _light_mount != null:
        _light_mount.visible = has_light
    return set_suppressed(on)

func set_optic(id: String) -> bool:
    if not super.set_optic("none" if id == "scope" else id):
        return false
    if id == "scope":
        if _scope == null:
            _scope = Node3D.new()
            _scope.name = "PistolScope"
            _socket.add_child(_scope)
            var kit = load("res://scripts/weapons/gun_kit.gd")
            # Rest the rings on the slide. Keep the rear aperture at the socket.
            var cfg: Dictionary = kit.OPTICS.scope
            var origin := Vector3(0, cfg.tube_r + cfg.ring_r_add, cfg.back_off)
            _scope_lens = kit.build_optic(true, _scope, origin)
            _layers(_scope)
        optic_id = id
    if _scope != null:
        _scope.visible = id == "scope"
    return true

func set_suppressed(on: bool) -> Vector3:
    suppressed = on
    _attachments()
    return _muzzle.to_local(_tip.global_position) if on else Vector3.ZERO

func _attachments() -> void:
    # Authored epsilon scales only encode visibility. Keep sockets at unit scale.
    for part in [_can, _long, _flush, _round]:
        part.scale = Vector3.ONE
    _can.visible = suppressed
    _long.visible = extended
    _flush.visible = not extended
    _round.visible = _ammo > 0 or (_reloading() and clip_time >= 0.78)

# Sound-only markers share the FSM clock. None of these can transfer ammunition.
func inspection_action(quick: bool) -> Dictionary:
    _check_chamber = quick
    if components.locked:
        return {"dur":CHECK_TIME, "markers":{"touch":0.32, "release_hand":1.53}}
    if quick:
        return {"dur":CHECK_TIME, "markers":{"slide_pull":0.32, "return_slide":1.40}}
    return {"dur":INSPECT_TIME, "markers":{"remove":0.50, "replace":2.22,
        "slide_pull":2.86, "return_slide":3.71}}

func _can_recover(action: int) -> bool:
    return action == Machine.Action.NONE

func enter(ammo_now: int) -> void:
    super.enter(ammo_now)
    recovery_t = -1.0
    _from.clear()
    _previous_action = Machine.Action.NONE
    _last_progress = 0.0
    _outgoing = false
    _was_recovering = false
    amount = 0.0

func confirmed_shot(ammo_after: int) -> void:
    super.confirmed_shot(ammo_after)
    if _trigger_t == 0.0:
        _last_round = ammo_after == 0
        _fire_ads = amount >= 0.5

func begin_reload(empty: bool) -> void:
    super.begin_reload(empty)
    _reload_ads = empty and amount >= 0.5

func _reloading() -> bool:
    return int(snapshot.get("action", 0)) in [Machine.Action.RELOAD_TAC, Machine.Action.RELOAD_EMPTY]

# Monotone cubic Hermite retiming. Preserve each authored contact exactly,
# but avoid the old instantaneous velocity changes at piecewise-linear knots.
static func _retime(time: float, source: Array, dest: Array) -> float:
    var count := source.size()
    if time <= float(source[0]):
        return float(dest[0])
    if time >= float(source[count - 1]):
        return float(dest[count - 1])
    var rates: Array[float] = []
    var slopes: Array[float] = []
    for i in range(count - 1):
        rates.append((float(dest[i + 1]) - float(dest[i])) / (float(source[i + 1]) - float(source[i])))
    slopes.append(rates[0])
    for i in range(1, count - 1):
        var a := float(source[i]) - float(source[i - 1])
        var b := float(source[i + 1]) - float(source[i])
        var w1 := 2.0 * b + a
        var w2 := b + 2.0 * a
        # Weighted harmonic mean is shape-preserving for these positive secants.
        slopes.append((w1 + w2) / (w1 / rates[i - 1] + w2 / rates[i]))
    slopes.append(rates[-1])
    for i in range(count - 1):
        var width := float(source[i + 1]) - float(source[i])
        if time <= float(source[i + 1]):
            var u := (time - float(source[i])) / width
            var u2 := u * u
            var u3 := u2 * u
            return (2.0*u3 - 3.0*u2 + 1.0)*float(dest[i]) + (u3 - 2.0*u2 + u)*width*slopes[i] + (-2.0*u3 + 3.0*u2)*float(dest[i + 1]) + (u3 - u2)*width*slopes[i + 1]
    return float(dest[-1])

func _reload_time(t: float, empty: bool) -> float:
    var r: Dictionary = _times["reload_empty" if empty else "reload_tac"]
    var m: Dictionary = r.markers
    var source := [0.0, m.mag_release, m.mag_stow, m.mag_draw, m.mag_seat]
    var dest := [0.0, 0.315, 0.68, 0.78, 1.264]
    if empty:
        source.append(m.slide_release)
        dest.append(1.54)
    source.append(r.dur)
    dest.append(2.0)
    return _retime(t, source, dest)

func _sample_reload(empty: bool, at: float) -> void:
    var take := "ReloadEmpty" if empty else "Reload"
    if not (_reload_ads and empty) or at >= RELOAD_BLEND_END:
        _seek(take, at)
        return
    _seek("AimReloadEmpty", at)
    if at <= RELOAD_BLEND_START:
        return
    # Both takes share the work area, but their starts and ends differ. Crossfade
    # only in the common phase, keep magazine-relative and wrist chains coherent.
    var saved: Array[Transform3D] = []
    for node in _reload_nodes:
        saved.append(node.transform)
    _seek(take, at)
    var weight := smoothstep(RELOAD_BLEND_START, RELOAD_BLEND_END, at)
    for i in _reload_nodes.size():
        _reload_nodes[i].transform = saved[i].interpolate_with(_reload_nodes[i].transform, weight)

func _sight_target() -> Transform3D:
    var lens := _rear.position
    if optic_id == "scope":
        lens = _socket.position + _scope_lens.lens.position
    elif optic != null:
        lens = _socket.position + optic.lens_center
    return Transform3D(Basis.IDENTITY, Vector3(-lens.x, -lens.y, -Profile.EYE_RELIEF_M - lens.z))

func _frame_action_depth(goal: float) -> void:
    # This is an analytic camera-space translation of the entire rig, not an
    # independent gun transform. It leaves every relative hand/weapon/magazine
    # contact and joint rotation intact and retains a small authored depth accent.
    var actual := (arms.transform * weapon.transform).origin.z
    arms.position.z += DEPTH_FOLLOW * (goal - actual)

func _work_depth(base: float) -> float:
    return base - (LONG_DEPTH_MARGIN if suppressed else 0.0)

func _pose(action: int, t: float, p: float, ads: float) -> void:
    var hip := Transform3D(_home.basis, Profile.HIP_POSITION)
    var aimed := _sight_target()
    var target := hip.interpolate_with(aimed, ads)
    arms.transform = Transform3D.IDENTITY
    if _reloading():
        var empty := action == Machine.Action.RELOAD_EMPTY
        var at := _reload_time(t, empty)
        _sample_reload(empty, at)
        # An aimed reload starts at the sight but always finishes at hip. Anchor
        # changes are independent of the FSM's rapid ADS cancellation.
        var hip_anchor := hip * _home.affine_inverse()
        var start_anchor := aimed * _aim.affine_inverse() if _reload_ads and empty else hip_anchor
        var workspace := Transform3D(Basis.IDENTITY, RELOAD_WORKSPACE)
        var entering := smoothstep(0.0, 0.48, at)
        var finishing := smoothstep(1.48, 2.0, at)
        if at < 0.48:
            arms.transform = start_anchor.interpolate_with(workspace, entering)
        else:
            arms.transform = workspace.interpolate_with(hip_anchor, finishing)
        var start_depth := aimed.origin.z if _reload_ads and empty else hip.origin.z
        var work_depth := lerpf(start_depth, _work_depth(RELOAD_DEPTH), entering)
        _frame_action_depth(lerpf(work_depth, hip.origin.z, finishing))
    elif action == Machine.Action.INSPECT:
        var inspect := "CheckLocked" if components.locked else ("ChamberCheck" if _check_chamber else "Inspect")
        _seek(inspect, p * (INSPECT_TIME if inspect == "Inspect" else CHECK_TIME))
        var active := smoothstep(0.0, 0.16, p) * (1.0 - smoothstep(0.82, 1.0, p))
        # Keep a stable working distance during the display and the return to
        # the upper assembly. The close-up is a modest, intentional approach
        # rather than the baked 20–30cm thrust and withdrawal of the whole gun.
        var closeup := smoothstep(0.52, 0.67, p) * (1.0 - smoothstep(0.79, 0.94, p)) if inspect == "Inspect" else active
        arms.position = (hip.origin - _home.origin).lerp(INSPECT_WORKSPACE, active)
        var inspect_depth := _work_depth(INSPECT_DEPTH) + 0.024 * closeup
        _frame_action_depth(lerpf(hip.origin.z, inspect_depth, active))
        if inspect == "Inspect":
            # While the detached magazine is presented, reduce the exaggerated
            # depth difference between the two hands. Translate the supporting
            # palm and the magazine together in arm space. Complete the correction
            # before either insertion or slide contact, and preserve finger grips.
            var display := smoothstep(0.92, 1.18, clip_time) * (1.0 - smoothstep(1.58, 1.86, clip_time))
            var travel := Vector3(0.028, 0.008, -0.063 if not extended else -0.080) * display
            _support.position += travel
            magazine.position += weapon.basis.inverse() * travel
    elif action in [Machine.Action.DRAW, Machine.Action.HOLSTER]:
        _seek("Draw" if action == Machine.Action.DRAW else "Holster", p * 0.4)
        arms.position = hip.origin - _home.origin
    elif recovery_t >= 0.0:
        # Resume at the seated pose. The slide itself waits for the recovery latch.
        var at := _retime(recovery_t, [0.0, 0.24, 0.40], [1.264, 1.54, 2.0])
        _seek("ReloadEmpty", at)
        var anchor := target * _home.affine_inverse()
        var finishing := smoothstep(1.48, 2.0, at)
        arms.transform = Transform3D(Basis.IDENTITY, RELOAD_WORKSPACE).interpolate_with(anchor, finishing)
        _frame_action_depth(lerpf(_work_depth(RELOAD_DEPTH), target.origin.z, finishing))
    elif _trigger_t < 0.4 and action in [Machine.Action.NONE, Machine.Action.FIRE]:
        var shot := "Last" if _last_round else "Fire"
        _seek(("Aim" if _fire_ads else "") + shot, _trigger_t)
        var ref := _aim if _fire_ads else _home
        # Most recoil comes from the director. Preserve only a little local hand lag.
        var local_kick := ref.affine_inverse() * weapon.transform
        arms.transform = target * Transform3D.IDENTITY.interpolate_with(local_kick, 0.23) * weapon.transform.affine_inverse()
    elif amount > 0.0 and amount < 1.0:
        _seek("AimOut" if _outgoing else "AimIn", (1.0 - amount if _outgoing else amount) * 0.30)
        arms.position = (hip.origin - _home.origin).lerp(aimed.origin - _aim.origin, ads)
    elif amount >= 1.0:
        # Keep the rear sight exactly centered while allowing the tiny authored
        # hand/forearm follow-through instead of a completely frozen pose.
        var name_key := "AimLocked" if components.locked else "AimIdle"
        var key := ("SD_" if suppressed else "") + name_key
        _seek(name_key, fposmod(motion_clock * 0.32, animation.get_animation(key).length))
        arms.transform = aimed * weapon.transform.affine_inverse()
    else:
        var label := "Locked" if components.locked else "Idle"
        var key := ("SD_" if suppressed else "") + label
        # The base clips are short loops; stretch the subtle idle to avoid an
        # overly regular fast pulse on top of the shared motion director.
        _seek(label, fposmod(motion_clock * 0.42, animation.get_animation(key).length))
        arms.position = hip.origin - _home.origin

func cancel_action(_was_committed: bool) -> void:
    super.cancel_action(_was_committed)
    if magazine != null:
        magazine.visible = true

func _remember() -> void:
    # Store view-space contacts rather than blending the hand and cuff independently.
    _from = {"body":arms.transform * weapon.transform, "hand":arms.transform * _support.transform,
        "slide":slide.position, "barrel":barrel.position, "inspect":_previous_action == Machine.Action.INSPECT,
        "left":_support.basis.inverse() * _left.basis, "right":weapon.basis.inverse() * _right.basis,
        "mag":magazine.transform}
    for d in _digits:
        _from[d] = d.basis
    _mix_time = 0.0

func _settle() -> void:
    if _from.is_empty():
        return
    if _mix_time >= RESET_TIME:
        _from.clear()
        return
    var k := smoothstep(0.0, RESET_TIME, _mix_time)
    var inv := arms.transform.affine_inverse()
    var l := (_from.left as Basis).orthonormalized().slerp((_support.basis.inverse() * _left.basis).orthonormalized(), k)
    var r := (_from.right as Basis).orthonormalized().slerp((weapon.basis.inverse() * _right.basis).orthonormalized(), k)
    weapon.transform = inv * (_from.body as Transform3D).interpolate_with(arms.transform * weapon.transform, k)
    _support.transform = inv * (_from.hand as Transform3D).interpolate_with(arms.transform * _support.transform, k)
    _left.transform = Transform3D(_support.basis * l, _support.transform * LEFT_WRIST)
    _right.transform = Transform3D(weapon.basis * r, weapon.transform * RIGHT_WRIST)
    magazine.transform = (_from.mag as Transform3D).interpolate_with(magazine.transform, k)
    # A cancelled check can leave the slide partly drawn. Its spring returns faster
    # than the wrists. A confirmed shot or latched slide always takes precedence.
    if _from.inspect and not components.locked and components.time >= components.CYCLE and _trigger_t >= 0.4:
        var closing := smoothstep(0.0, 0.085, _mix_time)
        slide.position = (_from.slide as Vector3).lerp(slide.position, closing)
        barrel.position = (_from.barrel as Vector3).lerp(barrel.position, closing)
    for d in _digits:
        d.basis = (_from[d] as Basis).orthonormalized().slerp(d.basis.orthonormalized(), k)

func _support_action(a: int, p: float) -> void:
    var throwing := a == Machine.Action.THROW
    var track := Actions.sample({"a":a, "p":p})
    var key := "R" if throwing else "L"
    if not track.has(key):
        return
    var pose: Dictionary = track[key]
    var offset: Vector3 = pose.pos
    var turn: Vector3 = pose.rot
    if throwing:
        offset.x = -offset.x - 0.07 * smoothstep(0, 0.18, p) * (1 - smoothstep(0.5, 1.0, p))
        # Keep the rearward windup clear of the eye with the shorter pistol arm offset.
        offset.z = minf(offset.z, 0.018)
        offset.x -= 0.042 * smoothstep(0.0, 0.15, p) * (1.0 - smoothstep(0.35, 0.78, p))
        turn.x = clampf(turn.x, -9.0, 16.0)
        turn.y = -turn.y
        turn.z = -turn.z
    # The old IK poses are wrist goals. Rotate the entire support chain about the cuff.
    var rotation := Basis.from_euler(turn * (PI / 180.0) * (0.60 if throwing else 0.24))
    var pivot := _left.position
    var move := Transform3D(rotation, pivot + offset - rotation * pivot)
    _support.transform = move * _support.transform
    _left.transform = move * _left.transform
    var opening := float(pose.open)
    if throwing and p < 0.30 / 0.85:
        opening *= 0.38
    for i in _digits.size():
        _digits[i].basis = _digits[i].basis.slerp(_open[i], opening)

func sync_state(delta: float, snap: Dictionary, ammo_now: int) -> void:
    if not is_finite(delta) or delta < 0:
        return
    _mix_time += delta
    super.sync_state(delta, snap, ammo_now)

func sample(value: float) -> void:
    if not failure.is_empty() or animation == null:
        return
    var a := int(snapshot.get("action", 0))
    var p := float(snapshot.get("action_p", 0.0))
    var t := float(snapshot.get("action_t", 0.0))
    var interrupted := a != _previous_action and _last_progress < 0.99 and _previous_action in [
        Machine.Action.INSPECT, Machine.Action.RELOAD_TAC, Machine.Action.RELOAD_EMPTY,
        Machine.Action.INTERACT, Machine.Action.THROW, Machine.Action.DRAW, Machine.Action.HOLSTER]
    # Finish the low draw pose before blending into a pending slide release.
    var recovering := recovery_t >= 0 and a not in [Machine.Action.DRAW, Machine.Action.HOLSTER]
    var entering_reload := a != _previous_action and a in [Machine.Action.RELOAD_TAC, Machine.Action.RELOAD_EMPTY]
    # The first 0.16s precede the release contact. This also bridges a partial
    # ADS or inspect interruption without making a magazine jump to a new pose.
    if interrupted or entering_reload or (recovering and not _was_recovering):
        _remember()
    _previous_action = a
    _last_progress = p
    _was_recovering = recovering
    if not is_equal_approx(value, amount):
        _outgoing = value < amount
    amount = clampf(value, 0, 1)
    _pose(a, t, p, smoothstep(0.0, 1.0, amount))
    _attachments()
    var inspecting := a == Machine.Action.INSPECT
    if not inspecting:
        _check_chamber = false
    # Seated means physically seated; tiny interpolated differences in the
    # baked idle/aim clips must not accumulate or move the magazine in its well.
    if (_reloading() and clip_time >= 1.264) or (not _reloading() and (not inspecting or _check_chamber or components.locked)):
        magazine.transform = seated_transform
    # Only an inspection can temporarily pull the slide without changing its latch.
    if not inspecting or components.locked or components.time < components.CYCLE:
        var motion: Dictionary = components.sample()
        slide.position = motion.slide
        barrel.position = motion.barrel
    if a in [Machine.Action.THROW, Machine.Action.INTERACT]:
        _support_action(a, p)
    _settle()
    # Rotation and translation tracks interpolate independently between baked samples.
    # Reattach both cuffs at the current wrist pivots, retaining authored forearm twist.
    _left.position = _support.transform * LEFT_WRIST
    _right.position = weapon.transform * RIGHT_WRIST
    if trigger_pull > 0:
        _trigger.rotation.x = minf(_trigger.rotation.x, -0.12 * trigger_pull)
    var prop := a == Machine.Action.THROW and p >= 0.20 and p < 0.30 / 0.85
    if prop or hand_prop != null:
        _show_prop(prop)
        if prop:
            hand_prop.transform = arms.transform * _support.transform
    contact_error.L = _left.position.distance_to(_support.transform * LEFT_WRIST)
    contact_error.R = _right.position.distance_to(weapon.transform * RIGHT_WRIST)
    if optic_id == "scope":
        _scope_lens.mat.albedo_color.a = _scope_lens.alpha * smoothstep(0.30, 0.85, amount)
    elif optic != null:
        optic.camera = camera
        optic.update_optic()
