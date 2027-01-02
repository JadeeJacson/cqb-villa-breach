extends SceneTree
## Production director / imported glTF. The fake weapon counts slot changes, shots and commits.
const Director = preload("res://scripts/fps/fps_director.gd")
const Fixtures = preload("res://tests/verify_fps_director.gd")
const Machine = preload("res://scripts/fps/core/fps_state_machine.gd")
const G17 = preload("res://scripts/fps/pistol/fps_g17_view.gd")
const Frame = preload("res://scripts/fps/core/fps_view_frame.gd")

class Data extends Fixtures.FakeData:
    var suppressed := false
    var flash_mounted := false
    var optic := 0

class PlayerFixture extends Fixtures.FakePlayer:
    var long_gun_clearance := 0.0

class GunFixture extends Fixtures.FakeWeapon:
    var fps_shot_fx := ""
    var reject := false
    var reload_time_scale := 1.0

    func try_fire(spread: float) -> bool:
        return false if reject else super.try_fire(spread)

var sounds: Array[String] = []
var checks := 0
var failed := 0
var world := Node3D.new()
var wm := Fixtures.FakeWm.new()
var gun := GunFixture.new()
var rig := Fixtures.FakeRig.new()
var player := PlayerFixture.new()
var director := Director.new()
var keys := {}
var view: G17

func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        if failed < 16:
            print("[G17] FAIL ", label)

func _initialize() -> void:
    call_deferred("run")

func run() -> void:
    root.add_child(world)
    world.add_child(wm)
    world.add_child(player)
    world.add_child(rig)
    wm.add_child(gun)
    gun.data = Data.new()
    gun.data.id = "p17"
    gun.data.model_kind = "pistol"
    gun.data.view_family = "pistol"
    gun.data.mag_size = 17
    gun.data.auto_fire = false
    gun.data.rpm = 420
    gun.ammo_in_mag = 17
    gun.mags.assign([17,17])
    wm.weapons.append(gun)
    wm.add_child(director)
    director.input_source = func(action: String) -> bool: return keys.get(action, false)
    director.sfx = func(key: String, _db: float, _pitch: float): sounds.append(key)
    wm.director = director
    check(director.setup(wm, player, rig), "P17 as the first managed slot")
    director.on_weapon_changed()
    view = director.view as G17
    check(view != null and view.failure.is_empty(), "production P17 routes to the G17 rig")
    if view != null and view.failure.is_empty():
        test_asset()
        test_retiming()
        test_inputs()
        for sd in [false, true]:
            test_loadouts(sd)
            test_variant(sd)
            gun.data.mag_size = 26 if sd else 17
            test_aimed_empty(sd)
            test_reacquire_held_ads(sd)
            test_partial_aim_reload(sd)
            test_inspection_workspace(sd)
            test_short_check_depth(sd)
            for hz in [30,60,120]:
                test_reload(hz, false)
                test_reload(hz, true)
        # The inspected prop length and the muzzle length are independent.
        # Exercise both mismatched loadouts, not only the two showcase variants.
        for sd in [false,true]:
            gun.data.suppressed = sd
            gun.data.mag_size = 17 if sd else 26
            test_inspection_workspace(sd)
            test_short_check_depth(sd)
        gun.data.mag_size = 17
        test_interrupts()
        test_feedback()
        test_audio_bank()
    world.free()
    print("[G17] checks=%d failed=%d" % [checks, failed])
    quit(1 if failed else 0)

func advance(count: int, hz: int = 60) -> void:
    for i in count:
        gun._fire_cd = maxf(0, gun._fire_cd - 1.0/hz)
        director.tick(1.0/hz)

func fresh(rounds: int) -> void:
    keys.clear()
    sounds.clear()
    gun._fire_cd = 0.0
    gun.ammo_in_mag = rounds
    gun.mags.assign([gun.data.mag_size, gun.data.mag_size])
    director.on_weapon_changed()
    advance(32)

func test_asset() -> void:
    check(view.clip == "Draw", "enter samples the low pose on the first frame")
    advance(36)
    check(view.clip == "Idle" and rig.vm_cam.fov == Frame.VM_FOV, "hip posture and VM camera")
    check(view.find_children("*", "Camera3D", true, false).is_empty(), "no extra camera")
    check(view.animation.get_animation_list().size() == 39, "all authored clips survive import")
    check(not view.find_child("FX_Casing", true, false).is_visible_in_tree(), "no duplicate casing")
    check(gun._port == view.weapon.find_child("WPN_EjectionPort",true,false), "eject from animated slide")
    check(director._bolt == null, "one slide writer")
    for m in view.arms.find_children("*", "MeshInstance3D", true, false):
        check(m.layers == 1 << 9, "view layer " + str(m.name))
    var grip := view.weapon.find_child("WPN_Grip_R",true,false) as Node3D
    var pt := view.to_local(grip.global_position)
    var k := -2 * pt.z * tan(deg_to_rad(rig.vm_cam.fov * 0.5))
    var uv := Vector2(0.5 + pt.x * 9.0 / (16.0 * k), 0.5 - pt.y / k)
    check(Frame.GRIP_BOX.has_point(uv), "75 degree hip framing " + str(uv))
    for optic in ["none","sq01_frameless","sq02_thinframe"]:
        check(view.set_optic(optic), "fit " + optic)
        view.sample(1.0)
        var lens: Vector3 = view._rear.global_position if optic == "none" else view.optic.to_global(view.optic.lens_center)
        var center := view.to_local(lens)
        check(Vector2(center.x,center.y).length() < 0.00001 and absf(center.z + view.Profile.EYE_RELIEF_M)<0.00001, "ADS alignment " + optic)
    check(not view.set_optic("unknown") and view.optic_id=="sq02_thinframe", "reject optic without removing previous sight")
    view.set_optic("none")
    view.sample(0.0)

func test_retiming() -> void:
    for empty in [false, true]:
        var timing: Dictionary = view._times["reload_empty" if empty else "reload_tac"]
        var markers: Dictionary = timing.markers
        var knots := [0.0, markers.mag_release, markers.mag_stow, markers.mag_draw, markers.mag_seat]
        var samples := [0.0, 0.315, 0.68, 0.78, 1.264]
        if empty:
            knots.append(markers.slide_release)
            samples.append(1.54)
        knots.append(timing.dur)
        samples.append(2.0)
        for i in knots.size():
            var t := float(knots[i])
            var at := view._reload_time(t, empty)
            check(absf(at - float(samples[i])) < 0.000001, "retime preserves authored contact " + str(t))
            if i > 0 and i < knots.size() - 1:
                var h := 0.0001
                var before := (at - view._reload_time(t - h, empty)) / h
                var after := (view._reload_time(t + h, empty) - at) / h
                check(absf(before - after) < 0.015, "contact velocity continuous " + str(t))
        var previous := 0.0
        for i in range(1, 601):
            var at := view._reload_time(float(timing.dur) * i / 600.0, empty)
            check(at >= previous and at <= 2.000001, "retime is monotone and in range")
            previous = at

func local_pose() -> Array[Transform3D]:
    return [view.arms.transform * view.weapon.transform,
        view.arms.transform * view._support.transform,
        view.arms.transform * view.weapon.transform * view.magazine.transform]

func test_partial_aim_reload(sd: bool) -> void:
    for empty in [false, true]:
        fresh(0 if empty else 7)
        keys.aim = true
        advance(4, 120)
        check(view.amount > 0.0 and view.amount < 1.0, "reload fixture is partially aimed")
        var before := local_pose()
        check(director.sm.request(&"reload"), "partial ADS reload accepted")
        keys.aim = false
        advance(1, 120)
        var after := local_pose()
        for i in before.size():
            check(before[i].origin.distance_to(after[i].origin) < 0.001,
                "reload start preserves visible position")
            check(before[i].basis.get_rotation_quaternion().angle_to(after[i].basis.get_rotation_quaternion()) < 0.005,
                "reload start preserves visible orientation")
        advance(275, 120)
        check(view.fire_ready() and gun.ammo_in_mag == gun.data.mag_size,
            "partial ADS reload returns ready " + str(sd))

func test_inspection_workspace(sd: bool) -> void:
    fresh(7)
    inspect(false)
    var previous := local_pose()
    var max_step := 0.0
    var max_angle := 0.0
    var min_depth := previous[0].origin.z
    var max_depth := min_depth
    var depth_step := 0.0
    var grip_origin := Transform3D.IDENTITY
    var upper_contact := Transform3D.IDENTITY
    var max_grip_drift := 0.0
    var max_grip_angle := 0.0
    var max_upper_drift := 0.0
    var max_upper_angle := 0.0
    var initial_digits: Array[Quaternion] = []
    var held_digits: Array[Quaternion] = []
    for digit in view._digits:
        initial_digits.append(digit.basis.get_rotation_quaternion())
    var finger_motion := 0.0
    var held_digit_motion := 0.0
    for i in range(1, 553):
        advance(1, 120)
        var now := local_pose()
        for j in now.size():
            max_step = maxf(max_step, now[j].origin.distance_to(previous[j].origin))
            max_angle = maxf(max_angle, now[j].basis.get_rotation_quaternion().angle_to(previous[j].basis.get_rotation_quaternion()))
        check(view.contact_error.L < 0.001 and view.contact_error.R < 0.001,
            "inspection framing preserves cuffs")
        min_depth = minf(min_depth, now[0].origin.z)
        max_depth = maxf(max_depth, now[0].origin.z)
        depth_step = maxf(depth_step, absf(now[0].origin.z - previous[0].origin.z))
        for j in view._digits.size():
            finger_motion = maxf(finger_motion, initial_digits[j].angle_to(view._digits[j].basis.get_rotation_quaternion()))
        if i >= 138 and i <= 195: # sustained display, not the grip transition
            var held := view._support.transform.affine_inverse() * view.weapon.transform * view.magazine.transform
            if i == 138:
                grip_origin = held
                for digit in view._digits:
                    held_digits.append(digit.basis.get_rotation_quaternion())
            for j in held_digits.size():
                held_digit_motion = maxf(held_digit_motion, held_digits[j].angle_to(view._digits[j].basis.get_rotation_quaternion()))
            max_grip_drift = maxf(max_grip_drift, held.origin.distance_to(grip_origin.origin))
            max_grip_angle = maxf(max_grip_angle, held.basis.get_rotation_quaternion().angle_to(grip_origin.basis.get_rotation_quaternion()))
        if i == 156:
            var hand_z := (view.arms.transform * view._support.transform).origin.z
            var gun_z := (view.arms.transform * view.weapon.transform).origin.z
            check(hand_z / gun_z > 0.60, "display hand is not exaggerated by perspective")
        if i >= 376 and i <= 444: # settled upper contact until the release marker
            var contact := (view.weapon.transform * view.slide.transform).affine_inverse() * view._support.transform
            if i == 376:
                upper_contact = contact
            max_upper_drift = maxf(max_upper_drift, contact.origin.distance_to(upper_contact.origin))
            max_upper_angle = maxf(max_upper_angle, contact.basis.get_rotation_quaternion().angle_to(upper_contact.basis.get_rotation_quaternion()))
        if i >= 268:
            check(view.magazine.transform.origin.distance_to(view.seated_transform.origin) < 0.001,
                "magazine stays seated after display")
        previous = now
    check(finger_motion > deg_to_rad(15.0) and held_digit_motion < 0.005,
        "free fingers articulate; held fingers retain the grip")
    check(max_grip_drift < 0.001 and max_grip_angle < 0.005,
        "new display track preserves magazine-to-palm grip")
    check(max_upper_drift < 0.001 and max_upper_angle < 0.005,
        "new upper inspection track preserves hand-to-slide contact")
    print("[G17-CONTACT] sd=%s extended=%s grip_drift_mm=%.3f grip_angle_deg=%.3f upper_drift_mm=%.3f upper_angle_deg=%.3f" %
        [sd,view.extended,max_grip_drift*1000.0,rad_to_deg(max_grip_angle),max_upper_drift*1000.0,rad_to_deg(max_upper_angle)])
    check(max_step < 0.055 and max_angle < deg_to_rad(15.0), "inspection no pose discontinuity")
    check(max_depth - min_depth < 0.135 and depth_step < 0.008,
        "inspection has a stable working depth, no exaggerated push/pull")
    check(gun.ammo_in_mag == 7 and view.fire_ready(), "inspection remains cosmetic")
    print("[G17-MOTION] inspect sd=%s extended=%s max_step_mm=%.2f max_step_deg=%.2f depth_span_cm=%.2f depth_step_mm=%.2f" %
        [sd, view.extended, max_step * 1000.0, rad_to_deg(max_angle), (max_depth - min_depth) * 100.0, depth_step * 1000.0])

func test_short_check_depth(sd: bool) -> void:
    for locked in [false, true]:
        fresh(0 if locked else 7)
        var previous := local_pose()[0].origin.z
        var lower := previous
        var upper := previous
        var step := 0.0
        inspect(not locked)
        for i in range(240):
            advance(1, 120)
            var z := local_pose()[0].origin.z
            lower = minf(lower, z)
            upper = maxf(upper, z)
            step = maxf(step, absf(z - previous))
            previous = z
        check(upper - lower < 0.135 and step < 0.012, "short or locked check has stable depth")
        check(gun.ammo_in_mag == (0 if locked else 7) and view.components.locked == locked,
            "short check retains inventory and lock")
        print("[G17-MOTION] short check sd=%s extended=%s locked=%s depth_span_cm=%.2f step_mm=%.2f" %
            [sd, view.extended, locked, (upper - lower) * 100.0, step * 1000.0])

func inspect(quick: bool) -> void:
    var event := InputEventKey.new()
    event.keycode = KEY_I
    event.pressed = true
    event.alt_pressed = quick
    check(director.handle_input(event), "inspect input consumed")

func test_inputs() -> void:
    if not InputMap.has_action("inspect_weapon"):
        InputMap.add_action("inspect_weapon")
        var binding := InputEventKey.new()
        binding.keycode = KEY_I
        InputMap.action_add_event("inspect_weapon", binding)
    fresh(12)
    var commits := gun.finishes
    inspect(false)
    advance(84)
    check(view.clip=="Inspect" and view.magazine.position.distance_to(view.seated_transform.origin)>0.10, "magazine in hand")
    advance(108)
    check(view.slide.position.z > 0.01, "press check is shown")
    advance(100)
    check(gun.ammo_in_mag==12 and gun.finishes==commits and not view.components.locked, "inspection does not commit or lock")
    check(sounds == ["p17_latch","p17_seat","p17_pull","p17_return"], "inspection sounds follow magazine and slide")
    sounds.clear()
    inspect(true)
    advance(50)
    check(view.clip=="ChamberCheck" and view.slide.position.z>0.03, "quick chamber check")
    var open := view.slide.position.z
    keys.aim=true
    advance(1)
    check(is_equal_approx(view.slide.position.z, open), "no snap when cancelling an open chamber check")
    advance(2)
    check(view.slide.position.z > 0 and view.slide.position.z < open, "slide springs back between frames")
    advance(15)
    check(sounds == ["p17_pull","p17_return"], "open check closes once on interruption")
    check(view.clip=="AimIdle" and view.slide.position.is_zero_approx(), "ADS interrupts check")
    keys.fire=true
    advance(2)
    check(view.clip=="AimFire" and gun.ammo_in_mag==11, "confirmed ADS shot")
    advance(36)
    check(gun.ammo_in_mag==11, "semi-auto does not repeat")
    keys.clear()
    advance(20)
    var manager = load("res://scripts/weapons/weapon_manager.gd").new()
    manager.director=director
    manager.rifle_director=director
    manager.notify_interact()
    advance(12)
    check(director.sm.action==Machine.Action.INTERACT, "interaction notification reaches P17")
    check(view._support.position.distance_to(view.weapon.position)>0.11,"support hand reaches forward")
    manager.free()
    advance(24)
    check(director.on_melee(), "melee accepted")
    advance(8)
    check(director.sm.action==Machine.Action.MELEE and not director.pipe.xf.is_equal_approx(Transform3D.IDENTITY),"melee uses shared pose")
    advance(30)
    check(gun.ammo_in_mag==11, "interaction and melee retain ammunition")

func test_loadouts(sd: bool) -> void:
    for mag in ["std", "extended", "quick"]:
        for sight in [G17.WeaponSpecs.OPTIC_DOT, G17.WeaponSpecs.OPTIC_SCOPE]:
            var flash: bool = mag == "quick"
            var spec := G17.WeaponSpecs.make("p17")
            G17.WeaponSpecs.apply_loadout(spec,sd,sight,flash,mag)
            gun.data.mag_size = spec.mag_size
            gun.data.suppressed = spec.suppressed
            gun.data.flash_mounted = spec.flash_mounted
            gun.data.optic = spec.optic
            fresh(4)
            var long_mag: bool = mag == "extended"
            check(view._long.visible == long_mag and view._flush.visible != long_mag, "mag follows loadout")
            check(view._can.visible == sd and director.fx.suppressed == sd, "suppressor independent of magazine")
            check((view._light_mount != null and view._light_mount.visible) == flash, "weapon light mount")
            var zoom: bool = sight == G17.WeaponSpecs.OPTIC_SCOPE
            check(view.optic_id == ("scope" if zoom else "sq02_thinframe"), "optic follows loadout")
            check((view._scope != null and view._scope.visible) == zoom and (view.optic != null) != zoom, "one optic")
            view.sample(1.0)
            var lens: Vector3 = view._scope_lens.lens.global_position if zoom else view.optic.to_global(view.optic.lens_center)
            var center: Vector3 = view.to_local(lens)
            check(center.distance_to(Vector3(0,0,-view.Profile.EYE_RELIEF_M)) < 0.00001, "loadout centered in ADS")
            check(director.sm.request(&"reload"), "loadout reload")
            advance(60)
            check(view.clip == ("SD_Reload" if long_mag else "Reload"), "hand follows selected magazine")
            advance(60)
            check(gun.ammo_in_mag == spec.mag_size and view.fire_ready(), "preserve loadout capacity")
    gun.data.mag_size = 17
    gun.data.optic = 0
    gun.data.flash_mounted = false

func test_variant(sd: bool) -> void:
    gun.data.suppressed=sd
    fresh(1)
    var prefix := "SD_" if sd else ""
    check(view.clip==prefix+"Idle","variant idle")
    check(gun.fps_shot_fx == ("p17_sd" if sd else "p17_fire"), "sound follows suppressor")
    check(view._can.visible==sd and not view._long.visible and view._flush.visible,"standard magazine independent of suppressor")
    check(director.suppressor==null and director.fx.suppressed==sd,"no second suppressor")
    var exit_point: Vector3 = view._tip.global_position if sd else view._muzzle.global_position
    check(exit_point.distance_to(gun._muzzle.global_position)<0.00001 and director.fx.global_position.distance_to(exit_point)<0.00001,"both effects at actual tip")
    keys.fire=true
    advance(3)
    check(view.clip==prefix+"Last" and view.components.locked and gun.ammo_in_mag==0,"last shot")
    keys.fire=false
    advance(28)
    check(view.clip==prefix+"Locked" and view.slide.position.z>0.031 and not view._round.visible,"empty lock holds")
    inspect(false)
    advance(56)
    check(view.clip==prefix+"CheckLocked" and not view._round.visible and view.components.locked,"empty inspection")
    advance(75)
    check(sounds == ["p17_glove","p17_glove"], "empty check never pretends to release the slide")
    var shots:=gun.shots
    keys.fire=true
    advance(3)
    check(gun.shots==shots and director.sm.action==Machine.Action.RELOAD_EMPTY,"empty press requests reload without firing")
    keys.clear()
    advance(140)
    check(view.fire_ready() and gun.ammo_in_mag==17,"dry-fire reload ends ready")

func test_aimed_empty(sd: bool) -> void:
    fresh(1)
    var prefix := "SD_" if sd else ""
    keys.aim = true
    advance(12)
    keys.fire = true
    advance(3)
    check(view.clip == prefix + "AimLast" and view.components.locked, "aimed last round")
    keys.fire = false
    advance(27)
    check(view.clip == prefix + "AimLocked", "still aiming while empty")
    check(director.sm.request(&"reload"), "reload from aiming")
    keys.aim = false
    advance(15)
    check(view.clip == prefix + "AimReloadEmpty" and view.components.locked, "lower from aimed pose while locked")
    var max_step := 0.0
    var max_angle := 0.0
    var previous := local_pose()
    var min_depth := previous[0].origin.z
    var max_depth := min_depth
    var depth_step := 0.0
    # Sample the common phase and transition to the hip ending at 120Hz.
    for j in range(244):
        advance(1, 120)
        var now := local_pose()
        for i in now.size():
            max_step = maxf(max_step, now[i].origin.distance_to(previous[i].origin))
            max_angle = maxf(max_angle, now[i].basis.get_rotation_quaternion().angle_to(previous[i].basis.get_rotation_quaternion()))
        check(view.contact_error.L < 0.001 and view.contact_error.R < 0.001, "aimed reload contact continuity")
        min_depth = minf(min_depth, now[0].origin.z)
        max_depth = maxf(max_depth, now[0].origin.z)
        depth_step = maxf(depth_step, absf(now[0].origin.z - previous[0].origin.z))
        previous = now
    check(max_step < 0.055 and max_angle < deg_to_rad(15.0), "aimed reload no pose discontinuity")
    check(max_depth - min_depth < 0.135 and depth_step < 0.012, "aimed reload stable working depth")
    print("[G17-MOTION] aimed reload sd=%s max_step_mm=%.2f max_step_deg=%.2f depth_span_cm=%.2f depth_step_mm=%.2f" %
        [sd, max_step * 1000.0, rad_to_deg(max_angle), (max_depth - min_depth) * 100.0, depth_step * 1000.0])
    check(view.fire_ready() and gun.ammo_in_mag == gun.data.mag_size, "aimed reload restores capacity")

func test_reacquire_held_ads(sd: bool) -> void:
    fresh(0)
    keys.aim = true
    advance(20)
    var prefix := "SD_" if sd else ""
    check(view.clip == prefix + "AimLocked", "empty held ADS starts locked")
    check(director.sm.request(&"reload"), "held ADS reload")
    # Do not release the aim input: the FSM owns lowering while reloading,
    # and should reacquire only when the action is finished.
    advance(75)
    check(view.amount < 0.001 and view.components.locked, "reload blocks ADS before completion")
    advance(78)
    check(view.clip == prefix + "AimIdle" and view.fire_ready(), "held ADS reacquires after reload")
    var actual: Vector3 = view.to_local(view._rear.global_position) if view.optic_id == "none" else view.to_local(view.optic.to_global(view.optic.lens_center))
    check(actual.distance_to(Vector3(0, 0, -view.Profile.EYE_RELIEF_M)) < 0.00001,
        "reacquired sight is precisely centered")
    check(gun.ammo_in_mag == gun.data.mag_size, "held ADS reload preserves inventory")

func test_reload(hz: int, empty: bool) -> void:
    fresh(0 if empty else 7)
    var commits := gun.finishes
    check(director.sm.request(&"reload"), "start reload")
    var peak := 0.0
    var lower := local_pose()[0].origin.z
    var upper := lower
    for j in range(1, ceili(hz*2.3)):
        advance(1,hz)
        var seconds := float(j)/hz
        var mag_pos := view.magazine.position
        var z := local_pose()[0].origin.z
        lower = minf(lower, z)
        upper = maxf(upper, z)
        peak=maxf(peak,mag_pos.distance_to(view.seated_transform.origin))
        check(gun.finishes==commits+int(seconds>=1.40), "one seat at 1.40 " + str(hz))
        # The 120 Hz machine rounds 1.76 s to tick 211 (1.75833 s).
        check(view.components.locked==(empty and seconds<211.0/120.0), "release only when committed "+str(hz))
        check(view.contact_error.L<0.001 and view.contact_error.R<0.001,"wrist continuity %s %s %s at %s %s" % [hz, empty, view.clip, view.clip_time, view.contact_error])
        var left_angle := view._left.global_basis.z.angle_to(view._support.global_basis.z)
        var right_angle := view._right.global_basis.z.angle_to(view.weapon.global_basis.z)
        check(maxf(left_angle, right_angle) < deg_to_rad(30.0), "no inverted wrist during reload")
        check(view.weapon.transform.is_finite() and view._support.transform.is_finite(),"valid sample")
    var expected := ["p17_latch","p17_glove","p17_seat"]
    if empty:
        expected.append("p17_return")
    check(sounds == expected, "one cue per contact at " + str(hz))
    check(upper - lower < 0.135, "reload has stable working depth at " + str(hz))
    check(peak>0.12 and view.magazine.transform.is_equal_approx(view.seated_transform), "extracted and returned")
    check(view.fire_ready() and gun.ammo_in_mag==gun.data.mag_size,"reload ends ready")

func test_interrupts() -> void:
    fresh(0)
    director.sm.request(&"reload")
    advance(90)
    check(view.needs_release and view.components.locked and not view.fire_ready(),"committed but locked")
    sounds.clear()
    director.set_dead(true)
    director.set_dead(false)
    director.on_weapon_changed()
    advance(6)
    check(view.components.locked and not view.fire_ready(),"re-entry cannot skip release")
    advance(12)
    check(view.components.locked and sounds.is_empty(), "do not play recovery while drawing")
    advance(42)
    check(sounds == ["p17_return"], "interrupted empty reload recovers exactly once")
    check(view.fire_ready() and not view.components.locked,"interrupt visibly recovers")
    fresh(9)
    inspect(true)
    advance(6)
    keys.aim = true
    advance(135)
    check(sounds.is_empty(), "early cancel never plays future chamber cues")
    fresh(9)
    inspect(false)
    advance(80)
    var before := view.to_local(view._left.global_position)
    keys.aim=true
    advance(1)
    check(view.to_local(view._left.global_position).distance_to(before)<0.05,"inspection interrupt starts at previous cuff")
    advance(20)
    check(view.magazine.transform.is_equal_approx(view.seated_transform) and gun.ammo_in_mag==9,"no ghost magazine after cancel")

func test_feedback() -> void:
    var near := []
    var kicks := []
    for sd in [false, true]:
        gun.data.suppressed = sd
        fresh(4)
        var fx = director.fx
        check(fx.compact, "P17 uses compact presentation")
        fx.reset()
        var shots: int = fx.shots
        keys.fire = true
        advance(1, 30)
        keys.clear()
        check(fx.shots == shots + 1 and gun.ammo_in_mag == 3, "single report per confirmed shot")
        check(fx.is_flashing() != sd and fx._light.visible != sd, "first frame flash / suppression")
        check(fx.active_puffs() == 1, "one wisp on each shot")
        var puff: Dictionary = fx._puffs[posmod(fx._puff_i - 1, fx._puffs.size())]
        var node := puff.n as MeshInstance3D
        check(node.top_level and node.global_position.distance_to(gun._muzzle.global_position) < 0.060, "smoke spawns near the current tip")
        var size: float = node.material_override.get_shader_parameter("billboard_scale")
        check(size > 0.018 and size < 0.065, "initial smoke size survives billboarding")
        if not sd:
            var width: float = fx._star_mat.get_shader_parameter("billboard_scale")
            check(width > 0.35 and width < 0.70, "compact flash")
        kicks.append(director.pipe._kr.x)
        var start := node.global_position
        view.position.x += 0.12
        check(node.global_position.is_equal_approx(start), "smoke detached from weapon")
        view.position.x -= 0.12
        advance(5)
        check(node.global_position.y > start.y and not fx.is_flashing(), "smoke rises after light decays")
        advance(32)
        check(fx.active_puffs() == 0 and not node.visible, "puff expires")
        player.long_gun_clearance = 1.0
        advance(18)
        near.append(director.pipe.parts.spring_pos.z)
        keys.aim = true
        advance(20)
        check(absf(director.pipe.parts.spring_pos.z) < 0.0001, "wall retract never offsets ADS")
        player.long_gun_clearance = 0.0
        keys.clear()
        advance(30)
    check(near[0] > 0.022 and near[0] < near[1] and near[1] < 0.054, "longer version tucks further at a wall")
    check(kicks[0] > kicks[1] and kicks[1] > 0.1, "distinct visual impulses")
    fresh(4)
    var before: int = director.fx.shots
    gun.reject = true
    keys.fire = true
    advance(1, 15)
    check(gun.ammo_in_mag == 4 and director.fx.shots == before and director.pipe._kr.is_zero_approx(), "rejected shot cannot kick or flash")
    gun.reject = false
    fresh(0)
    gun.reload_time_scale = 0.5
    check(director.sm.request(&"reload"), "fast reload")
    advance(5, 10)
    check(sounds == ["p17_latch","p17_glove"], "fast reload markers survive skipped frames")
    advance(7, 10)
    check(sounds == ["p17_latch","p17_glove","p17_seat","p17_return"], "fast reload no missing or repeated cues")
    gun.reload_time_scale = 1.0

func test_audio_bank() -> void:
    var bank = root.get_node("AudioManager")
    for cue in G17.Profile.G17_AUDIO.values():
        check(bank.has_key(cue[0]), "contact sample " + cue[0])
    for key in ["p17_fire", "p17_sd"]:
        for suffix in ["", "_last"]:
            var name_key: String = key + suffix
            check(bank.has_key(name_key) and bank.has_key(name_key + "_far"), "both distance variants " + name_key)
            var sample: AudioStreamWAV = bank.stream_for(name_key, 0.0)
            var data := sample.data
            var peak := 0
            for i in range(0, data.size(), 2):
                peak = maxi(peak, absi(data.decode_s16(i)))
            check(peak > 1000 and peak < 32767, "audible sample without clipping")
        check(bank.stream_for(key, 0.0).data != bank.stream_for(key + "_last", 0.0).data, "no forward slide impact on the last shot")
