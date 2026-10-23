extends "res://scripts/dev/m870_user_model_lab.gd"
## Real Player/WeaponManager/Weapon with opt-in M870 arms. Shared room lights.
func _ready() -> void:
    OS.set_environment("CQB_M870_FPS","1")
    super._ready()
    status.text="M870 / PR58 V4 ARMS — WIP\nLMB fire / RMB aim / R per-shell load / I inspect / Shift sprint / V melee / F interact\nActual Player + Weapon / 120Hz action clock / not final art acceptance"

func _save(label:String) -> void:
    status.text="M870 / "+label.to_upper()+" / "+String(actor.weapon_mgr.m870_director.sm.phase).to_upper()+" / PR58 V4 ARMS\nActual Player + Weapon + overlay / Godot 4.7.2\nLinux software rendering; not Windows/GPU performance acceptance"
    for i in 3:
        await get_tree().process_frame
        await RenderingServer.frame_post_draw
    var result:=get_viewport().get_texture().get_image().save_png(capture_dir.path_join(label+".png"))
    if result!=OK:push_error("M870 arms capture failed");get_tree().quit(1)

func _capture() -> void:
    DirAccess.make_dir_recursive_absolute(capture_dir)
    actor.set_process(false);actor.set_physics_process(false);actor.set_process_unhandled_input(false)
    var wm:=actor.weapon_mgr
    wm.set_process(false);wm.set_process_unhandled_input(false);wm.vm.set_process(false)
    for d in [wm.rifle_director,wm.m870_director]:
        if d!=null:d.set_process(false)
    for tween in get_tree().get_processed_tweens():tween.kill()
    var d=wm.m870_director
    if d==null:push_error("M870 arms missing");get_tree().quit(1);return
    d.input_source=func(_a):return false
    wm.vm.transform=Transform3D.IDENTITY
    wm.vm.vm_cam.global_transform=actor.cam.global_transform
    if "--m870-sequence" in OS.get_cmdline_user_args():
        await _sequence()
        return
    for i in 90:_step(1.0/60.0)
    await _save("hip")
    d.input_source=func(a):return a=="aim"
    for i in 40:_step(1.0/60.0)
    actor.cam.fov=d.weapon.data.ads_fov
    await _save("ads")
    d.sm.request("fire")
    for i in 20:_step(1.0/60.0)
    await _save("pump-rear")
    for i in 60:_step(1.0/60.0)
    d.input_source=func(_a):return false
    d.sm.request("reload")
    for i in 25:_step(1.0/60.0)
    actor.cam.fov=GameState.fov
    await _save("shell-draw")
    for i in 13:_step(1.0/60.0)
    await _save("shell-port")
    for i in 150:_step(1.0/60.0)
    for action in ["inspect","interact","throw","melee"]:
        d.sm.request(action)
        for i in (30 if action=="inspect" else 14):_step(1.0/60.0)
        await _save(action)
        for i in 220:_step(1.0/60.0)
    actor._sprinting=true
    for i in 45:_step(1.0/60.0)
    await _save("sprint")
    print("M870_ARMS_CAPTURE_DONE failures=",d.view.solver_failures.size())
    get_tree().quit(1 if not d.view.solver_failures.is_empty() else 0)

func _step(dt:float) -> void:
    var d=actor.weapon_mgr.m870_director
    d.tick(dt)
    d.weapon.update(dt,d.sm.ads,true)

## 15 Hz captures, deterministic four 60 Hz production steps per frame.
## Ammo presets only establish tactical/empty fixture starts; no separate firing logic.
func _sequence() -> void:
    var wm:=actor.weapon_mgr
    var d=wm.m870_director
    for frame in 330:
        match frame:
            15:d.input_source=func(a):return a=="aim"
            30:d.sm.request("fire")
            45:
                d.input_source=func(_a):return false
                d.weapon.ammo_in_mag=3;d.weapon.mags.assign([7])
            48:d.sm.request("reload")
            85:d.sm.request("fire")
            105:d.sm.request("inspect")
            145:d.sm.request("interact")
            160:d.sm.request("throw")
            180:d.sm.request("melee")
            195:actor._sprinting=true
            215:actor._sprinting=false
            225:d.try_switch(0)
            240:wm._commit_switch(1)
            260:
                d.weapon.ammo_in_mag=0;d.weapon.mags.assign([2])
                d.sm.request("reload")
        for i in 4:_step(1.0/60.0)
        actor.cam.fov=lerpf(GameState.fov,d.weapon.data.ads_fov,d.sm.ads)
        await _save("frame-%04d"%frame)
    print("M870_ARMS_SEQUENCE_DONE frames=330 failures=",d.view.solver_failures.size())
    get_tree().quit(1 if not d.view.solver_failures.is_empty() else 0)
