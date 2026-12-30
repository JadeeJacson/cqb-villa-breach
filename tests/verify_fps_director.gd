extends Node
## 第一人称导演（scripts/fps/fps_director.gd）headless 回归：
## 用假的 WeaponManager/Weapon/Player/Rig/视图（视图用真实的 rules + timeline 语义，见 fps_fake_view.gd）验证
## 开火耗弹与节奏、换弹提交/取消/多轮循环、ADS 写回、切枪接管/释放、冲刺锁射击、投掷出手时机、死亡/复活、受击方向、帧率无关。

const Director := preload("res://scripts/fps/fps_director.gd")
const FakeView := preload("res://tests/fps_fake_view.gd")
const Profiles := preload("res://scripts/fps/core/fps_weapon_profile.gd")

var _checks := 0
var _failed := 0


class FakeData:
    var id := "ak"
    var model_kind := "rifle"
    var view_family := "ak"   # 与 WeaponData 同名字段：FpsDirector 按它路由视图
    var mag_size := 30
    var reserve := 90
    var rpm := 600.0
    var auto_fire := true
    var reload_time := 2.15


class FakeWeapon:
    extends Node3D
    var data := FakeData.new()
    var ammo_in_mag := 30
    var mags: Array[int] = [30, 30, 30]
    var is_reloading := false
    var _fire_cd := 0.0
    var _reload_timer := 0.0
    var _slide_sound_done := false
    var _muzzle := Node3D.new()
    var _port := Node3D.new()
    var shots := 0
    var finishes := 0

    func _init() -> void:
        add_child(_muzzle)
        add_child(_port)

    func reserve_rounds() -> int:
        var t := 0
        for m in mags:
            t += int(m)
        return t

    func try_fire(_spread: float) -> bool:
        if is_reloading or _fire_cd > 0.0 or ammo_in_mag <= 0:
            return false
        _fire_cd = 60.0 / data.rpm
        ammo_in_mag -= 1
        shots += 1
        return true

    func _finish_reload() -> void:
        finishes += 1
        if ammo_in_mag < data.mag_size and not mags.is_empty():
            var best := 0
            for i in mags.size():
                if int(mags[i]) > int(mags[best]):
                    best = i
            var fresh := int(mags[best])
            mags.remove_at(best)
            if ammo_in_mag > 0:
                mags.append(ammo_in_mag)
            ammo_in_mag = fresh
        is_reloading = false


class FakeVm:
    var ads_t := 0.0


class FakeRig:
    extends Node3D
    var holder := Node3D.new()
    var vm_cam := Camera3D.new()

    func _init() -> void:
        add_child(holder)
        add_child(vm_cam)
        vm_cam.fov = 50.0


class FakePlayer:
    extends Node3D
    var velocity := Vector3.ZERO
    var hp := 100.0
    var _sprinting := false
    var crouched := false
    var floor_on := true

    func is_on_floor() -> bool:
        return floor_on

    func is_crouched() -> bool:
        return crouched


class FakeWm:
    extends Node
    var weapons: Array = []
    var current_index := 0
    var flash_count := 2
    var frag_count := 1
    var ads_amount := 0.0
    var vm := FakeVm.new()
    var director = null
    var thrown: Array = []
    var swaps: Array = []

    func _try_shoot() -> void:
        weapons[current_index].try_fire(0.0)

    func _throw(kind: String) -> void:
        thrown.append(kind)

    func _commit_switch(index: int) -> void:
        swaps.append(index)
        weapons[current_index].visible = false
        current_index = index
        weapons[index].visible = true
        if director != null:
            director.on_weapon_changed()


class Rig:
    var wm: FakeWm
    var player: FakePlayer
    var rig: FakeRig
    var d
    var view
    var weapon: FakeWeapon
    var input := {}
    var sounds: Array = []
    var clock := 0.0


func check(ok: bool, msg: String) -> void:
    _checks += 1
    if not ok:
        _failed += 1
        print("[FPS-DIRECTOR] FAIL: ", msg)


func _ready() -> void:
    for a in ["fire", "aim", "reload", "throw_flash", "throw_frag", "weapon_1", "weapon_2", "weapon_3"]:
        if not InputMap.has_action(a):
            InputMap.add_action(a)
    t_setup()
    t_fire_and_ads()
    t_reload_cycles()
    t_cancel_reload()
    t_dry_fire()
    t_switch()
    t_sprint()
    t_throw()
    t_death()
    t_damage()
    t_framerate()
    t_ads_into_reload()
    print("[FPS-DIRECTOR] checks=%d failed=%d" % [_checks, _failed])
    get_tree().quit(1 if _failed > 0 else 0)


func make(with_rifle := true, bad_view := false) -> Rig:
    var r := Rig.new()
    r.wm = FakeWm.new()
    r.player = FakePlayer.new()
    r.rig = FakeRig.new()
    add_child(r.wm)
    add_child(r.player)
    add_child(r.rig)
    for i in 3:
        var w := FakeWeapon.new()
        w.data.model_kind = ["rifle" if with_rifle else "carbine", "pistol", "shotgun"][i]
        r.wm.add_child(w)
        r.wm.weapons.append(w)
    r.weapon = r.wm.weapons[0]
    r.d = Director.new()
    r.wm.add_child(r.d)
    r.d.sfx = func(key: String, db: float, pitch: float) -> void: r.sounds.append(key)
    r.d.input_source = func(a: String) -> bool: return bool(r.input.get(a, false))
    var factory := func():
        var v = FakeView.new()
        if bad_view:
            v.failure = "boom"
        return v
    var ok: bool = r.d.setup(r.wm, r.player, r.rig, factory)
    r.d.set_gdq(false)   # 本测试验证基础管线；手感增强层另见 verify_fps_gdq.gd
    r.view = r.rig.holder.get_child(0) if r.rig.holder.get_child_count() > 0 else null
    if ok:
        r.wm.director = r.d
        r.d.on_weapon_changed()
    return r


func free_rig(r: Rig) -> void:
    r.wm.queue_free()
    r.player.queue_free()
    r.rig.queue_free()


func run(r: Rig, seconds: float, dt: float = 1.0 / 60.0) -> void:
    var n := int(round(seconds / dt))
    for i in n:
        r.d.tick(dt)
        for w in r.wm.weapons:
            if w._fire_cd > 0.0:
                w._fire_cd -= dt
        r.clock += dt


func key(action: String) -> InputEventAction:
    var e := InputEventAction.new()
    e.action = action
    e.pressed = true
    return e


func t_setup() -> void:
    var none := make(false)
    check(none.d.slot == -1 and not none.d.is_managed(), "no rifle slot -> setup refuses")
    free_rig(none)
    var bad := make(true, true)
    check(not bad.d.is_managed() and bad.rig.holder.get_child_count() == 0, "view failure -> setup refuses and view removed")
    free_rig(bad)
    var r := make()
    check(r.d.slot == 0 and r.d.is_managed(), "rifle slot managed after enter")
    check(r.view.automatic == false and r.view.camera == r.rig.vm_cam, "view auto input off, camera wired")
    check(absf(r.view.motion_strength - Director.MOTION_STRENGTH) < 1e-6, "motion strength set")
    check(r.view.visible and not r.weapon.visible, "view shown, weapon hidden")
    check(r.rig.vm_cam.fov == 75.0, "vm fov 75 while managed")
    check(r.weapon._muzzle.get_parent() == r.view.weapon.get_node("WPN_Muzzle"), "muzzle reparented to view anchor")
    var authored_port: Node3D = r.view.weapon.get_node("WPN_EjectionPort")
    check(r.weapon._port == authored_port, "authored eject port reused")
    check(r.weapon._port.position.is_equal_approx(Vector3(0.029,0.078,-0.045)), "authored eject transform preserved")
    check(r.d.sm.action == r.d.Machine.Action.DRAW, "first draw plays")
    run(r, 0.6)
    check(r.d.sm.action == r.d.Machine.Action.NONE, "draw finished")
    var xf: Transform3D = r.view.transform
    check(xf.origin.length() < 1e-3, "pose at rest after draw (%.4f)" % xf.origin.length())
    free_rig(r)


func t_fire_and_ads() -> void:
    var r := make()
    run(r, 0.6)
    r.input["fire"] = true
    run(r, 1.0)
    check(absi(r.weapon.shots - 10) <= 1, "600rpm auto: ~10 shots/s (got %d)" % r.weapon.shots)
    check(r.weapon.ammo_in_mag == 30 - r.weapon.shots, "ammo matches shots")
    r.input["fire"] = false
    run(r, 0.5)
    r.input["aim"] = true
    run(r, 0.5)
    check(absf(r.wm.ads_amount - 1.0) < 1e-3 and absf(r.wm.vm.ads_t - 1.0) < 1e-3, "ads written back to manager and rig")
    check(absf(r.view.amount - 1.0) < 1e-3, "view sampled at ads")
    r.input["aim"] = false
    run(r, 0.5)
    check(r.wm.ads_amount < 1e-3, "ads released")
    # 一次点击（只有按下事件、没有按住）也出一发
    var s0: int = r.weapon.shots
    r.input["fire"] = false
    check(r.d.handle_input(key("fire")), "fire press consumed while managed")
    run(r, 0.05)
    check(r.weapon.shots == s0 + 1, "latched click fires once")
    free_rig(r)


func t_reload_cycles() -> void:
    var r := make()
    r.weapon.mags = [30, 30, 30, 30, 30, 30]
    run(r, 0.6)
    var speed: float = Profiles.AK_RELOAD_SPEED
    for cycle in 4:
        # 打掉 12 发
        r.input["fire"] = true
        var target := r.weapon.shots + 12
        var guard := 0
        while r.weapon.shots < target and guard < 600:
            run(r, 1.0 / 60.0)
            guard += 1
        r.input["fire"] = false
        run(r, 0.2)
        var before: int = r.weapon.ammo_in_mag
        check(before == 18 or before == 17 or before == 19 or before < 30, "cycle %d spent ammo (%d)" % [cycle, before])
        check(r.d.handle_input(key("reload")), "reload consumed")
        check(r.weapon.is_reloading and r.d.sm.action == r.d.Machine.Action.RELOAD_TAC, "cycle %d reload started" % cycle)
        check(absf(r.view.rate - speed) < 1e-3, "cycle %d view rate = profile speed (%.3f)" % [cycle, r.view.rate])
        run(r, 1.5)
        check(r.weapon.finishes == cycle + 1 and r.weapon.ammo_in_mag == 30, "cycle %d committed once, mag full" % cycle)
        check(r.weapon.is_reloading == false, "cycle %d weapon free after commit" % cycle)
        run(r, 0.7)
        check(r.d.sm.action == r.d.Machine.Action.NONE and r.view.rate == 0.0, "cycle %d reload ended, view idle" % cycle)
        check(r.view.rules.state == "idle", "cycle %d rules idle" % cycle)
    check(r.view.request_failures.is_empty(), "no rejected view events over 4 cycles %s" % str(r.view.request_failures))
    var ev: Array = r.view.event_log.map(func(e): return e["event"])
    var want := []
    for i in 4:
        want.append_array(["mag_release", "mag_stow", "mag_draw", "mag_seat", "reload_end"])
    check(ev == want, "view event order over 4 cycles %s" % str(ev))
    check("reload_click" in r.sounds and "reload_slide" in r.sounds, "reload sounds played at markers")
    free_rig(r)


func t_cancel_reload() -> void:
    # 提交前被近战打断：弹药不变，视图倒放回去，rules 回到 idle，没有被拒绝的事件
    var r := make()
    run(r, 0.6)
    r.weapon.ammo_in_mag = 10
    r.d.handle_input(key("reload"))
    run(r, 0.7)
    check(r.view.rate > 0.0 and r.view.reload_t > 0.5, "mid reload")
    check(r.d.on_melee(), "melee accepted over reload")
    check(not r.weapon.is_reloading and r.weapon.ammo_in_mag == 10 and r.weapon.finishes == 0, "uncommitted cancel keeps ammo")
    check(r.view.rate < 0.0, "view rewinds")
    run(r, 1.5)
    check(r.view.rate == 0.0 and r.view.rules.state == "idle" and r.view.request_failures.is_empty(), "rewind done cleanly %s" % str(r.view.request_failures))
    # 提交后被打断：弹药保留、视图直接收尾
    var r2 := make()
    run(r2, 0.6)
    r2.weapon.ammo_in_mag = 10
    r2.d.handle_input(key("reload"))
    run(r2, 1.6)
    check(r2.weapon.finishes == 1 and r2.weapon.ammo_in_mag == 30, "committed")
    r2.d.on_melee()
    check(r2.view.rate == 0.0 and r2.view.rules.state == "idle", "committed cancel stops view at once")
    check(r2.weapon.ammo_in_mag == 30, "committed ammo kept")
    run(r2, 0.6)
    # 之后还能正常再换一次
    r2.weapon.ammo_in_mag = 5
    r2.d.handle_input(key("reload"))
    check(r2.view.rate > 0.0, "reload again after cancel")
    run(r2, 2.2)
    check(r2.weapon.ammo_in_mag == 30 and r2.view.request_failures.is_empty(), "second reload completes")
    # 提交前切枪
    var r3 := make()
    run(r3, 0.6)
    r3.weapon.ammo_in_mag = 10
    r3.d.handle_input(key("reload"))
    run(r3, 0.5)
    check(r3.d.try_switch(1), "switch consumed")
    check(not r3.weapon.is_reloading and r3.weapon.ammo_in_mag == 10, "switch cancels reload without committing")
    run(r3, 0.5)
    check(r3.wm.current_index == 1 and not r3.d.is_managed(), "switch completed, released")
    free_rig(r)
    free_rig(r2)
    free_rig(r3)


func t_dry_fire() -> void:
    var r := make()
    run(r, 0.6)
    r.weapon.ammo_in_mag = 0
    r.input["fire"] = true
    run(r, 0.2)
    check("dry_fire" in r.sounds, "dry fire click")
    check(r.d.sm.action == r.d.Machine.Action.RELOAD_EMPTY and r.weapon.is_reloading, "auto reload after dry fire")
    r.input["fire"] = false
    run(r, 2.4)
    check(r.weapon.ammo_in_mag == 30 and r.view.request_failures.is_empty(), "empty reload completes with view")
    free_rig(r)


func t_switch() -> void:
    var r := make()
    run(r, 0.6)
    check(r.d.try_switch(1), "managed switch consumed")
    run(r, 0.1)
    check(r.d.is_managed() and r.wm.current_index == 0, "still holstering")
    run(r, 0.2)
    check(r.wm.swaps == [1] and r.wm.current_index == 1, "swap callback fired once at holster end")
    check(not r.d.is_managed() and not r.view.visible and r.rig.vm_cam.fov == 50.0, "released: view hidden, fov back")
    check(not r.d.handle_input(key("reload")) and not r.d.try_switch(0) and not r.d.on_melee(), "unmanaged: inputs fall through to legacy path")
    var snap_calls: int = r.view.sample_log.size()
    run(r, 0.3)
    check(r.view.sample_log.size() == snap_calls, "unmanaged: view not ticked")
    # 旧路径切回步枪
    r.wm._commit_switch(0)
    check(r.d.is_managed() and r.view.visible and not r.weapon.visible and r.rig.vm_cam.fov == 75.0, "re-managed after switching back")
    check(r.d.sm.action == r.d.Machine.Action.DRAW and r.d.sm.slot == 0, "draw replays on return")
    run(r, 0.6)
    check(r.d.sm.action == r.d.Machine.Action.NONE, "draw done")
    # 切到当前这把或越界：吞掉但不动
    check(r.d.try_switch(0) and r.d.try_switch(9), "same/out-of-range switch swallowed")
    run(r, 0.4)
    check(r.wm.swaps == [1, 0], "no extra swaps")
    free_rig(r)


func t_sprint() -> void:
    var r := make()
    run(r, 0.6)
    r.player._sprinting = true
    r.player.velocity = Vector3(0, 0, -6)
    r.input["fire"] = true
    run(r, 1.0)
    check(r.weapon.shots == 0, "no shots while sprinting")
    check(r.d.sm.sprinting, "sprint state mirrored")
    r.player._sprinting = false
    r.player.velocity = Vector3.ZERO
    run(r, 1.0)
    check(r.weapon.shots > 0, "shoots again after sprint")
    free_rig(r)


func t_throw() -> void:
    var r := make()
    run(r, 0.6)
    check(r.d.handle_input(key("throw_flash")), "throw consumed")
    run(r, 0.2)
    check(r.wm.thrown.is_empty(), "not thrown before release marker")
    run(r, 0.2)
    check(r.wm.thrown == ["flash"], "thrown at release marker exactly once")
    run(r, 0.8)
    check(r.wm.thrown == ["flash"] and r.d.sm.action == r.d.Machine.Action.NONE, "throw finished, no repeat")
    # 投掷不可被近战打断（打断矩阵）：照样出手
    r.d.handle_input(key("throw_frag"))
    run(r, 0.1)
    r.d.on_melee()
    check(r.d.sm.action == r.d.Machine.Action.THROW, "melee cannot interrupt a throw")
    run(r, 1.0)
    check(r.wm.thrown == ["flash", "frag"], "second throw released")
    # 出手前死亡：不出手
    var r2 := make()
    run(r2, 0.6)
    r2.d.handle_input(key("throw_flash"))
    run(r2, 0.1)
    r2.d.set_dead(true)
    run(r2, 1.0)
    check(r2.wm.thrown.is_empty(), "death before release throws nothing")
    free_rig(r2)
    r.wm.frag_count = 0
    r.d.handle_input(key("throw_frag"))
    check(r.d.sm.action != r.d.Machine.Action.THROW, "no stock -> no throw animation")
    free_rig(r)


func t_death() -> void:
    var r := make()
    run(r, 0.6)
    r.weapon.ammo_in_mag = 10
    r.d.handle_input(key("reload"))
    run(r, 0.4)
    r.d.set_dead(true)
    check(not r.d.is_managed() and r.d.sm.dead and not r.weapon.is_reloading, "dead: unmanaged, reload cancelled")
    r.input["fire"] = true
    var s0: int = r.weapon.shots
    run(r, 0.5)
    check(r.weapon.shots == s0 and not r.d.handle_input(key("reload")), "dead: nothing fires")
    r.d.set_dead(true)
    r.d.set_dead(false)
    check(r.d.is_managed() and not r.d.sm.dead and r.d.sm.action == r.d.Machine.Action.DRAW, "revive re-enters with a fresh draw")
    check(r.view.rate == 0.0 and r.view.rules.state == "idle", "revive leaves view clean")
    free_rig(r)


func t_damage() -> void:
    var r := make()
    r.d._last_hp = 100.0
    run(r, 0.6)
    r.player.global_position = Vector3.ZERO
    r.d._on_player_damaged(70.0, Vector3(5, 0, 0))     # 来自右侧
    check(r.d.sm.hit > 0.4, "damage feeds the hit layer (%.2f)" % r.d.sm.hit)
    check(r.d.sm.hit_dir.x > 0.9, "hit direction local right (%.2f)" % r.d.sm.hit_dir.x)
    run(r, 1.5)
    check(r.d.sm.hit == 0.0, "hit layer decays")
    free_rig(r)


func t_framerate() -> void:
    var counts := []
    for dt in [1.0 / 30.0, 1.0 / 60.0, 1.0 / 144.0]:
        var r := make()
        run(r, 0.6, dt)
        r.input["fire"] = true
        run(r, 2.0, dt)
        counts.append(r.weapon.shots)
        free_rig(r)
    check(absi(counts[0] - counts[1]) <= 1 and absi(counts[1] - counts[2]) <= 1, "shot count frame-rate independent %s" % str(counts))


func t_ads_into_reload() -> void:
    var r := make()
    run(r, 0.6)
    r.input["aim"] = true
    run(r, 0.5)
    r.weapon.ammo_in_mag = 10
    r.input["aim"] = true
    r.d.handle_input(key("reload"))
    r.view.pose_log.clear()
    run(r, 0.4)
    var ads_seq: Array = r.view.pose_log.filter(func(p): return p[0] > 0.001).map(func(p): return p[0])
    check(ads_seq.size() > 0, "ads blended out while reload timeline is running")
    var mono := true
    for i in range(1, ads_seq.size()):
        if ads_seq[i] > ads_seq[i - 1] + 1e-6:
            mono = false
    check(mono, "ads only decreases after reload begins")
    check(r.wm.ads_amount < 0.01, "ads zero during reload")
    free_rig(r)
