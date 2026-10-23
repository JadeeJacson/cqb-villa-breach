extends "res://scripts/dev/m870_user_model_lab.gd"
## Real Player/WeaponManager/Weapon with opt-in M870 arms. Shared room lights.
func _ready() -> void:
    OS.set_environment("CQB_M870_FPS","1")
    super._ready()
    status.text="M870 / PR58 V4 ARMS — WIP\nLMB fire / RMB aim / R per-shell load / I inspect / Shift sprint / V melee / E interact\nActual Player + Weapon / 120Hz action clock / not final art acceptance"

func _save(label:String) -> void:
    status.text="M870 / "+label.to_upper()+" / PR58 V4 ARMS\nActual Player + Weapon + overlay / Godot 4.7.2\nLinux software rendering; not Windows/GPU performance acceptance"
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
    for i in 37:_step(1.0/60.0)
    actor.cam.fov=GameState.fov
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
