extends Node
## Exact production Director + StateMachine + PosePipeline + real glTF V4/V3 hands.
## Weapon/player/manager are fixtures: this is NOT a full-level ballistic acceptance.
const Fixtures = preload("res://tests/verify_fps_director.gd")
const Director = preload("res://scripts/fps/fps_director.gd")
const View = preload("res://scripts/fps/ar/fps_ar_view.gd")
const A = preload("res://scripts/fps/core/fps_state_machine.gd").Action
var checks := 0
var failures: Array[String] = []
func check(ok: bool, text: String) -> void:
    checks += 1
    if not ok: failures.append(text); print("FAIL ",text)
func make(v4 := true, iron := false) -> Dictionary:
    var r := {"wm":Fixtures.FakeWm.new(),"player":Fixtures.FakePlayer.new(),"rig":Fixtures.FakeRig.new(),"input":{}}
    add_child(r.wm);add_child(r.player);add_child(r.rig)
    for i in 3:
        var w = Fixtures.FakeWeapon.new()
        w.data.id = "ar_longrail" if i == 0 else "p17"
        w.data.model_kind = "rifle" if i == 0 else "pistol"
        w.data.rpm = 780.0;w.data.reload_time = 2.15
        r.wm.add_child(w);r.wm.weapons.append(w)
    r.weapon = r.wm.weapons[0]
    r.d = Director.new();r.wm.add_child(r.d)
    r.d.input_source = func(key:String)->bool:return bool(r.input.get(key,false))
    var factory := func():
        var v = View.new();v.use_v4=v4;v.optic_id="none" if iron else "sq01_frameless";return v
    check(r.d.setup(r.wm,r.player,r.rig,factory),"setup real view")
    r.d.set_gdq(false);r.d.set_process(false)
    r.wm.director=r.d;r.d.on_weapon_changed();r.view=r.d.view
    return r
func step(r:Dictionary,seconds:float,dt:=1.0/120.0) -> void:
    for i in int(round(seconds/dt)):
        r.d.tick(dt)
        for w in r.wm.weapons:w._fire_cd=maxf(0,w._fire_cd-dt)
func dispose(r:Dictionary) -> void:
    r.wm.free();r.player.free();r.rig.free()
func _ready() -> void:
    for v4 in [false,true]:
        for iron in [false,true]:
            var r:=make(v4,iron)
            step(r,0.5)
            check(r.d.is_managed(),"AR managed")
            check(r.view.anchor("RearSightBase") != null and r.view.anchor("RearSightBase").visible == iron,"attachment optic hides rear sight; iron configuration restores it")
            check(r.view.weapon.scale.is_equal_approx(Vector3.ONE),"AR retains authored metre scale")
            var hip_pose:Transform3D = r.view.weapon_pose(0.0)
            check(is_equal_approx(hip_pose.origin.z,-0.28),"AR-only hip forward offset")
            check(r.d._bolt==null,"director does not double-write AR handle")
            r.input.aim=true;step(r,0.4)
            check(r.view.amount>0.99,"ADS completed")
            var aim = r.view.anchor("WPN_SightRear" if iron else "OPTIC_Aperture")
            check(absf(aim.global_position.x)<0.0001 and absf(aim.global_position.y)<0.0001,"ADS actual aperture centered")
            check(is_equal_approx(aim.global_position.z,-0.44),"ADS aperture sits at AR framing relief")
            r.input={};step(r,0.4)
            r.input.fire=true;step(r,0.3);r.input.fire=false;step(r,0.2)
            check(r.weapon.shots==4,"780rpm controlled burst consumes 4 fixture rounds")
            check(r.view.handle.position.is_equal_approx(r.view.handle_rest),"nonreciprocating handle stays at rest during fire")
            r.weapon.ammo_in_mag=7;r.d.sm.request(&"reload");step(r,1.6)
            check(r.weapon.ammo_in_mag==7 and r.weapon.finishes==0,"no ammo before seat")
            step(r,0.2)
            check(r.weapon.ammo_in_mag==30 and r.weapon.finishes==1,"seat commits exactly once")
            step(r,0.5)
            check(r.view.magazine.transform.is_equal_approx(r.view.mag_rest) and r.view.magazine.visible,"reload finishes seated")
            # Every animation pose is sampled from a snapshot, not a private reload clock.
            for action in [A.RELOAD_TAC,A.RELOAD_EMPTY]:
                for i in 121:r.view.sync_fps_snapshot({"action":action,"action_p":i/120.0,"ads":0.0},0)
            check(r.view.solver_failures.is_empty(),"all sampled reload targets reachable "+str(r.view.solver_failures.slice(0,1)))
            var positions_ok:=true;var scales_ok:=true
            for b in r.view.skeleton.get_bone_count():
                positions_ok=positions_ok and r.view.skeleton.get_bone_pose_position(b).distance_to(r.view.baseline_positions[b])<0.00001
                scales_ok=scales_ok and r.view.skeleton.get_bone_pose_scale(b).distance_to(r.view.baseline_scales[b])<0.00001
            check(positions_ok and scales_ok,"rotation-only rig: no bone translation/scale hacks")
            r.view.reset_demo()
            check(r.view.magazine.visible and r.view.magazine.transform.is_equal_approx(r.view.mag_rest),"reset restores all moving modules")
            dispose(r)
    t_interrupts()
    t_profile_framerates()
    print("[AR-FPS] checks=",checks," failed=",failures.size())
    get_tree().quit(1 if not failures.is_empty() else 0)
func t_interrupts() -> void:
    for cut in [1.0,1.85]:
        var r:=make();step(r,0.5);r.weapon.ammo_in_mag=0
        r.d.sm.request(&"reload");step(r,cut)
        check(r.weapon.finishes==(0 if cut<1.70 else 1),"empty reload seat boundary")
        r.d.try_switch(1);step(r,0.3)
        check(not r.d.is_managed() and not r.view.visible,"switch releases AR")
        check(not r.weapon.is_reloading,"switch clears legacy timer gate")
        r.wm._commit_switch(0);step(r,0.5)
        check(r.weapon.get_meta("ar_needs_charge",false),"charge latch survives holster/redraw")
        var commits:int=r.weapon.finishes
        if cut>1.70:
            r.weapon.mags.clear() # Charge-only must work even with no reserve.
            check(r.d.sm.request(&"reload"),"charge-only request accepted with full mag and no reserve")
            check(r.d.sm.snapshot().charge_only,"charge-only snapshot")
            r.input.fire=true;step(r,0.4)
            check(r.weapon.shots==0,"no shot before handle marker")
            step(r,0.5);r.input.fire=false
            check(not r.weapon.get_meta("ar_needs_charge",true),"charge marker releases chamber gate")
            check(r.weapon.finishes==commits,"charge-only never commits another magazine")
            check(r.weapon.shots>0,"firing resumes after full charge action")
        else:
            check(r.weapon.ammo_in_mag==0,"pre-seat switch does not conjure ammo")
        dispose(r)
    var r:=make();step(r,0.5);r.weapon.ammo_in_mag=0;r.d.sm.request(&"reload");step(r,1.85)
    r.d.set_dead(true)
    check(not r.weapon.is_reloading and r.view.magazine.visible,"death clears reload visual and timer")
    check(r.weapon.get_meta("ar_needs_charge",false),"death does not fake a charged chamber")
    r.d.set_dead(false);step(r,0.5)
    check(r.d.sm.request(&"reload") and r.d.sm.snapshot().charge_only,"revive resumes charge-only")
    dispose(r)

func t_profile_framerates() -> void:
    var Profile=load("res://scripts/fps/ar/fps_ar_profile.gd")
    var Machine=load("res://scripts/fps/core/fps_state_machine.gd")
    var reference_trace: Array=[]
    for fps in [30,60,144,240]:
        var gun=Fixtures.FakeWeapon.new();gun.ammo_in_mag=0
        var machine=Machine.new(Profile.make(),20261023)
        machine.mag_query=func()->int:return gun.ammo_in_mag
        machine.reserve_query=func()->int:return gun.reserve_rounds()
        var trace: Array=[]
        machine.event_emitted.connect(func(n:StringName,d:Dictionary):
            if n==&"reload_commit":gun._finish_reload()
            if n in [&"marker",&"reload_commit",&"action_finished"]:trace.append([String(n),d.get("marker",""),d.tick]))
        machine.request(&"reload")
        for i in fps*3:machine.step(1.0/fps,{})
        if reference_trace.is_empty():reference_trace=trace.duplicate(true)
        check(trace==reference_trace,"AR marker ticks invariant at %d FPS"%fps)
        check(gun.finishes==1,"AR one commit at %d FPS"%fps)
        gun.free()
