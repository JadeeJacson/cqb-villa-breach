extends Node3D
## Camera-space rifle clips. The director supplies the live action phase and
## confirmed shots. Only the visual rewind of an interrupted reload runs locally.
const A = preload("res://scripts/fps/core/fps_state_machine.gd").Action
const Profiles = preload("res://scripts/fps/core/fps_weapon_profile.gd")
const Asset = preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
const Data = preload("res://scripts/weapons/weapon_data.gd")
const SCENE := "res://assets/fps/ak/classic/ak47.gltf"
const CLIPS := ["Idle", "AimIn", "AimIdle", "AimOut", "Fire", "AimFire", "Inspect",
        "Reload", "ReloadEmpty", "Draw", "Holster", "Unbrace"]
const LEFT_WRIST := Vector3(-0.039, -0.048, 0.049)
const RIGHT_WRIST := Vector3(0.043, -0.089, 0.037)
const RELOAD := 2.25
const EMPTY := 2.70
const CHARGE_START := 1.55
const RETURN_TIME := 0.17

var camera: Camera3D
var automatic := false
var failure := ""
var arms: Node3D
var animation: AnimationPlayer
var weapon: Node3D
var magazine: Node3D
var bolt: Node3D
var optic: Node3D
var optic_kind := Data.OPTIC_IRON
var flashlight := false
var profile := {}
var hand_action := {}
var prop_kind := ""
var amount := 0.0
var pending_begin := false
var request_failures: Array[String] = []
var rate := 0.0
var reload_t := 0.0
var clip := ""
var clip_time := 0.0
var _spare: Node3D
var _rounds: Node3D
var _left: Node3D
var _right: Node3D
var _hand: Node3D
var _digits: Array[Node3D] = []
var _rest: Transform3D
var _aim: Transform3D
var _lens := {}
var _aim_l: Basis
var _aim_r: Basis
var _offset := Vector3.ZERO
var _shot_age := 1.0
var _source := {}
var _mix_time := 0.0
var _previous := A.NONE
var _previous_p := 0.0
var _rewind_clip := ""

func ak47_profile(data, boost: float) -> Dictionary:
    var p := Profiles.ak()
    p.capacity = int(data.mag_size)
    p.fire_interval = 60.0 / maxf(1.0, float(data.rpm))
    p.auto = bool(data.auto_fire)
    p.view_fov = rad_to_deg(2.0 * atan(0.5 / 0.94))
    p.inspect = {"dur": 5.05}
    # All times, including the sound and inventory markers, scale together.
    var k := maxf(0.3, float(data.reload_time)) / (2.15 * boost)
    var markers := {"mag_release": 0.80 * k, "mag_hook": 1.38 * k, "mag_seat": 1.53 * k}
    p.reload_tac = {"dur": RELOAD * k, "markers": markers, "commit": "mag_hook"}
    var dry := markers.duplicate()
    dry.charge_handle = 2.18 * k
    p.reload_empty = {"dur": EMPTY * k, "markers": dry, "commit": "mag_hook"}
    p.reload_charge = {"dur": (EMPTY - CHARGE_START) * k, "markers": {
        "charge_handle": (2.18 - CHARGE_START) * k}}
    return p

func _ready() -> void:
    var scene := load(SCENE) as PackedScene
    if scene == null:
        failure = "AK scene missing"
        return
    arms = scene.instantiate()
    for cam in arms.find_children("*", "Camera3D", true, false):
        cam.free()
    add_child(arms)
    var players := arms.find_children("*", "AnimationPlayer", true, false)
    if players.size() != 1:
        failure = "AK requires one AnimationPlayer"
        return
    animation = players[0]
    animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    for key in CLIPS:
        if not animation.has_animation(key):
            failure = "Missing AK clip " + key
            return
    var nodes := {}
    for key in ["WPN_Body", "WPN_ChargeHandle", "WPN_Magazine", "WPN_PreviousMagazine",
            "WPN_Muzzle", "WPN_EjectionPort", "WPN_SightRear", "WPN_SightFront", "WPN_OpticSocket",
            "WPN_MagazineSeated", "Forearm_L", "Forearm_R", "Hand_L", "Thumb_L",
            "FX_Casing", "Round_Display", "Index_R", "Index_R_tip", "Index_R_distal", "WPN_Trigger"]:
        nodes[key] = arms.find_child(key, true, false)
        if nodes[key] == null:
            failure = "Missing AK node " + key
            return
    weapon = nodes.WPN_Body
    bolt = nodes.WPN_ChargeHandle
    magazine = nodes.WPN_Magazine
    _spare = nodes.WPN_PreviousMagazine
    _rounds = nodes.Round_Display
    _left = nodes.Forearm_L
    _right = nodes.Forearm_R
    _hand = nodes.Hand_L
    nodes.FX_Casing.hide() # Weapon already emits a single case from WPN_EjectionPort.
    for finger in _hand.find_children("Finger_L*", "Node3D", true, false):
        _digits.append(finger)
    if _digits.size() != 12:
        failure = "AK support hand requires four articulated fingers"
        return
    _digits.append_array([nodes.Thumb_L, nodes.Index_R, nodes.Index_R_tip, nodes.Index_R_distal, nodes.WPN_Trigger])
    _mount(nodes.WPN_OpticSocket)
    for mesh in arms.find_children("*", "VisualInstance3D", true, false):
        mesh.layers = 1 << 9
    _seek("AimIdle", 0)
    _aim = weapon.transform
    _aim_l = _hand.basis.inverse() * _left.basis
    _aim_r = weapon.basis.inverse() * _right.basis
    _seek("Idle", 0)
    _rest = weapon.transform
    reset_demo()

func _mount(socket: Node3D) -> void:
    var kit = load("res://scripts/weapons/gun_kit.gd")
    if flashlight:
        var light := Node3D.new()
        light.name = "AKLightMount"
        weapon.add_child(light)
        kit.build_flash_mount(light, "rifle")
        light.get_child(0).position = Vector3(0.023, -0.013, -0.418)
    if optic_kind == Data.OPTIC_IRON:
        return
    var center: Vector3
    if optic_kind == Data.OPTIC_SCOPE:
        optic = Node3D.new()
        optic.name = "AKScope"
        socket.add_child(optic)
        var cfg: Dictionary = kit.OPTICS.scope
        # Place the rear ring over the rear cover, clear of the tangent sight.
        var back := Vector3(0, cfg.tube_r + cfg.ring_r_add + 0.008, 0.098)
        _lens = kit.build_optic(true, optic, back + Vector3(0, 0, cfg.back_off))
        center = socket.position + back
    else:
        var result := Asset.set_optic(weapon, "sq02_thinframe")
        if result.node == null:
            failure = str(result.failures)
            return
        optic = result.node
        optic.set_process(false)
        optic.camera = camera
        var aperture: Node3D = optic.find_child("OPTIC_Aperture", true, false)
        center = weapon.to_local(aperture.global_position)
    _offset = Vector3(-center.x, 0.056 - center.y, 0.0)

func _seek(key: String, seconds: float) -> void:
    if clip != key:
        clip = key
        animation.play(clip, 0.0)
    clip_time = clampf(seconds, 0.0, animation.current_animation_length)
    animation.seek(clip_time, true)
    # Each take steps the old magazine down to epsilon only after it leaves
    # the frame. Read that key on both forward seeks and cancellation rewinds.
    _spare.visible = key in ["Reload", "ReloadEmpty"] and _spare.scale.x > 0.5
    _rounds.visible = key == "Reload" and _spare.visible
    _spare.scale = Vector3.ONE
    _rounds.scale = Vector3.ONE

func on_fire_event() -> void:
    _shot_age = 0.0

func reset_demo() -> void:
    _source.clear()
    rate = 0.0
    reload_t = 0.0
    _previous = A.NONE
    _shot_age = 1.0
    _rewind_clip = ""
    hand_action.clear()
    sample(0.0)

func sample(ads: float) -> void:
    sync_fps_snapshot({"ads": ads}, 0.0)

func cancel_ak_reload(committed: bool, speed: float) -> void:
    if not committed and reload_t > 0.0 and clip in ["Reload", "ReloadEmpty"]:
        _rewind_clip = clip
        rate = -speed
    else:
        _remember()
        rate = 0.0
        reload_t = 0.0

func _remember() -> void:
    _source = {"body": arms.transform * weapon.transform, "hand": arms.transform * _hand.transform,
        "left": _hand.basis.inverse() * _left.basis, "right": weapon.basis.inverse() * _right.basis,
        "mag": magazine.transform, "bolt": bolt.position}
    for digit in _digits:
        _source[digit] = digit.basis
    _mix_time = 0.0

func _recover(delta: float) -> void:
    if _source.is_empty():
        return
    _mix_time += delta
    var k := smoothstep(0.0, RETURN_TIME, _mix_time)
    var inv := arms.transform.affine_inverse()
    var left := (_source.left as Basis).slerp(_hand.basis.inverse() * _left.basis, k)
    var right := (_source.right as Basis).slerp(weapon.basis.inverse() * _right.basis, k)
    weapon.transform = inv * (_source.body as Transform3D).interpolate_with(arms.transform * weapon.transform, k)
    _hand.transform = inv * (_source.hand as Transform3D).interpolate_with(arms.transform * _hand.transform, k)
    _left.transform = Transform3D(_hand.basis * left, _hand.transform * LEFT_WRIST)
    _right.transform = Transform3D(weapon.basis * right, weapon.transform * RIGHT_WRIST)
    if not _spare.visible:
        magazine.transform = (_source.mag as Transform3D).interpolate_with(magazine.transform, k)
    if _shot_age > 0.10:
        bolt.position = (_source.bolt as Vector3).lerp(bolt.position, k)
    for digit in _digits:
        digit.basis = (_source[digit] as Basis).slerp(digit.basis, k)
    if k >= 1.0:
        _source.clear()

func sync_fps_snapshot(snap: Dictionary, delta: float) -> void:
    var a := int(snap.get("action", A.NONE))
    var p := float(snap.get("action_p", 0))
    var ads := clampf(float(snap.get("ads", 0)), 0, 1)
    amount = ads
    var reload_now := a in [A.RELOAD_TAC, A.RELOAD_EMPTY]
    var charge_only := bool(snap.get("charge_only", false)) and reload_now
    if a != _previous and _previous in [A.INSPECT, A.THROW, A.INTERACT] and _previous_p < 0.97:
        _remember()
    if rate < 0 and (reload_now or a in [A.FIRE, A.HOLSTER, A.INSPECT]):
        _remember()
        rate = 0.0
    arms.transform = Transform3D.IDENTITY
    _shot_age += maxf(0.0, delta)
    var align := 0.0
    if reload_now:
        rate = 1.0
        var end := EMPTY if a == A.RELOAD_EMPTY else RELOAD
        reload_t = lerpf(CHARGE_START if charge_only else 0.0, end, p)
        _seek("ReloadEmpty" if a == A.RELOAD_EMPTY else "Reload", reload_t)
        if charge_only and _previous != a:
            # A resume begins with a seated magazine and both hands at rest.
            _seek("Idle", 0)
            _remember()
            _seek("ReloadEmpty", reload_t)
        align = ads
    elif rate < 0:
        reload_t = maxf(0, reload_t + rate * delta)
        if reload_t > 0.0:
            _seek(_rewind_clip, reload_t)
        else:
            rate = 0.0
            _seek("Idle", 0)
    else:
        rate = 0.0
        reload_t = 0.0
        match a:
            A.DRAW: _seek("Draw", p * 0.40)
            A.HOLSTER: _seek("Holster", p * 0.25)
            A.INSPECT: _seek("Inspect", p * 5.05)
            A.THROW, A.INTERACT: _seek("Unbrace", p)
            _:
                if _shot_age < 0.25:
                    # Keep the authored bolt and trigger. The pose spring owns recoil.
                    var aimed := ads > 0.5
                    _seek("AimFire" if aimed else "Fire", _shot_age)
                    var base := _aim if aimed else _rest
                    var target := _rest.interpolate_with(_aim, smoothstep(0.0, 1.0, ads))
                    arms.transform = target * weapon.transform.affine_inverse()
                    arms.position.z += (weapon.position.z - base.origin.z) * 0.35
                elif ads >= 1.0:
                    _seek("AimIdle", 0)
                elif ads <= 0.0:
                    _seek("Idle", 0)
                else:
                    _seek("AimIn", ads * 0.20)
                align = ads
    if reload_now and align > 0:
        var weight := smoothstep(0.0, 1.0, align)
        arms.transform = Transform3D.IDENTITY.interpolate_with(_aim * _rest.affine_inverse(), weight)
        _left.basis = _left.basis.slerp(_hand.basis * _aim_l, weight)
        _right.basis = _right.basis.slerp(weapon.basis * _aim_r, weight)
    arms.position += _offset * smoothstep(0, 1, align)
    _recover(delta)
    # Godot can simplify independent position tracks during import. Constrain
    # the wrist to its palm even between keys and while interrupting an action.
    _left.position = _hand.transform * LEFT_WRIST
    _right.position = weapon.transform * RIGHT_WRIST
    update_optic()
    _previous = a
    _previous_p = p

func update_optic() -> void:
    if optic != null and not _lens.is_empty():
        _lens.mat.albedo_color.a = float(_lens.alpha) * amount
    elif optic != null and camera != null:
        optic.update_optic()
