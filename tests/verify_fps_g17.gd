extends SceneTree
## Production director / imported GLB. The fake weapon counts slot changes, shots and commits.
const Director = preload("res://scripts/fps/fps_director.gd")
const Fixtures = preload("res://tests/verify_fps_director.gd")
const Machine = preload("res://scripts/fps/core/fps_state_machine.gd")
const G17 = preload("res://scripts/fps/pistol/fps_g17_view.gd")
const Frame = preload("res://scripts/fps/core/fps_view_frame.gd")

class Data extends Fixtures.FakeData:
    var suppressed := false
    var flash_mounted := false
    var optic := 0

var checks := 0
var failed := 0
var world := Node3D.new()
var wm := Fixtures.FakeWm.new()
var gun := Fixtures.FakeWeapon.new()
var rig := Fixtures.FakeRig.new()
var player := Fixtures.FakePlayer.new()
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
    wm.director = director
    check(director.setup(wm, player, rig), "P17 as the first managed slot")
    director.on_weapon_changed()
    view = director.view as G17
    check(view != null and view.failure.is_empty(), "production P17 routes to the G17 rig")
    if view != null and view.failure.is_empty():
        test_asset()
        test_inputs()
        for sd in [false, true]:
            test_loadouts(sd)
            test_variant(sd)
            gun.data.mag_size = 26 if sd else 17
            test_aimed_empty(sd)
            for hz in [30,60,120]:
                test_reload(hz, false)
                test_reload(hz, true)
        gun.data.mag_size = 17
        test_interrupts()
    world.free()
    print("[G17] checks=%d failed=%d" % [checks, failed])
    quit(1 if failed else 0)

func advance(count: int, hz: int = 60) -> void:
    for i in count:
        gun._fire_cd = maxf(0, gun._fire_cd - 1.0/hz)
        director.tick(1.0/hz)

func fresh(rounds: int) -> void:
    keys.clear()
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
    inspect(true)
    advance(50)
    check(view.clip=="ChamberCheck" and view.slide.position.z>0.03, "quick chamber check")
    keys.aim=true
    advance(18)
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
    advance(122)
    check(view.fire_ready() and gun.ammo_in_mag == gun.data.mag_size, "aimed reload restores capacity")

func test_reload(hz: int, empty: bool) -> void:
    fresh(0 if empty else 7)
    var commits := gun.finishes
    check(director.sm.request(&"reload"), "start reload")
    var peak := 0.0
    for j in range(1, ceili(hz*2.3)):
        advance(1,hz)
        var seconds := float(j)/hz
        var mag_pos := view.magazine.position
        peak=maxf(peak,mag_pos.distance_to(view.seated_transform.origin))
        check(gun.finishes==commits+int(seconds>=1.40), "one seat at 1.40 " + str(hz))
        # The 120 Hz machine rounds 1.76 s to tick 211 (1.75833 s).
        check(view.components.locked==(empty and seconds<211.0/120.0), "release only when committed "+str(hz))
        check(view.contact_error.L<0.001 and view.contact_error.R<0.001,"wrist continuity %s %s %s at %s %s" % [hz, empty, view.clip, view.clip_time, view.contact_error])
        var left_angle := view._left.global_basis.z.angle_to(view._support.global_basis.z)
        var right_angle := view._right.global_basis.z.angle_to(view.weapon.global_basis.z)
        check(maxf(left_angle, right_angle) < deg_to_rad(30.0), "no inverted wrist during reload")
        check(view.weapon.transform.is_finite() and view._support.transform.is_finite(),"valid sample")
    check(peak>0.12 and view.magazine.transform.is_equal_approx(view.seated_transform), "extracted and returned")
    check(view.fire_ready() and gun.ammo_in_mag==gun.data.mag_size,"reload ends ready")

func test_interrupts() -> void:
    fresh(0)
    director.sm.request(&"reload")
    advance(90)
    check(view.needs_release and view.components.locked and not view.fire_ready(),"committed but locked")
    director.set_dead(true)
    director.set_dead(false)
    director.on_weapon_changed()
    advance(6)
    check(view.components.locked and not view.fire_ready(),"re-entry cannot skip release")
    advance(54)
    check(view.fire_ready() and not view.components.locked,"interrupt visibly recovers")
    fresh(9)
    inspect(false)
    advance(80)
    var before := view.to_local(view._left.global_position)
    keys.aim=true
    advance(1)
    check(view.to_local(view._left.global_position).distance_to(before)<0.05,"inspection interrupt starts at previous cuff")
    advance(20)
    check(view.magazine.transform.is_equal_approx(view.seated_transform) and gun.ammo_in_mag==9,"no ghost magazine after cancel")
