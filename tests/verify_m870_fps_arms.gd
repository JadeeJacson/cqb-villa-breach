extends Node3D
const Machine=preload("res://scripts/fps/shotgun/m870_action_machine.gd")
var checks:=0
var failed:=0
var actor:Player
var d
var max_contact:=0.0
var max_step:=0.0
var _previous:Dictionary={}
func check(ok:bool,label:String) -> void:
    checks+=1
    if not ok:failed+=1;print("[FAIL] ",label)
func _ready() -> void:_run.call_deferred()
func _run() -> void:
    seed(20261023)
    OS.set_environment("CQB_M870_FPS","1")
    actor=Player.new();add_child(actor)
    actor.set_process(false);actor.set_physics_process(false);actor.set_process_unhandled_input(false)
    var wm:=actor.weapon_mgr
    wm.set_process(false);wm.set_process_unhandled_input(false);wm.vm.set_process(false)
    for director in [wm.rifle_director,wm.m870_director]:
        if director!=null:director.set_process(false)
    wm._commit_switch(1)
    for tw in get_tree().get_processed_tweens():tw.kill()
    Effects.level_root=self
    d=wm.m870_director
    check(d!=null,"M870 production director attached")
    if d==null:_finish();return
    d.input_source=func(_a):return false
    check(d.weapon.m870_managed,"Weapon keeps authority in managed mode")
    check(d.view.model==d.weapon._model,"same production gun model, not duplicated")
    check(d.weapon._muzzle.is_inside_tree(),"real muzzle attached")
    _advance(1.0)
    check(d.sm.phase=="idle","draw completes")
    var total:int=d.weapon.ammo_in_mag+d.weapon.reserve_rounds()
    var before:int=d.weapon.ammo_in_mag
    check(d.sm.request("fire"),"fire request accepted")
    check(d.weapon.ammo_in_mag==before-1,"successful shot consumes one round")
    check(d.weapon.m870_needs_pump,"firing latches pump requirement")
    check(not d.weapon.can_fire(),"cannot bypass pump through Weapon")
    _advance(41.0/120.0)
    check(not d.weapon.m870_spent_pending,"one casing at pump rear")
    check(d.weapon.m870_needs_pump,"rear does not clear chamber latch")
    _advance(0.60)
    check(not d.weapon.m870_needs_pump,"forward lock clears latch")
    check(d.weapon.ammo_in_mag+d.weapon.reserve_rounds()==total-1,"shot conservation")
    d.weapon.ammo_in_mag=2;d.weapon.mags.assign([3])
    check(d.sm.request("reload"),"per-shell reload starts")
    _advance(0.28+0.47)
    check(d.weapon.ammo_in_mag==2,"no early shell commit")
    _advance(0.02)
    check(d.weapon.ammo_in_mag==3 and d.weapon.reserve_rounds()==2,"insert marker transfers exactly one shell")
    var token:="%d:%d"%[d._session,d.sm.serial]
    check(not d.weapon.m870_insert_shell(token),"duplicate marker rejected")
    d.sm.request("fire")
    _advance(0.80)
    check(d.sm.phase=="idle","fire interrupt returns support hand after current shell")
    check(d.weapon.ammo_in_mag==3,"interrupted load commits no second shell")
    # Immediate cancellation before commit (switch/death) returns loose prop, not ammo.
    d.sm.request("reload");_advance(0.50)
    var count:int=d.weapon.ammo_in_mag
    wm._commit_switch(0)
    check(d.weapon.ammo_in_mag==count,"switch before insert transfers no round")
    check(not d.view.visible,"hands hidden off-slot")
    wm._commit_switch(1);_advance(1.0)
    check(d.is_managed(),"switch back re-enters M870")
    d.weapon.ammo_in_mag=0;d.weapon.mags.assign([2]);d.weapon.m870_needs_pump=false
    check(d.sm.request("reload"),"empty load starts")
    _advance(0.28+0.62*2+0.36+0.35)
    check(d.weapon.ammo_in_mag==2 and d.weapon.reserve_rounds()==0,"empty load uses two loose shells")
    check(d.weapon.m870_needs_pump,"empty load awaits pump lock")
    d.set_dead(true)
    check(not d.is_managed() and not d.view.visible,"death hides/cancels hand view")
    check(d.weapon.m870_needs_pump,"death cannot silently chamber shell")
    d.set_dead(false);_advance(1.3)
    check(not d.weapon.m870_needs_pump,"re-entry visibly recovers pump")
    for action in ["inspect","interact","throw","melee"]:
        check(d.sm.request(action),"request "+action)
        _advance(float(Machine.DUR[action])+0.1)
        check(d.sm.phase=="idle","finish "+action)
    d.input_source=func(a):return a=="aim"
    _advance(0.5)
    check(d.sm.ads>0.999,"ADS reaches optical pose")
    d.input_source=func(_a):return false
    actor._sprinting=true;_advance(0.5)
    check(d.sm.sprint_w>0.99 and d.sm.ads<0.001,"sprint lowers ADS")
    actor._sprinting=false;_advance(0.5)
    check(d.view.solver_failures.is_empty(),"reachable rotation-only IK: "+str(d.view.solver_failures.slice(0,4)))
    check(max_contact<0.002,"wrist contact under 2mm: "+str(max_contact))
    print("M870_METRICS contact_m=",max_contact," wrist_step_m=",max_step)
    _rate_contract()
    _finish()
func _advance(seconds:float) -> void:
    var left:=seconds
    while left>0.000001:
        var dt:=minf(left,1.0/60.0);left-=dt
        d.tick(dt);d.weapon.update(dt,d.sm.ads,true)
        for side in ["L","R"]:
            max_contact=maxf(max_contact,float(d.view.contact_error[side]))
            var w:Vector3=d.view.goals[side].origin
            if _previous.has(side):max_step=maxf(max_step,w.distance_to(_previous[side]))
            _previous[side]=w
        var sk:Skeleton3D=d.view.skeleton
        var intact:=true
        for b in sk.get_bone_count():
            intact=intact and sk.get_bone_pose_position(b).is_equal_approx(d.view.baseline_positions[b]) and sk.get_bone_pose_scale(b).is_equal_approx(d.view.baseline_scales[b])
        check(intact,"unchanged bone positions/scales")
func _rate_contract() -> void:
    for hz in [4,30,60,144,240]:
        var m=Machine.new();var state:={"ammo":0,"reserve":3,"ready":false,"commits":0,"locks":0}
        m.ammo_query=func():return state.ammo
        m.reserve_query=func():return state.reserve
        m.ready_query=func():return state.ready
        m.event_emitted.connect(func(k,p):
            if k=="shell_insert":state.ammo+=1;state.reserve-=1;state.commits+=1
            if k=="lock":state.ready=true;state.locks+=1)
        m.request("reload")
        for i in hz*6:m.step(1.0/hz,{})
        check(state.ammo==3 and state.reserve==0 and state.commits==3 and state.locks==1 and m.phase=="idle","fixed-clock per-shell at %dHz"%hz)
        m.cancel(true);check(not m.request("fire"),"dead rejects fire")
        m.step(NAN,{});check(m.phase=="idle","nonfinite delta rejected")
func _finish() -> void:
    print("M870_FPS_ARMS_DONE checks=%d failed=%d"%[checks,failed])
    get_tree().quit(1 if failed>0 else 0)
