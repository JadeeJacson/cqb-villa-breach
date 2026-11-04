extends Node
## Exact production Director + StateMachine + PosePipeline + real glTF V4/V3 hands.
## Weapon/player/manager are fixtures: this is NOT a full-level ballistic acceptance.
const Fixtures = preload("res://tests/verify_fps_director.gd")
const Director = preload("res://scripts/fps/fps_director.gd")
const View = preload("res://scripts/fps/smg/fps_smg_view.gd")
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
        w.data.id = "vk9" if i == 0 else "p17"
        w.data.model_kind = "smg" if i == 0 else "pistol"
        w.data.rpm = 1050.0;w.data.reload_time = 1.72;w.data.mag_size = 32
        w.mags = Array([32,32,32], TYPE_INT, "", null);w.ammo_in_mag = 32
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
            check(r.d.is_managed(),"VK9 managed")
            var rear_nodes: Array[Node] = r.view.weapon.find_children("RearSight*","",true,false)
            if r.view.optic != null:
                check(not rear_nodes.any(func(n): return n.visible),"attachment optic hides embedded rear sight")
            else:
                check(rear_nodes.any(func(n): return n.visible),"iron config keeps embedded rear sight")
            check(r.view.weapon.scale.is_equal_approx(Vector3.ONE),"VK9 retains authored metre scale")
            var hip_pose:Transform3D = r.view.weapon_pose(0.0)
            check(is_equal_approx(hip_pose.origin.z,-0.34),"VK9-only hip forward offset")
            check(is_equal_approx(r.view.profile.eye_relief_m,0.30),"VK9-only ADS relief")
            check(r.d._bolt==null,"director does not double-write VK9 handle")
            r.input.aim=true;step(r,0.4)
            check(r.view.amount>0.99,"ADS completed")
            var aim = r.view.anchor("WPN_SightRear" if iron else "OPTIC_Aperture")
            check(absf(aim.global_position.x)<0.0001 and absf(aim.global_position.y)<0.0001,"ADS actual aperture centered")
            r.input={};step(r,0.4)
            r.input.fire=true;step(r,0.3);r.input.fire=false;step(r,0.2)
            check(r.weapon.shots==6,"1050rpm controlled burst consumes 6 fixture rounds")
            check(r.view.handle.position.is_equal_approx(r.view.handle_rest),"nonreciprocating handle stays at rest during fire")
            r.weapon.ammo_in_mag=7;r.d.sm.request(&"reload");step(r,1.3)
            check(r.weapon.ammo_in_mag==7 and r.weapon.finishes==0,"no ammo before seat")
            step(r,0.1)
            check(r.weapon.ammo_in_mag==32 and r.weapon.finishes==1,"seat commits exactly once")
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
    print("[VK9-FPS] checks=",checks," failed=",failures.size())
    get_tree().quit(1 if not failures.is_empty() else 0)
func t_interrupts() -> void:
    for cut in [0.8,1.5]:
        var r:=make();step(r,0.5);r.weapon.ammo_in_mag=0
        r.d.sm.request(&"reload");step(r,cut)
        check(r.weapon.finishes==(0 if cut<1.36 else 1),"empty reload seat boundary")
        r.d.try_switch(1);step(r,0.3)
        check(not r.d.is_managed() and not r.view.visible,"switch releases CS01")
        check(not r.weapon.is_reloading,"switch clears legacy timer gate")
        r.wm._commit_switch(0);step(r,0.5)
        check(r.weapon.get_meta("vk9_needs_charge",false),"charge latch survives holster/redraw")
        var commits:int=r.weapon.finishes
        if cut>1.36:
            r.weapon.mags.clear() # Charge-only must work even with no reserve.
            check(r.d.sm.request(&"reload"),"charge-only request accepted with full mag and no reserve")
            check(r.d.sm.snapshot().charge_only,"charge-only snapshot")
            r.input.fire=true;step(r,0.4)
            check(r.weapon.shots==0,"no shot before handle marker")
            step(r,0.5);r.input.fire=false
            check(not r.weapon.get_meta("vk9_needs_charge",true),"charge marker releases chamber gate")
            check(r.weapon.finishes==commits,"charge-only never commits another magazine")
            check(r.weapon.shots>0,"firing resumes after full charge action")
        else:
            check(r.weapon.ammo_in_mag==0,"pre-seat switch does not conjure ammo")
        dispose(r)
    var r:=make();step(r,0.5);r.weapon.ammo_in_mag=0;r.d.sm.request(&"reload");step(r,1.5)
    r.d.set_dead(true)
    check(not r.weapon.is_reloading and r.view.magazine.visible,"death clears reload visual and timer")
    check(r.weapon.get_meta("vk9_needs_charge",false),"death does not fake a charged chamber")
    r.d.set_dead(false);step(r,0.5)
    check(r.d.sm.request(&"reload") and r.d.sm.snapshot().charge_only,"revive resumes charge-only")
    dispose(r)

func t_profile_framerates() -> void:
    var Profile=load("res://scripts/fps/smg/fps_smg_profile.gd")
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
        check(trace==reference_trace,"VK9 marker ticks invariant at %d FPS"%fps)
        check(gun.finishes==1,"VK9 one commit at %d FPS"%fps)
        gun.free()
