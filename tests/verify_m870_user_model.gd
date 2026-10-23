extends Node3D
## Actual imported model + production Weapon. No synthetic engine pass claims.
const Geometry := preload("res://tests/support/m870_geometry.gd")
const Adapter := preload("res://scripts/weapons/m870_model.gd")
var checks := 0
var failed := 0
var ejections := 0

class QuietPlayer extends Player:
    func _ready() -> void:
        set_process(false)
        set_physics_process(false)
        set_process_unhandled_input(false)

class CountingWeapon extends Weapon:
    var fired_pellets := 0
    func _fire_bullet(_from: Vector3, _dir: Vector3, _muzzle_pos: Vector3) -> bool:
        fired_pellets += 1
        return false

func check(value: bool, label: String) -> void:
    checks += 1
    if not value: failed += 1
    print("  OK   " if value else "[FAIL] ", label)

func _ready() -> void:
    _run.call_deferred()

func _run() -> void:
    seed(20261023)
    var model := Adapter.new()
    add_child(model)
    check(model.build(), "imported producer GLB builds")
    if not model.failure.is_empty():
        print("[FAIL] ", model.failure)
        _finish()
        return
    check(model.transform.is_equal_approx(Transform3D.IDENTITY), "semantic root is identity")
    check(model.body.transform.is_equal_approx(Transform3D.IDENTITY), "WPN_Body is identity")
    check((model.source.basis * Vector3.RIGHT).is_equal_approx(Vector3.FORWARD), "+X source muzzle maps to Godot -Z")
    check(model.source.scale.is_equal_approx(Vector3.ONE), "meter scale retained")
    for label in Adapter.REQUIRED:
        var point := model.anchor(label)
        check(point != null and point.get_parent() == model.body, "semantic parent " + label)
    check(model.anchor("WPN_Magazine") == null, "no fake detachable magazine")
    var barrel := model.source.find_child("M870_BAR_Barrel", true, false) as MeshInstance3D
    var aabb := barrel.get_aabb()
    var mouth := barrel.to_global(Vector3(aabb.end.x, 0, 0))
    check(mouth.distance_to(model.anchor("WPN_Muzzle").global_position) < 0.0001, "effect muzzle matches actual barrel mouth within 0.1mm")
    check(model.anchor("WPN_EjectionPort").position.x > 0.0, "ejection port is on right")
    check(model.anchor("WPN_SightRear").position.distance_to(model.anchor("WPN_SightFront").position) > 0.5, "nondegenerate mechanical sight line")
    var meshes := model.source.find_children("*", "MeshInstance3D", true, false)
    check(meshes.size() == 45, "all 45 producer mesh parts retained")
    var hidden_shells := 0
    for mesh in meshes:
        if String(mesh.name).begins_with("M870_AMMO_") and not mesh.visible:
            hidden_shells += 1
        check((mesh as MeshInstance3D).mesh.get_surface_count() > 0, "nonempty mesh " + String(mesh.name))
    check(hidden_shells == 4, "four demo shell meshes not floating on carried gun")
    var cap := model.source.find_child("M870_BAR_MagazineCap", true, false) as Node3D
    var trigger := model.source.find_child("M870_TRG_Trigger", true, false) as Node3D
    check(absf(cap.position.x - 0.466) < 0.00001, "source cap-off rest repaired")
    check(trigger.basis.is_equal_approx(Basis.IDENTITY), "source pulled-trigger rest repaired")
    var animations := model.source.find_children("*", "AnimationPlayer", true, false)
    check(animations.size() == 1 and not animations[0].active and animations[0].get_animation_list().size() >= 5, "source animations preserved but cannot fight adapter")
    var rest: Array[Vector3] = []
    for name in Adapter.MOVING:
        rest.append((model.source.find_child(name, true, false) as Node3D).position)
    model.eject_requested.connect(func(): ejections += 1)
    model.begin_cycle()
    model.tick(0.04)
    check(absf(trigger.rotation.z + 0.38) < 0.0001, "visible trigger pull")
    model.tick(0.29)
    check(ejections == 0, "no instantaneous/pre-rear spent shell")
    model.tick(0.01)
    check(ejections == 1, "one spent shell at rear stop")
    for i in Adapter.MOVING.size():
        var part := model.source.find_child(Adapter.MOVING[i], true, false) as Node3D
        check(absf(rest[i].x - part.position.x - 0.055) < 0.0001, "55mm pump and ring travel " + Adapter.MOVING[i])
    model.tick(1.0)
    model.tick(1.0)
    check(ejections == 1, "no duplicate spent shell after cycle")
    for i in Adapter.MOVING.size():
        check((model.source.find_child(Adapter.MOVING[i], true, false) as Node3D).position.is_equal_approx(rest[i]), "moving part returns to rest " + Adapter.MOVING[i])
    check(trigger.basis.is_equal_approx(Basis.IDENTITY), "trigger releases after cycle")
    model.begin_cycle()
    model.tick(2.0)
    check(ejections == 2, "low-FPS crossing still emits exactly once")
    model.begin_cycle()
    model.reset_motion()
    model.tick(2.0)
    check(ejections == 2, "cancel/reset clears pending visual event")
    model.begin_cycle(false)
    model.tick(2.0)
    check(ejections == 2, "dry/manual visual cycle produces no spent shell")
    check(model.install_dot(), "shared sq02 attachment installs")
    var optic_ref := model.optic
    check(model.install_dot() and model.optic == optic_ref, "no duplicate optic installation")
    check(model.optic.transform.is_equal_approx(Transform3D.IDENTITY), "shared optic mounts at identity")
    check(model.optic.get_parent() == model.anchor("WPN_OpticSocket"), "optic uses actual rail socket")
    check(Geometry.optical_window_clear(model), "actual optical window accepts center and rejects outside")
    var eye_line: Vector3 = model.optic.find_child("OPTIC_Aperture", true, false).global_position
    check(not Geometry.source_blocks_optical_axis(model, eye_line), "actual source triangles do not block optical axis")
    var original_barrel := barrel.position
    barrel.position.y += eye_line.y
    check(not Geometry.source_blocks_optical_axis(model, eye_line), "open barrel bore is not falsely treated as solid AABB")
    barrel.position = original_barrel
    var blocker := MeshInstance3D.new()
    blocker.mesh = BoxMesh.new()
    blocker.mesh.size = Vector3(0.02, 0.02, 0.02)
    model.source.add_child(blocker)
    blocker.position = Vector3(0.3, eye_line.y, 0)
    check(Geometry.source_blocks_optical_axis(model, eye_line), "counterexample solid mesh across sight line detected")
    blocker.free()
    var rogue := MeshInstance3D.new()
    rogue.name = "UnregisteredPart"
    rogue.mesh = BoxMesh.new()
    model.source.add_child(rogue)
    check(not Geometry.registered_mesh(model, rogue), "counterexample unknown source mesh rejected")
    rogue.free()
    check(Geometry.muzzle_gap(model, model.anchor("WPN_Muzzle")) < 0.0001, "triangle asset muzzle witness agrees")
    var original_tip: Vector3 = model.anchor("WPN_Muzzle").position
    model.anchor("WPN_Muzzle").position.z += 0.1
    check(Geometry.muzzle_gap(model, model.anchor("WPN_Muzzle")) > 0.09, "counterexample 100mm fake muzzle detected")
    model.anchor("WPN_Muzzle").position = original_tip
    # Pure negative contract cases must be rejected without engine errors/fallback.
    for mode in ["missing", "version", "anchor"]:
        var invalid := Adapter.new()
        add_child(invalid)
        var path: String = "user://m870-negative-" + String(mode)
        DirAccess.make_dir_recursive_absolute(path)
        var contract := model.contract.duplicate(true)
        if mode == "version": contract["interface_version"] = "wrong"
        if mode == "anchor": contract["anchors"].erase("WPN_Muzzle")
        if mode != "missing":
            var f := FileAccess.open(path.path_join("interface.json"), FileAccess.WRITE)
            f.store_string(JSON.stringify(contract))
            f.close()
        check(not invalid.build(path) and not invalid.failure.is_empty(), "reject invalid " + mode + " without placeholder")
        invalid.queue_free()
    # Production Weapon constructs the model, reads actual optical/effect anchors,
    # and retains the existing Weapon settlement rules (including legacy reload).
    var actor := QuietPlayer.new()
    add_child(actor)
    var cam := Camera3D.new()
    actor.add_child(cam)
    actor.cam = cam
    cam.make_current()
    Effects.level_root = self
    for optic_kind in [WeaponData.OPTIC_DOT, WeaponData.OPTIC_SCOPE]:
        var w := CountingWeapon.new()
        add_child(w)
        var d := WeaponData.make_shotgun()
        d.optic = optic_kind
        w.setup(actor, cam, d, null)
        check(w._m870 != null and w._m870.failure.is_empty(), "production Weapon model path optic=%d" % optic_kind)
        check(w._muzzle == w._m870.anchor("WPN_Muzzle") and w._port == w._m870.anchor("WPN_EjectionPort"), "production effects use model nodes optic=%d" % optic_kind)
        var aiming_point: Node3D = w._m870.optic.find_child("OPTIC_Aperture", true, false) if optic_kind == 0 else w._m870.anchor("WPN_LegacyScopeCenter")
        check(w._sight.global_position.distance_to(aiming_point.global_position) < 0.00001, "ADS derives from selected optic optic=%d" % optic_kind)
        if optic_kind == 0:
            check(w._m870.optic.camera == cam, "red dot uses actual selected camera")
        else:
            var tube := w._model.get_node("optic_tube") as MeshInstance3D
            check(tube.material_override.cull_mode == BaseMaterial3D.CULL_DISABLED, "legacy scope inner tube is visible in ADS")
            var mount: MeshInstance3D = w._m870.scope_mount
            check(mount != null and absf(mount.position.y - mount.mesh.size.y * 0.5 - 0.019) < 0.0001,
                "scope mount contacts actual rail")
            check(absf(mount.position.y + mount.mesh.size.y * 0.5 - (w._sight.position.y - tube.mesh.top_radius)) < 0.0001,
                "scope mount contacts actual tube underside")
        for mesh in w._m870.find_children("*", "MeshInstance3D", true, false):
            check(mesh.layers == ViewModelRig.VM_LAYER, "adopted VM layer " + String(mesh.name))
        check(w.ammo_in_mag == 6 and w.reserve_rounds() == 24, "existing six + twenty-four loadout")
        var total := w.ammo_in_mag + w.reserve_rounds()
        check(w.try_fire(0.0), "production shot succeeds")
        check(w.fired_pellets == 8 and w.ammo_in_mag == 5, "eight pellets consume one round")
        check(not w.try_fire(0.0) and w.ammo_in_mag == 5, "fire cooldown unchanged")
        for i in 60: w.update(1.0 / 60.0, 0.0, true)
        check(w.can_fire(), "post-pump original 68rpm timing permits next shot")
        check(absf(w._m870.source.find_child("M870_FRM_PumpForend", true, false).position.x - 0.453) < 0.0001, "Weapon.update advances and restores pump")
        w.start_reload()
        check(w.is_reloading and not w.can_fire(), "legacy reload still gates firing")
        for i in 180: w.update(1.0 / 60.0, 0.0, true)
        check(not w.is_reloading and w.ammo_in_mag == 6, "existing reload completion")
        check(w.ammo_in_mag + w.reserve_rounds() == total - 1, "reload conserves total ammunition")
        check(absf(w._m870.source.find_child("M870_BAR_MagazineCap", true, false).position.x - 0.466) < 0.0001, "gameplay reload never unscrews magazine cap")
        for i in 90: w.update(1.0 / 60.0, 1.0, true)
        check(absf(w._sight.global_position.x) < 0.0001 and absf(w._sight.global_position.y) < 0.0001, "ADS optic centered by actual profile")
        var closest_depth := 100.0
        w.visible = true
        for mesh in w._m870.find_children("*", "MeshInstance3D", true, false):
            if not mesh.is_visible_in_tree(): continue
            var bounds: AABB = mesh.get_aabb()
            for corner in 8:
                var local := bounds.position + Vector3(bounds.size.x if corner & 1 else 0.0,
                    bounds.size.y if corner & 2 else 0.0, bounds.size.z if corner & 4 else 0.0)
                var depth: float = -cam.to_local(mesh.to_global(local)).z
                closest_depth = minf(closest_depth, depth)
        check(closest_depth > 0.01 + 0.05, "full-size stock clears 10mm near plane plus 50mm recoil")
        var before_reset := w.ammo_in_mag + w.reserve_rounds()
        w._m870.begin_cycle()
        w._m870.tick(0.2)
        w.visible = false
        check(not w._m870._pending_eject and absf(w._m870.source.find_child("M870_FRM_PumpForend", true, false).position.x - 0.453) < 0.0001,
            "production switch visibility cancels pending pump and spent shell")
        w.visible = true
        w._m870.begin_cycle()
        w._m870.tick(0.2)
        EventBus.player_died.emit()
        check(not w._m870._pending_eject and absf(w._m870.source.find_child("M870_FRM_PumpForend", true, false).position.x - 0.453) < 0.0001,
            "production death event restores rigid-part rest")
        check(w.ammo_in_mag + w.reserve_rounds() == before_reset, "cosmetic cancellation never changes ammunition")
        w.queue_free()
    model.queue_free()
    actor.queue_free()
    await get_tree().process_frame
    _finish()

func _finish() -> void:
    print("[M870-USER] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(failed)
