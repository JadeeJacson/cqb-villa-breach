extends Node3D
const SleeveSkin=preload("res://scripts/fps/shotgun/m870_sleeve_skin.gd")
const Geometry=preload("res://tests/support/m870_geometry.gd")
const Machine=preload("res://scripts/fps/shotgun/m870_action_machine.gd")
var checks:=0
var failed:=0
var actor:Player
var d
var max_contact:=0.0
var max_step:=0.0
var _previous:Dictionary={}
var min_depth:=100.0
var phase_steps:Dictionary={}
var bone_rotations:Dictionary={}
var last_phase:=""
var max_forearm_step:=0.0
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
    wm.vm.vm_cam.global_transform=actor.cam.global_transform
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
    _advance(0.36+0.47)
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
    check(absf(wm.vm.vm_cam.fov-75.0)<0.001,"rifle 75deg restored after shotgun leave")
    wm._commit_switch(1);_advance(1.0)
    check(d.is_managed(),"switch back re-enters M870")
    check(absf(wm.vm.vm_cam.fov-72.0)<0.001,"shotgun 72deg restored on re-entry")
    d.weapon.ammo_in_mag=0;d.weapon.mags.assign([2]);d.weapon.m870_needs_pump=false
    check(d.sm.request("reload"),"empty load starts")
    _advance(0.36+0.62*2+0.36+0.35)
    check(d.weapon.ammo_in_mag==2 and d.weapon.reserve_rounds()==0,"empty load uses two loose shells")
    check(d.weapon.m870_needs_pump,"empty load awaits pump lock")
    d.set_dead(true)
    check(not d.is_managed() and not d.view.visible,"death hides/cancels hand view")
    check(d.weapon.m870_needs_pump,"death cannot silently chamber shell")
    d.set_dead(false);_advance(1.3)
    check(not d.weapon.m870_needs_pump,"re-entry visibly recovers pump")
    for action in ["inspect","interact","throw","melee"]:
        if action=="inspect":
            # P4-2 F2 后检视走统一 inspect_weapon 动作（weapon_manager.gd 注册，
            # 默认 physical KEY_I，可改键）；照 verify_fps_knife_director.gd:42 的先例
            # 用 InputEventAction 验「动作到达 director」，不再硬编码旧的 KEY_J。
            if not InputMap.has_action("inspect_weapon"):InputMap.add_action("inspect_weapon")
            var key:=InputEventAction.new();key.action="inspect_weapon";key.pressed=true
            check(d.handle_input(key),"inspect_weapon action reaches director")
        else:check(d.sm.request(action),"request "+action)
        _advance(float(Machine.DUR[action])+0.1)
        check(d.sm.phase=="idle","finish "+action)
    var night_key:=InputEventKey.new();night_key.keycode=KEY_I;night_key.pressed=true
    check(not d.handle_input(night_key),"I night vision is not consumed by inspect")
    d.input_source=func(a):return a=="aim"
    _advance(0.5)
    check(d.sm.ads>0.999,"ADS reaches optical pose")
    # Actor physics is intentionally frozen for deterministic action sampling.
    # Optical calibration is measured in grounded neutral pose, not airborne offsets.
    var neutral:Dictionary=d.sm.snapshot();neutral["air"]=0.0
    d.view.sample(0.0,neutral)
    var aperture:Node3D=d.weapon._m870.optic.find_child("OPTIC_Aperture",true,false)
    var screen:Vector2=d.rig.vm_cam.unproject_position(aperture.global_position)
    var center:Vector2=d.rig.vm_cam.get_viewport().get_visible_rect().size*0.5
    print("OPTIC_SCREEN ",screen," center=",center," aperture=",d.rig.vm_cam.to_local(aperture.global_position))
    check(screen.distance_to(center)<0.5,"actual optic center within half pixel")
    check(not Geometry.source_blocks_optical_axis(d.weapon._m870,aperture.global_position),"actual source triangles clear optical axis")
    check(Geometry.muzzle_gap(d.weapon._m870,d.weapon._muzzle)<0.001,"effect muzzle on real barrel end")
    check(d.sm.request("fire"),"ADS fire starts")
    _advance(0.4)
    check(d.sm.ads>0.999,"pump preserves ADS while aim held")
    _advance(0.6)
    d.input_source=func(_a):return false
    actor._sprinting=true;_advance(0.5)
    check(d.sm.sprint_w>0.99 and d.sm.ads<0.001,"sprint lowers ADS")
    check((d.view.pipe.parts.sprint_pos as Vector3).length()>0.01,"sprint weight actually reaches pose pipeline")
    actor._sprinting=false;_advance(0.5)
    check(d.view.solver_failures.is_empty(),"reachable rotation-only IK: "+str(d.view.solver_failures.slice(0,4)))
    check(max_forearm_step<deg_to_rad(45.0),"forearm rotation step under 45deg at 60Hz within actions: "+str(rad_to_deg(max_forearm_step)))
    check(max_contact<0.002,"wrist contact under 2mm: "+str(max_contact))
    print("M870_METRICS contact_m=",max_contact," wrist_step_m=",max_step," forearm_step_deg=",rad_to_deg(max_forearm_step)," nearest_source_depth_m=",min_depth)
    check(min_depth>d.rig.vm_cam.near+0.05,"full stock clears near plane plus 50mm recoil reserve: "+str(min_depth))
    print("M870_PHASE_STEPS ",phase_steps)
    _interrupt_contract()
    # Final checks include EVERY cancellation fixture, not just the initial loop.
    check(max_forearm_step<deg_to_rad(45.0),"ALL samples forearm continuity under 45deg: "+str(rad_to_deg(max_forearm_step)))
    check(d.view.solver_failures.is_empty(),"ALL samples reachable IK")
    check(max_contact<0.002,"ALL samples wrist contact under 2mm")
    print("M870_FINAL_METRICS contact_m=",max_contact," forearm_step_deg=",rad_to_deg(max_forearm_step))
    _rate_contract()
    await _polish_contract()
    _throw_contract()
    await _matrix_contract()
    print("M870_ALL_CASES_METRICS contact_m=",max_contact," forearm_step_deg=",rad_to_deg(max_forearm_step))
    check(max_forearm_step<deg_to_rad(45.0),"all round2 cases retain original 45-degree continuity gate: "+str(rad_to_deg(max_forearm_step)))
    check(d.view.solver_failures.is_empty(),"all round2 cases reachable without changing bone origins")
    _finish()
func _advance(seconds:float) -> void:
    var left:=seconds
    while left>0.000001:
        var dt:=minf(left,1.0/60.0);left-=dt
        d.tick(dt);d.weapon.update(dt,d.sm.ads,true)
        for side in ["L","R"]:
            max_contact=maxf(max_contact,float(d.view.contact_error[side]))
            var w:Vector3=d.view.goals[side].origin
            if _previous.has(side):
                var distance:float=w.distance_to(_previous[side])
                max_step=maxf(max_step,distance)
                var phase:String=d.sm.phase
                if distance>float(phase_steps.get(phase,0)):phase_steps[phase]=distance
            _previous[side]=w
        for mesh in d.weapon._m870.source.find_children("*","MeshInstance3D",true,false):
            if not mesh.visible:continue
            var bounds:AABB=mesh.get_aabb()
            for corner in 8:
                var point:=bounds.position+Vector3(bounds.size.x if corner&1 else 0.0,bounds.size.y if corner&2 else 0.0,bounds.size.z if corner&4 else 0.0)
                min_depth=minf(min_depth,-d.rig.vm_cam.to_local(mesh.to_global(point)).z)
        var sk:Skeleton3D=d.view.skeleton
        for side in ["L","R"]:
            for segment in ["lowerarm01.","lowerarm02."]:
                var name:String=segment+side
                var q:Quaternion=sk.get_bone_pose_rotation(sk.find_bone(name))
                if last_phase==d.sm.phase and bone_rotations.has(name):
                    var step_angle:=2.0*acos(clampf(absf(q.dot(bone_rotations[name])),0.0,1.0))
                    if step_angle>max_forearm_step:
                        max_forearm_step=step_angle
                        if step_angle>deg_to_rad(45):print("TWIST_JUMP ",d.sm.phase," t=",d.sm.ticks/120.0," bone=",name," deg=",rad_to_deg(step_angle)," twist=",d.view.twist_report," goals=",d.view.goals)
                bone_rotations[name]=q
        last_phase=d.sm.phase
        var intact:=true
        for b in sk.get_bone_count():
            intact=intact and sk.get_bone_pose_position(b).is_equal_approx(d.view.baseline_positions[b]) and sk.get_bone_pose_scale(b).is_equal_approx(d.view.baseline_scales[b])
        check(intact,"unchanged bone positions/scales")
func _interrupt_contract() -> void:
    for at in [0.1,0.28,0.50,0.75,0.77,0.96,1.40]:
        d.sm.cancel();d._session+=1
        d.weapon.ammo_in_mag=1;d.weapon.mags.assign([2]);d.weapon.m870_needs_pump=false
        d.weapon.start_reload() # Public Weapon API must delegate; no legacy timer commit.
        _advance(at)
        var committed:int=d.weapon.ammo_in_mag
        check(d.weapon.ammo_in_mag+d.weapon.reserve_rounds()==3,"conservation before cancel at "+str(at))
        d.sm.cancel(true);d.weapon.is_reloading=false
        d.weapon._finish_reload() # Counterexample: old whole-mag entry may not transfer rounds.
        d.weapon.update(10.0,0.0,true)
        check(d.weapon.ammo_in_mag==committed,"no deferred timer/legacy commit after cancellation at "+str(at))
        check(d.view.shell==null or not d.view.shell.visible,"cancel hides held shell")
        d.sm.dead=false
    d.sm.cancel();d.weapon.ammo_in_mag=6;d.weapon.mags.assign([1])
    check(not d.sm.request("reload"),"full tube rejects loading")
    d.weapon.ammo_in_mag=1;d.weapon.mags.clear()
    check(not d.sm.request("reload"),"no reserve rejects loading")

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
class MeleeProbe extends Enemy:
    var damage_events:=0
    func _ready() -> void:
        collision_layer=8;collision_mask=0
        var c:=CollisionShape3D.new();var shape:=SphereShape3D.new();shape.radius=0.25;c.shape=shape;add_child(c)
        set_physics_process(false);set_process(false)
    func take_damage(_amount:float,_head:bool,_from:Vector3,_attacker:Node3D=null,_part:String="",_impact:Dictionary={}) -> void:damage_events+=1
    func add_suppression(_amount:float,_from:Vector3) -> void:pass
    func apply_stun(_t:float) -> void:pass

func _polish_contract() -> void:
    var sleeve:MeshInstance3D=d.view.arms.find_child("FPS_Sleeves",true,false)
    check(sleeve.has_meta("m870_dq_skin"),"M870 sleeve uses volume-preserving skin, not collapsing linear twist")
    check(d.view.grenade is Node3D and not d.view.grenade is MeshInstance3D,"held grenade uses shared live silhouette, not cylinder placeholder")
    d.sm.cancel();d.sm._begin("fire")
    d._throw_kind="flash";d.view.prop_kind="flash"
    var key:=InputEventAction.new();key.action="throw_frag";key.pressed=true
    d.handle_input(key)
    check(d._throw_kind=="flash" and d.view.prop_kind=="flash","rejected throw cannot change pending grenade kind")
    for i in 600:d._event("diagnostic",{})
    check(d.event_log.size()<=512,"diagnostic event buffer bounded at 512")
    d.sm.cancel()
    var rigid: Array[Transform3D]=[Transform3D.IDENTITY,Transform3D(Basis(Vector3.UP,PI),Vector3.ZERO)]
    var weights:Array[float]=[0.5,0.5]
    var point:=Vector3(0.04,0,0)
    var linear:Vector3=(rigid[0]*point+rigid[1]*point)*0.5
    var volume:=SleeveSkin.deform(point,rigid,weights)
    check(linear.length()<0.00001,"counterexample: linear 180-degree forearm blend collapses radius")
    check(absf(volume.length()-point.length())<0.00001,"DQ half-turn preserves radial volume")
    rigid.assign([Transform3D(Basis(Vector3.UP,0.4),Vector3(0.1,-0.2,0.3))])
    weights.assign([1.0])
    check(SleeveSkin.deform(point,rigid,weights).distance_to(rigid[0]*point)<0.000001,"DQ single rigid influence matches actual transform")
    check(d.view.sleeve_skin.report.topology_unchanged and d.view.sleeve_skin.report.uv_unchanged,"DQ keeps sleeve source topology and UVs")
    check(sleeve.skin==null and sleeve.skeleton.is_empty(),"DQ sleeve detached from LBS: never double-skinned")
    var target:=MeleeProbe.new();add_child(target)
    target.global_position=actor.cam.global_position-actor.cam.global_basis.z*1.3
    await get_tree().physics_frame
    await get_tree().physics_frame
    d.sm.cancel();actor._melee_cd=0.0
    actor._melee()
    check(target.damage_events==0,"M870 melee cannot damage at button press")
    _advance(0.29)
    check(target.damage_events==0,"melee damage waits for hit marker")
    _advance(0.04)
    check(target.damage_events==1,"melee hit marker commits actual Player ray once")
    _advance(0.5)
    check(target.damage_events==1,"finished melee cannot double-hit")
    actor._melee_cd=0.0;actor._melee();_advance(0.08)
    actor.weapon_mgr._commit_switch(0);_advance(0.3)
    check(target.damage_events==1,"switch cancels uncommitted melee damage")
    actor.weapon_mgr._commit_switch(1);_advance(1.0)
    d.sm.request("throw");actor._melee_cd=0.0;actor._melee()
    check(target.damage_events==1,"rejected melee during throw deals no hidden damage")
    d.sm.cancel();actor._melee_cd=0;actor._melee();_advance(0.08)
    d.set_dead(true);_advance(0.3)
    check(target.damage_events==1,"death cancels uncommitted melee damage")
    d.set_dead(false);_advance(1.0)
    d.sm.cancel();target.queue_free()
    print("M870_PINCH ",d.view.load_shape.report)
    check(d.view.load_shape.report.pad_gap_m<0.022,"load pinch pads within 22mm")
    check(d.view.load_shape.report.pad_gap_m<d.view.load_shape.report.before_pad_gap_m,"pinch improves actual finger-pad separation")
    await get_tree().process_frame

func _throw_contract() -> void:
    var manager:=actor.weapon_mgr
    var signals:Array[String]=[]
    var recorder:=func(kind,phase,_reason):signals.append(String(kind)+":"+String(phase))
    manager.throw_changed.connect(recorder)
    manager.flash_count=2;manager.frag_count=2
    d.sm.cancel();d.sm.dead=false
    var input:=InputEventAction.new();input.action="throw_frag";input.pressed=true
    d.handle_input(input)
    check(signals.has("frag:prepare"),"managed grenade emits existing HUD prepare feedback")
    _advance(0.20)
    check(d.view.grenade.visible and d.view.grenades.frag.visible and not d.view.grenades.flash.visible,"held prop matches requested frag")
    check(manager.frag_count==2,"grenade inventory waits for release")
    _advance(0.11)
    check(manager.frag_count==1 and manager.flash_count==2,"actual frag release consumes only requested kind")
    check(not d.view.grenade.visible,"held prop hides exactly after release marker")
    _advance(0.60)
    check(manager.frag_count==1,"throw cannot debit twice after action completes")
    check(signals.has("frag:completed"),"managed grenade emits completion feedback")
    input.action="throw_flash";d.handle_input(input);_advance(0.10)
    d.sm.cancel(true)
    check(manager.flash_count==2 and not d.view.grenade.visible,"pre-release death cancels held grenade without debit")
    check(signals.has("flash:cancelled"),"cancelled managed throw emits existing notification contract")
    d.sm.dead=false;d.sm.cancel()
    manager.throw_changed.disconnect(recorder)

func _matrix_contract() -> void:
    var previous_optic:=GameState.optic
    var previous_size:Vector2i=d.rig.vm_viewport.size
    for optic in [WeaponData.OPTIC_DOT,WeaponData.OPTIC_SCOPE]:
        GameState.optic=optic
        var fixture:=Player.new();add_child(fixture)
        fixture.set_process(false);fixture.set_physics_process(false);fixture.set_process_unhandled_input(false)
        var manager:=fixture.weapon_mgr
        manager.set_process(false);manager.set_process_unhandled_input(false);manager.vm.set_process(false)
        for director in [manager.rifle_director,manager.m870_director]:
            if director!=null:director.set_process(false)
        manager._commit_switch(1)
        for tween in get_tree().get_processed_tweens():tween.kill()
        manager.vm.vm_cam.global_transform=fixture.cam.global_transform
        var director=manager.m870_director
        director.input_source=func(a):return a=="aim"
        for i in 100:director.tick(1.0/60.0);director.weapon.update(1.0/60.0,director.sm.ads,true)
        var snap:Dictionary=director.sm.snapshot();snap["air"]=0.0
        director.view.sample(0.0,snap)
        for size in [Vector2i(1024,768),Vector2i(1280,720),Vector2i(1920,1080)]:
            manager.vm.vm_viewport.size=size
            var optical_point:Vector3=director.view.model.to_global(director.weapon._sight.position)
            var pixel:Vector2=manager.vm.vm_cam.unproject_position(optical_point)
            var midpoint:Vector2=Vector2(size)*0.5
            check(pixel.distance_to(midpoint)<0.5,"optic %d center at %s"%[optic,str(size)])
            check(not Geometry.source_blocks_optical_axis(director.weapon._m870,optical_point),"source optical clearance %d/%s"%[optic,str(size)])
            check(Geometry.muzzle_gap(director.weapon._m870,director.weapon._muzzle)<0.001,"actual barrel/effect muzzle %d/%s"%[optic,str(size)])
            check(director.view.solver_failures.is_empty(),"matrix rig reachable %d/%s"%[optic,str(size)])
        fixture.queue_free()
        await get_tree().process_frame
    GameState.optic=previous_optic
    d.rig.vm_viewport.size=previous_size

func _finish() -> void:
    print("M870_FPS_ARMS_DONE checks=%d failed=%d"%[checks,failed])
    get_tree().quit(1 if failed>0 else 0)
