extends Node3D
## Production Player/Weapon/manager/directors/views, manually stepped with isolated saves.
const A = preload("res://scripts/fps/core/fps_state_machine.gd").Action
const STEP := 1.0 / 120.0
class PolicyPlayer:
    extends Player
    var aim_allowed := true
    var ids: Array = ["ak", "m870", "p17"]
    func aim_requested() -> bool:
        return aim_allowed and Input.is_action_pressed("aim")
    func loadout_gun_id(slot: int) -> String:
        return String(ids[slot])

var actor: PolicyPlayer
var wm: WeaponManager
var checks := 0
var failed := 0

func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("[FPS-POLICY] FAIL ", label)

func _ready() -> void:
    _run.call_deferred()

func _freeze(node: Node) -> void:
    node.set_process(false)
    node.set_physics_process(false)
    node.set_process_unhandled_input(false)
    for child in node.get_children():
        _freeze(child)

func advance(seconds: float, dt := STEP) -> void:
    var left := seconds
    while left > 0.000001:
        var frame := minf(dt, left)
        wm._process(frame)
        left -= frame

func idle() -> bool:
    var d = wm.director
    return d.sm.phase == "idle" if d == wm.m870_director else d.sm.action == A.NONE

func reset_slot(index: int) -> void:
    Input.action_release("aim")
    actor.aim_allowed = true
    wm._commit_switch(index)
    wm.director.set_dead(true)
    wm.director.set_dead(false)
    advance(1.5)

func _reload(scale: float, empty: bool, dt := STEP, change_mid_action := false) -> Dictionary:
    reset_slot(wm.current_index)
    var d = wm.director
    var w := wm.current()
    w.reload_time_scale = scale
    w.ammo_in_mag = 0 if empty else mini(2, w.data.mag_size - 1)
    w.mags.assign([w.data.mag_size])
    var before := w.ammo_in_mag
    var total := before + w.reserve_rounds()
    check(d.sm.request("reload"), "%s reload accepted" % w.data.id)
    var time := 0.0
    var commit := -1.0
    var changes := 0
    var previous := before
    var pose: Array = []
    # Sample at one quarter of the authored clip, in wall time.
    var duration := 0.36 + 0.62 * (6 - before) + 0.36 + (0.70 if empty else 0.0) if d == wm.m870_director else float(d._profile["reload_empty" if empty else "reload_tac"].dur)
    # Common canonical tick boundary: comparing adjacent frames can cross a fast
    # magazine carry/wrist turn and is not a same-pose comparison.
    var capture_at := ceilf(duration * 0.25 / (8.0 * STEP)) * 8.0 * STEP * scale
    while time < 12.0 and not idle():
        advance(dt, dt)
        time += dt
        if change_mid_action and time >= 0.1:
            w.reload_time_scale = 1.0
        if pose.is_empty() and time + 0.000001 >= capture_at:
            pose = _pose(d)
        if w.ammo_in_mag != previous:
            changes += 1
            if commit < 0.0: commit = time
            previous = w.ammo_in_mag
    check(idle(), "%s reload finishes within budget" % w.data.id)
    check(not w.is_reloading and w.ammo_in_mag + w.reserve_rounds() == total, "%s ammo conserved and reload unlocked" % w.data.id)
    check(w.ammo_in_mag == w.data.mag_size, "%s actual full magazine/tube" % w.data.id)
    advance(0.3)
    check(w.ammo_in_mag == previous, "%s no repeated late commit" % w.data.id)
    return {"commit": commit, "duration": time, "changes": changes, "pose": pose, "authored": duration}

func _pose(d) -> Array:
    var result: Array = [d.view.weapon.transform]
    if "magazine" in d.view and d.view.magazine != null:
        result.append(d.view.magazine.transform)
    if "skeleton" in d.view and d.view.skeleton != null:
        var sk: Skeleton3D = d.view.skeleton
        for bone in ["wrist.L", "wrist.R"]:
            result.append(sk.get_bone_global_pose(sk.find_bone(bone)))
    return result

func compare_timing(base: Dictionary, fast: Dictionary, label: String, scale := 0.5) -> void:
    check(absf(base.duration - base.authored) < 0.07, label + " 1.0 authored duration")
    check(absf(fast.duration - base.duration * scale) < 0.035, label + " scaled actual action duration")
    check(base.commit > 0.0 and absf(fast.commit - base.commit * scale) < 0.025, label + " scaled actual ammo commit time")
    check(base.changes == fast.changes, label + " same commit count")
    var equal: bool = base.pose.size() == fast.pose.size() and not base.pose.is_empty()
    for i in mini(base.pose.size(), fast.pose.size()):
        var x: Transform3D = base.pose[i]
        var y: Transform3D = fast.pose[i]
        var position_error := x.origin.distance_to(y.origin)
        var angle_error := x.basis.get_rotation_quaternion().angle_to(y.basis.get_rotation_quaternion())
        if position_error >= 0.02 or angle_error >= 0.12:
            print("[FPS-POLICY] POSE_DIFF ", label, " part=", i, " position=", position_error, " angle=", angle_error)
        equal = equal and position_error < 0.02 and angle_error < 0.12
    check(equal, label + " gun/magazine/wrist timeline at matched progress")
    print("[FPS-POLICY] TIMING ", label, " baseline=", base.duration, "/", base.commit, " fast=", fast.duration, "/", fast.commit)

func _aim(index: int) -> void:
    reset_slot(index)
    wm.ads_speed_scale = 1.0
    Input.action_press("aim")
    advance(0.05)
    var normal := wm.ads_amount
    actor.aim_allowed = false
    advance(0.4)
    check(wm.ads_amount < 0.001 and wm.vm.ads_t < 0.001, "held aim policy closes slot %d" % index)
    wm.ads_speed_scale = 2.0
    actor.aim_allowed = true
    advance(0.05)
    check(normal > 0.0 and absf(wm.ads_amount - 2.0 * normal) < 0.001, "ADS double speed slot %d" % index)
    Input.action_release("aim")
    advance(0.4)
    wm.ads_speed_scale = 1.0

func _cancel_reload(index: int, committed: bool, commit_time: float) -> void:
    reset_slot(index)
    var w := wm.current()
    w.reload_time_scale = 0.5
    w.ammo_in_mag = 0
    w.mags.assign([w.data.mag_size])
    var total := w.reserve_rounds()
    check(wm.director.sm.request("reload"), "%s cancel fixture reload" % w.data.id)
    advance(commit_time + STEP if committed else maxf(STEP, commit_time - 3.0 * STEP))
    var rounds := w.ammo_in_mag
    check((rounds > 0) == committed, "%s correct side of commit before cancel" % w.data.id)
    wm._switch_to(2 if index != 2 else 0)
    advance(1.5)
    check(w.ammo_in_mag == rounds and w.ammo_in_mag + w.reserve_rounds() == total, "%s cancel preserves committed inventory only" % w.data.id)
    check(not w.is_reloading, "%s off-slot reload unlocked" % w.data.id)
    reset_slot(index)
    check(w.ammo_in_mag == rounds, "%s re-entry cannot duplicate reload" % w.data.id)

func _switch(from: int, to: int, scale: float) -> Dictionary:
    wm.swap_time_scale = 1.0
    reset_slot(from)
    wm.swap_time_scale = scale
    var d = wm.director
    var duration: float = 0.25 if d == wm.m870_director else d._profile.holster.dur
    wm._switch_to(to)
    var time := 0.0
    var commit := -1.0
    var pose: Array = []
    while time < 3.0:
        advance(STEP)
        time += STEP
        if pose.is_empty() and time + 0.000001 >= duration * scale * 0.5:
            pose = [d.view.transform]
        if wm.current_index == to and commit < 0.0:
            commit = time
        if commit >= 0.0 and idle(): break
    check(commit > 0.0 and idle(), "switch %d->%d completes" % [from, to])
    wm.swap_time_scale = 1.0
    return {"duration": time, "commit": commit, "pose": pose}

func _switch_matrix() -> void:
    for pair in [[0, 1], [1, 2], [2, 0], [1, 3], [3, 1], [2, 3], [3, 0]]:
        var base := _switch(pair[0], pair[1], 1.0)
        var fast := _switch(pair[0], pair[1], 0.5)
        var label := "swap %s" % str(pair)
        check(absf(fast.commit - base.commit * 0.5) <= STEP, label + " holster commit scaled")
        check(absf(fast.duration - base.duration * 0.5) <= 2.0 * STEP, label + " draw completion scaled")
        var b: Transform3D = base.pose[0]
        var f: Transform3D = fast.pose[0]
        check(b.origin.distance_to(f.origin) < 0.025 and b.basis.get_rotation_quaternion().angle_to(f.basis.get_rotation_quaternion()) < 0.12, label + " visible holster pose scaled")
        print("[FPS-POLICY] SWAP ", label, " baseline=", base.duration, "/", base.commit, " fast=", fast.duration, "/", fast.commit)
    reset_slot(3)
    Input.action_press("aim")
    advance(0.4)
    check(wm.ads_amount < 0.001, "knife still disallows ADS")
    Input.action_release("aim")

func _legacy() -> void:
    reset_slot(0)
    var rifle = wm.rifle_director
    var shotgun = wm.m870_director
    rifle.set_dead(true)
    if shotgun != null: shotgun.set_dead(true)
    wm.rifle_director = null
    wm.m870_director = null
    wm.director = null
    Input.action_press("aim")
    actor.aim_allowed = false
    advance(0.3)
    check(wm.ads_amount < 0.001, "legacy held aim obeys Player policy")
    actor.aim_allowed = true
    wm.ads_speed_scale = 2.0
    advance(0.05)
    check(absf(wm.ads_amount - 0.7) < 0.001, "legacy ADS speed remains single multiplier")
    Input.action_release("aim")
    wm.ads_speed_scale = 1.0
    var samples: Array = []
    for scale in [1.0, 0.5]:
        wm._commit_switch(0)
        wm._cancel_swap_tween()
        wm.swap_time_scale = scale
        wm._switch_to(2)
        var time := 0.0
        while wm.current_index != 2 and time < 0.4:
            if wm._swap_tween != null: wm._swap_tween.custom_step(0.01)
            wm._process(0.01)
            time += 0.01
        var committed := time
        check(wm.current_index == 2, "legacy switch commits")
        var rise := 0.0
        wm._swap_tween.pause()
        while rise < 0.4:
            rise += 0.005
            if not wm._swap_tween.custom_step(0.005): break
        check(wm.current().position.distance_to(wm.current().data.hip_pos) < 0.0001, "legacy rise ends on authored pose")
        samples.append(Vector2(committed, rise))
    check(absf(samples[1].x - samples[0].x * 0.5) < 0.015, "legacy actual commit scales")
    check(absf(samples[1].y - samples[0].y * 0.5) < 0.01, "legacy actual rise tween scales")
    wm.swap_time_scale = 1.0
    wm.rifle_director = rifle
    wm.m870_director = shotgun
    rifle.set_dead(false)
    if shotgun != null: shotgun.set_dead(false)
    wm._select_director()

func _rebuild(ids: Array) -> void:
    check(wm.rebuild_loadout(ids), "production hot rebuild " + str(ids))
    _freeze(actor)
    await get_tree().process_frame
    advance(1.5)

func _hot_actions() -> void:
    reset_slot(0)
    var baseline := _reload(1.0, false)
    for phase in ["reload", "switch", "legacy_switch"]:
        reset_slot(0)
        wm.current().ammo_in_mag = 2
        wm.current().reload_time_scale = 0.5
        var old_view = wm.rifle_director.view
        var old_weapon := wm.current()
        var children := wm.vm.holder.get_child_count()
        if phase == "reload":
            wm.director.sm.request("reload")
        elif phase == "switch":
            wm._switch_to(1)
        else:
            wm.director = null
            wm._switch_to(1)
        advance(0.05)
        await _rebuild(["ak", "m870", "p17"])
        check(not is_instance_valid(old_view) and not is_instance_valid(old_weapon), phase + " old view/weapon released")
        check(wm.vm.holder.get_child_count() == children, phase + " no orphan view accumulation")
        check(wm.current_index == 0 and wm._swap_target == -1 and idle(), phase + " old switch cannot commit into new loadout")
        check(wm.current().ammo_in_mag == wm.current().data.mag_size and not wm.current().is_reloading, phase + " no old reload into new inventory")
        actor.aim_allowed = false
        Input.action_press("aim")
        advance(0.3)
        check(wm.ads_amount < 0.001, phase + " new director retains aim policy")
        Input.action_release("aim")
        check(wm.current().reload_time_scale == 0.5, phase + " replacement inherits reload policy")
        compare_timing(baseline, _reload(wm.current().reload_time_scale, false), phase + " actual reload after hot rebuild")
    reset_slot(1)
    var old_m870_view = wm.m870_director.view
    wm.current().ammo_in_mag = 0
    wm.current().mags.assign([2])
    wm.director.sm.request("reload")
    advance(0.4)
    await _rebuild(["ak", "m870", "p17"])
    check(not is_instance_valid(old_m870_view) and wm.current().ammo_in_mag == 6, "hot tube reload frees old hands without shell transfer")

func _death_and_rewind(index: int) -> void:
    for cut in [0.1, 1.0]:
        reset_slot(index)
        var d = wm.director
        var w := wm.current()
        w.ammo_in_mag = 0
        w.mags.assign([w.data.mag_size])
        w.reload_time_scale = 0.5
        d.sm.request("reload")
        advance(cut)
        var rounds := w.ammo_in_mag
        d.set_dead(true)
        d.tick(3.0)
        check(w.ammo_in_mag == rounds and not w.is_reloading and not d.view.visible, "death cancels scaled reload without late commit slot %d" % index)
        d.set_dead(false)
        advance(1.5)
        check(idle() and w.ammo_in_mag == rounds, "revive recovers scaled reload slot %d" % index)
    if index == 0:
        reset_slot(0)
        var d = wm.director
        wm.current().ammo_in_mag = 2
        wm.current().mags.assign([wm.current().data.mag_size])
        wm.current().reload_time_scale = 0.5
        check(d.sm.request("reload"), "AK rewind fixture starts with reserve")
        advance(0.2)
        var t: float = d.view.reload_t
        d.on_melee()
        check(d.view.rate < 0.0, "AK pre-commit cancel visibly rewinds")
        advance(0.05)
        check(d.view.reload_t < t and wm.current().ammo_in_mag == 2, "scaled rewind runs without commit")
        advance(0.8)
        check(d.view.rate == 0.0 and d.view.request_failures.is_empty(), "scaled rewind returns magazine cleanly")

func _fire_cadence(index: int) -> void:
    var counts: Array = []
    var times: Array = []
    for scale in [1.0, 0.5]:
        reset_slot(index)
        var w := wm.current()
        w.reload_time_scale = scale
        w.ammo_in_mag = w.data.mag_size
        wm.swap_time_scale = scale
        var pistol := w.data.id == "p17"
        var flashes: int = wm.director.fx.shots if pistol else 0
        Input.action_press("fire")
        advance(0.6)
        Input.action_release("fire")
        counts.append(w.data.mag_size - w.ammo_in_mag)
        if pistol:
            check(counts.back() == 1 and wm.director.fx.shots == flashes + 1, "one semi-auto shot and one muzzle event")
            if wm.director.fx.compact:
                check(w.fps_shot_fx == ("p17_sd" if w.data.suppressed else "p17_fire"), "managed P17 uses its own sound")
        var t := 0.6
        while not idle() and t < 2.0:
            advance(STEP)
            t += STEP
        times.append(t)
    check(counts[0] > 0 and counts[0] == counts[1], "perks do not accelerate actual shots slot %d" % index)
    check(absf(times[0] - times[1]) < STEP, "perks do not accelerate firing/pump recovery slot %d" % index)
    wm.swap_time_scale = 1.0

func _recover_charge() -> void:
    var d = wm.director
    var w := wm.current()
    var key: String = d._charge_key()
    check(bool(w.get_meta(key, false)), "%s cancelled empty reload retains charge requirement" % w.data.id)
    var rounds := w.ammo_in_mag
    var reserve := w.reserve_rounds()
    check(d.sm.request("reload"), "%s charge-only recovery accepted" % w.data.id)
    var t := 0.0
    while not idle() and t < 2.0:
        advance(STEP)
        t += STEP
    check(idle() and not bool(w.get_meta(key, false)), "%s actual charge marker clears chamber latch" % w.data.id)
    check(w.ammo_in_mag == rounds and w.reserve_rounds() == reserve, "%s charge-only recovery transfers no second magazine" % w.data.id)
    check(absf(t - float(d._profile.reload_charge.dur) * 0.5) < 2.0 * STEP, "%s charge-only action duration scaled" % w.data.id)

func _run() -> void:
    seed(20261117)
    OS.set_environment("CQB_M870_FPS", "1")
    GameState.fps_feel = 0
    Effects.level_root = self
    actor = PolicyPlayer.new()
    add_child(actor)
    wm = actor.weapon_mgr
    _freeze(actor)
    check(wm.rifle_director != null and wm.m870_director != null, "both production directors attached")
    if wm.rifle_director == null or wm.m870_director == null:
        _finish()
        return
    for index in [0, 1, 2]:
        _aim(index)
        for empty in [false, true]:
            var base := _reload(1.0, empty)
            var fast := _reload(0.5, empty)
            compare_timing(base, fast, "%s empty=%s" % [wm.current().data.id, empty])
            if empty:
                _cancel_reload(index, false, fast.commit)
                _cancel_reload(index, true, fast.commit)
                compare_timing(base, _reload(0.5, true, STEP, true), "%s latched rate" % wm.current().data.id)
    for index in [0, 1, 2]:
        _death_and_rewind(index)
    for index in [0, 1, 2]:
        _fire_cadence(index)
        reset_slot(index)
        var base := _reload(1.0, false)
        compare_timing(base, _reload(0.75, false, 1.0 / 60.0), "fractional clock 60Hz slot %d" % index, 0.75)
        compare_timing(base, _reload(1.25, false, 1.0 / 240.0), "slow clock 240Hz slot %d" % index, 1.25)
    _switch_matrix()
    _legacy()
    await _hot_actions()
    for id in ["ar15", "ar_longrail", "m4a1", "mp5", "br01", "qbz", "cs01", "vk9", "scar_l"]:
        reset_slot(0)
        await _rebuild([id, "m870", "p17"])
        _aim(0)
        for empty in [false, true]:
            var base := _reload(1.0, empty)
            var fast := _reload(0.5, empty)
            compare_timing(base, fast, "%s empty=%s" % [id, empty])
            if empty:
                _cancel_reload(0, false, fast.commit)
                _cancel_reload(0, true, fast.commit)
                if id != "scar_l": _recover_charge()
    for id in ["m490", "ir40"]:
        reset_slot(0)
        await _rebuild(["ak", id, "p17"])
        _aim(1)
        for empty in [false, true]:
            var base := _reload(1.0, empty)
            var fast := _reload(0.5, empty)
            compare_timing(base, fast, "%s empty=%s" % [id, empty])
            if empty:
                _cancel_reload(1, false, fast.commit)
                _cancel_reload(1, true, fast.commit)
        var b := _switch(1, 3, 1.0)
        var f := _switch(1, 3, 0.5)
        check(absf(f.duration - b.duration * 0.5) < 2.0 * STEP, id + " special to knife full switch duration")
    for id in ["ak", "ar15"]:
        reset_slot(0)
        await _rebuild([id, "m870", "p17"])
        GameState.fps_feel = 2
        var base := _reload(1.0, true)
        compare_timing(base, _reload(0.5, true), id + " GDQ plus perk single multiplier")
        GameState.fps_feel = 0
    _finish()

func _finish() -> void:
    Input.action_release("aim")
    Input.action_release("fire")
    actor.queue_free()
    await get_tree().process_frame
    print("[FPS-POLICY] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(1 if failed else 0)
