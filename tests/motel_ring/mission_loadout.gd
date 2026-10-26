extends Node3D
## Default production Player/WeaponManager/director, real imported views and ammo.
## Complements main's modern FPS contract with motel-native loadouts; no fake view factory.
var checks: Array = []
func check(label: String, ok: bool, detail: Variant = null) -> void:
    checks.append({"name":label,"ok":ok,"details":detail})
    print("[MOTEL-LOADOUT] ",label,": ",ok," ",detail)
func _ready() -> void:
    Engine.time_scale = 4
    Engine.physics_ticks_per_second = 240
    var p := Player.new()
    add_child(p)
    p.set_physics_process(false)
    var wm: WeaponManager = p.weapon_mgr
    for i in 8: await get_tree().physics_frame
    check("default_four_slots",wm.weapons.size()==4)
    check("default_production_director",wm.director!=null)
    if wm.director!=null:
        # 2026-10-25 D2 推广后默认四槽全部走导演托管（weapon_manager._attach_director）：
        # slot1 = M870Director（泵动手部管线，FOV 72），其余槽 = rifle FpsDirector（FOV 75）。
        # 旧的「slot1 非托管 + 每槽各异 FOV [75,50,68,72]」是 D2 之前的契约。
        for index in [0,1,2,3,0]:
            wm._switch_to(index)
            for i in 180:
                await get_tree().physics_frame
                if wm.current_index==index and i>60: break
            check("slot%d_switch_committed"%index,wm.current_index==index)
            var expected_director_is_shotgun: bool=index==1
            var on_shotgun: bool=wm.m870_director!=null and wm.director==wm.m870_director
            var on_rifle: bool=wm.rifle_director!=null and wm.director==wm.rifle_director
            check("slot%d_expected_ownership"%index,
                (on_shotgun if expected_director_is_shotgun else on_rifle) and wm.director.is_managed(),
                {"shotgun_director":on_shotgun,"rifle_director":on_rifle,"managed":wm.director.is_managed()})
            check("slot%d_calibrated_fov"%index,is_equal_approx(wm.vm.vm_cam.fov,[75.0,72.0,75.0,75.0][index]),wm.vm.vm_cam.fov)
            check("slot%d_native_view_ready"%index,wm.director.view!=null and wm.director.view.visible and String(wm.director.view.failure).is_empty())
            check("slot%d_legacy_model_hidden"%index,not wm.current().visible)
            if index!=3:
                Input.action_press("aim")
                for i in 90: await get_tree().physics_frame
                check("slot%d_real_ads"%index,wm.ads_amount>.9,wm.ads_amount)
                var before: int=wm.current().ammo_in_mag
                Input.action_press("fire")
                for i in 16: await get_tree().physics_frame
                Input.action_release("fire")
                Input.action_release("aim")
                check("slot%d_real_ammunition_spent"%index,wm.current().ammo_in_mag<before,{"before":before,"after":wm.current().ammo_in_mag})
                for i in 90: await get_tree().physics_frame
            else:
                check("knife_has_no_fake_ammo_or_optics",wm.current().ammo_in_mag==0 and wm.current()._model==null)
    Input.action_release("fire")
    Input.action_release("aim")
    var drained: bool=await AudioManager.drain_playbacks(1000)
    check("native_audio_playbacks_retired",drained)
    var failures: int=checks.filter(func(x):return not x.ok).size()
    print("[MOTEL-LOADOUT-COMPLETE] checks=",checks.size()," failures=",failures)
    AudioManager.stop_all()
    p.queue_free()
    for i in 4: await get_tree().process_frame
    get_tree().quit(0 if failures==0 else 1)
