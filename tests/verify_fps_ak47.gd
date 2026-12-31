extends SceneTree
## Exercise the imported production view and live director. Gameplay writes are
## counted by the weapon fixture so duplicated markers cannot pass unnoticed.
const Fixtures = preload("res://tests/verify_fps_director.gd")
const Director = preload("res://scripts/fps/fps_director.gd")
const AK = preload("res://scripts/fps/ak/fps_ak47_view.gd")
const Spec = preload("res://scripts/weapons/weapon_data.gd")
const A = preload("res://scripts/fps/core/fps_state_machine.gd").Action

class Data extends Fixtures.FakeData:
    var suppressed := false
    var flash_mounted := false
    var optic := Spec.OPTIC_IRON

var scene := Node3D.new()
var rig := Fixtures.FakeRig.new()
var player := Fixtures.FakePlayer.new()
var wm := Fixtures.FakeWm.new()
var gun := Fixtures.FakeWeapon.new()
var director := Director.new()
var view: AK
var keys := {}
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        if failures <= 12:
            print("[AK47] FAIL ", label)

func _initialize() -> void:
    call_deferred("run")

func run() -> void:
    root.add_child(scene)
    scene.add_child(rig)
    scene.add_child(player)
    scene.add_child(wm)
    wm.add_child(gun)
    gun.data = Data.new()
    gun.data.rpm = 780.0
    wm.weapons.append(gun)
    wm.add_child(director)
    wm.director = director
    director.input_source = func(key: String) -> bool: return keys.get(key, false)
    check(director.setup(wm, player, rig), "assemble director")
    view = director.view as AK
    check(view != null and view.failure.is_empty(), "AK uses the classic model")
    if view != null and view.failure.is_empty():
        director.on_weapon_changed()
        director.set_gdq(false)
        check(view.clip == "Draw", "first frame draw")
        advance(35)
        test_asset()
        test_controls()
        for hz in [30, 60, 120]:
            test_reload(hz, false)
            test_reload(hz, true)
        test_interrupts()
        test_sights()
    scene.free()
    print("[AK47] checks=%d failed=%d" % [checks, failures])
    quit(1 if failures else 0)

func advance(frames: int, hz: int = 60) -> void:
    for i in frames:
        gun._fire_cd = maxf(0.0, gun._fire_cd - 1.0 / hz)
        director.tick(1.0 / hz)

func wrists() -> void:
    check(view._left.position.distance_to(view._hand.transform * AK.LEFT_WRIST) < 0.00001, "left wrist attached")
    check(view._right.position.distance_to(view.weapon.transform * AK.RIGHT_WRIST) < 0.00001, "right wrist attached")
    check(view._left.basis.is_finite() and view._right.basis.is_finite(), "no invalid rotation")

func test_asset() -> void:
    check(view.clip == "Idle" and absf(rig.vm_cam.fov - 56.01835) < 0.001, "hip camera")
    check(view.find_children("*", "Camera3D", true, false).is_empty(), "no second camera")
    check(view.animation.get_animation_list().size() == 12, "all action tracks")
    check(gun._port == view.weapon.find_child("WPN_EjectionPort", true, false), "authored port")
    check(gun._muzzle.get_parent() == view.weapon.find_child("WPN_Muzzle", true, false), "muzzle rebased")
    check(not view.find_child("FX_Casing", true, false).visible and director._bolt == null, "single case and bolt writers")
    for mesh in view.arms.find_children("*", "MeshInstance3D", true, false):
        check(mesh.layers == 1 << 9, "first-person visibility")
    for key in AK.CLIPS:
        var take := view.animation.get_animation(key)
        check(take.length > 0.0, key)
    var sight := view.weapon.find_child("WPN_SightFront", true, false) as Node3D
    var v := view.to_local(sight.global_position)
    var uv := Vector2(0.5 - 0.94 * v.x * 9 / (16 * v.z), 0.5 + 0.94 * v.y / v.z)
    check(uv.distance_to(Vector2(0.55, 0.62)) < 0.025, "hip silhouette " + str(uv))
    view.sample(1.0)
    for key in ["WPN_SightFront", "WPN_SightRear"]:
        v = view.to_local(view.weapon.find_child(key, true, false).global_position)
        check(Vector2(v.x, v.y).length() < 0.00002 and v.z < -0.12, key + " centered")
    view.sample(0.0)

func test_controls() -> void:
    # Running as --script bypasses the production input bootstrap.
    if not InputMap.has_action("inspect_weapon"):
        InputMap.add_action("inspect_weapon")
        var binding := InputEventKey.new()
        binding.keycode = KEY_I
        InputMap.action_add_event("inspect_weapon", binding)
    var key := InputEventKey.new()
    key.keycode = KEY_I
    key.physical_keycode = KEY_I
    key.pressed = true
    check(director.handle_input(key), "inspect key consumed")
    var first := 0.0
    var second := 0.0
    for i in 310:
        advance(1)
        wrists()
        if i == 62: first = view.weapon.basis.y.x
        if i == 202: second = view.weapon.basis.y.x
    check(first > 0.50 and second < -0.50, "inspect shows both sides")
    check(view.clip == "Idle", "inspect settles")
    director.handle_input(key)
    advance(64)
    keys.aim = true
    for i in 18:
        var prev := view.weapon.transform
        advance(1)
        wrists()
        check(view.weapon.position.distance_to(prev.origin) < 0.08, "interrupted inspect blends to ADS")
    check(view.clip == "AimIdle" and wm.ads_amount > 0.99, "ADS after interrupt")
    var before := gun.ammo_in_mag
    var flashes: int = director.fx.shots
    keys.fire = true
    advance(2)
    check(view.clip == "AimFire" and view.bolt.position.z > 0.02, "bolt travel on a confirmed shot")
    keys.clear()
    advance(25)
    check(gun.ammo_in_mag == before - 1 and director.fx.shots == flashes + 1, "one shot and one visual event")
    check(view.clip == "Idle" and absf(view.bolt.position.z) < 0.0001, "bolt settles")
    gun.data.suppressed = true
    director._apply_suppressor()
    check(director.suppressor.visible and absf(gun._muzzle.position.z + 0.16) < 0.0001, "suppressed muzzle")
    gun.data.suppressed = false
    director._apply_suppressor()
    check(not director.suppressor.visible and gun._muzzle.position.is_zero_approx(), "normal muzzle")

func test_reload(hz: int, dry: bool) -> void:
    gun.ammo_in_mag = 0 if dry else 7
    gun.mags.assign([30, 30])
    var total := gun.ammo_in_mag + gun.reserve_rounds()
    var commits := gun.finishes
    var peak := 0.0
    var handoff := false
    check(director.sm.request("reload"), "reload requested")
    for i in 3 * hz:
        advance(1, hz)
        wrists()
        peak = maxf(peak, view.bolt.position.z)
        if view.clip_time > 0.8 and view.clip_time < 1.0 and view.clip.begins_with("Reload"):
            handoff = true
            check(view._spare.is_visible_in_tree(), "old and new magazines visible")
            check(view._rounds.visible != dry, "old rounds match reload kind")
            check(view.magazine.global_position.distance_to(view._spare.global_position) > 0.025, "magazines separate")
            check(gun.finishes == commits, "no ammunition awarded on release")
    check(handoff and gun.finishes == commits + 1, "exactly one hook commit at %d Hz" % hz)
    check(gun.ammo_in_mag == 30 and gun.ammo_in_mag + gun.reserve_rounds() == total, "inventory conserved")
    check(view.clip == "Idle" and not view._spare.visible, "replacement seated")
    check((peak > 0.05) == dry, "only empty reload cycles the handle")
    check(not gun.get_meta("ak47_needs_charge", false), "charge marker completed")

func test_interrupts() -> void:
    gun.ammo_in_mag = 2
    gun.mags.assign([30, 30])
    var commits := gun.finishes
    director.sm.request("reload")
    advance(58)
    director.on_melee()
    check(view.rate < 0, "early cancel starts rewind")
    advance(55)
    check(gun.finishes == commits and not view._spare.visible and view.clip == "Idle", "rewind without commit")
    gun.ammo_in_mag = 0
    director.sm.request("reload")
    advance(100)
    director.on_melee()
    advance(36)
    check(gun.finishes == commits + 1 and gun.get_meta("ak47_needs_charge", false), "late cancel retains installed magazine")
    check(director.sm.request("reload"), "can finish charge")
    advance(6)
    check(director.sm.snapshot().charge_only and not view._spare.visible, "resume without another handoff")
    advance(90)
    check(gun.finishes == commits + 1 and not gun.get_meta("ak47_needs_charge", false), "charge cannot commit twice")
    gun.set_meta("ak47_needs_charge", true)
    director.set_dead(true)
    director.set_dead(false)
    advance(36)
    check(not gun.has_meta("ak47_needs_charge") and view.clip == "Idle", "fresh life discards old action")

func test_sights() -> void:
    for kind in [Spec.OPTIC_DOT, Spec.OPTIC_SCOPE]:
        var item := AK.new()
        item.optic_kind = kind
        item.flashlight = true
        item.camera = rig.vm_cam
        rig.holder.add_child(item)
        check(item.failure.is_empty() and item.optic != null, "optional optic")
        if item.failure.is_empty() and item.optic != null:
            item.sample(1)
            var lens := item.optic.find_child("OPTIC_Aperture" if kind == Spec.OPTIC_DOT else "optic_lens", true, false) as Node3D
            check(lens != null, "lens present")
            if lens != null:
                var center := item.to_local(lens.global_position)
                check(Vector2(center.x, center.y).length() < 0.00002, "optional optic centered")
            check(item.weapon.find_child("AKLightMount", true, false) != null, "light installed")
        item.free()
