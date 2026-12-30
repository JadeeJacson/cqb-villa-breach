extends SceneTree
## Stage 03 headless verification: reload rules authority, event timing at low frame rates,
## cancel/resume/reset, ownership reparenting, hook path, IK/twist, ADS lockout.
## Graphics are verified separately by the real continuous capture.
const Rules=preload("res://scripts/fps/ak/fps_reload_rules.gd")
const Timeline=preload("res://scripts/fps/ak/fps_reload_timeline.gd")
const GATES:="res://docs/qa/fps-hands-reload/gates.json"
var checks:=0
var failures:Array[String]=[]
var metrics:={}
var view
var gates:Dictionary
func _initialize() -> void:call_deferred("run")
func check(label:String, ok:bool, detail="") -> void:
    checks+=1
    if not ok:failures.append(label+" "+str(detail))
func peak(key:String, value:float) -> void:
    metrics[key]=maxf(float(metrics.get(key,0.0)),value)
func inventory(r) -> Dictionary:
    return {"rounds":r.rounds.duplicate(),"location":r.location.duplicate(),"slots":r.slots.duplicate(),"chamber":r.chamber}
func run() -> void:
    gates=JSON.parse_string(FileAccess.get_file_as_string(GATES)) if FileAccess.file_exists(GATES) else {}
    check("gates file present",not gates.is_empty())
    var g:Dictionary=gates.get("reload",{})
    rules_unit()
    var cam=Camera3D.new();root.add_child(cam);cam.position=Vector3(0,1.62,3)
    var view_path=OS.get_environment("CQB_FPS_RELOAD_VIEW")
    if view_path.is_empty():view_path="res://scripts/fps/ak/fps_ak_reload_view.gd"
    view=load(view_path).new();view.automatic=false;cam.add_child(view)
    await process_frame
    check("view ready",view.failure.is_empty(),view.failure)
    hands_static()
    for hz in g.get("R1_step_hz",[60,30,20,10,4,1]):full_reload(int(hz))
    cancels()
    pause_resume()
    reset_mid()
    ads_lockout()
    second_reload()
    var report={"checks":checks,"failed":failures.size(),"failures":failures.slice(0,60),"metrics":metrics,"duration_s":Timeline.T_END,"solver_failures":view.solver_failures,"request_failures":view.request_failures}
    var path=OS.get_environment("CQB_FPS_RELOAD_REPORT")
    if not path.is_empty():FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
    print("FPS_RELOAD_DONE ",JSON.stringify({"checks":checks,"failed":failures.size(),"solver_failures":view.solver_failures,"request_failures":view.request_failures.size()}))
    for f in failures.slice(0,30):print("FAIL ",f)
    quit(0 if failures.is_empty() and view.solver_failures.is_empty() else 1)

func rules_unit() -> void:
    var r=Rules.new()
    var init=inventory(r)
    check("initial total 73",r.total_rounds()==73)
    var bad=r.request(r.token,"mag_release")
    check("event while idle rejected",not bad.ok and bad.reason=="not_active")
    var b=r.begin()
    check("begin ok",b.ok)
    check("plan forward",b.plan==["mag_release","mag_stow","mag_draw","mag_seat","reload_end"],b.plan)
    check("begin while busy rejected",not r.begin().ok)
    var snap=inventory(r)
    check("out of order rejected",not r.request(b.token,"mag_draw").ok)
    check("stale token rejected",not r.request(b.token-1,"mag_release").ok)
    check("rejects do not mutate",inventory(r)==snap)
    check("release ok",r.request(b.token,"mag_release").ok)
    var dup=r.request(b.token,"mag_release")
    check("duplicate rejected",not dup.ok and dup.reason=="duplicate",dup)
    check("A in hand",r.location.A=="hand")
    check("draw before stow rejected",not r.request(b.token,"mag_draw").ok)
    for e in ["mag_stow","mag_draw"]:check("ok "+e,r.request(b.token,e).ok)
    check("cancel holding new allowed",r.cancel(b.token,false).ok)
    check("inverse plan",r.plan==["mag_undraw","mag_unstow","mag_return","reload_abort"],r.plan)
    check("forward event rejected while cancelling",not r.request(b.token,"mag_seat").ok)
    for e in ["mag_undraw","mag_unstow","mag_return","reload_abort"]:check("ok "+e,r.request(b.token,e).ok)
    check("cancel restores inventory",inventory(r)==init,inventory(r))
    var b2=r.begin()
    for e in ["mag_release","mag_stow","mag_draw","mag_seat"]:r.request(b2.token,e)
    check("cancel after seat rejected",not r.cancel(b2.token,false).ok)
    check("end ok",r.request(b2.token,"reload_end").ok)
    check("final locations",r.location=={"A":"pouch:0","B":"weapon","C":"pouch:2"},r.location)
    check("total conserved",r.total_rounds()==73)
    var full=r.begin()
    check("full magazine rejected",not full.ok and full.reason=="magazine_full",full)
    r.reset()
    check("reset restores",inventory(r)==init)
    check("old token stale after reset",not r.request(b2.token,"reload_end").ok)

func hands_static() -> void:
    var hg:Dictionary=gates.get("hands",{})
    for a in [0.0,0.5,1.0]:
        view.sample(a)
        for side in ["R","L"]:
            var tw=view.twist_report[side]
            peak("ads_wrist_residual_twist_deg_%s"%side,absf(rad_to_deg(float(tw.get("after_rad",0)))))
            peak("twist_wrist_shift_mm",float(tw.get("wrist_shift_m",0))*1000)
            check("contact %s at %.1f"%[side,a],view.contact_error[side]<=0.001,view.contact_error[side])
    check("H4 ADS residual twist",metrics.ads_wrist_residual_twist_deg_L<=hg.get("H4_wrist_residual_twist_deg_max",60) and metrics.ads_wrist_residual_twist_deg_R<=hg.get("H4_wrist_residual_twist_deg_max",60),metrics)
    check("H5 twist keeps wrist",metrics.twist_wrist_shift_mm<=hg.get("H5_twist_wrist_shift_mm_max",0.01),metrics.twist_wrist_shift_mm)
    view.sample(0.0)

func _hook_error() -> float:
    var id=view.rules.held_magazine()
    if id=="":id=view.rules.weapon_magazine()
    var mag:Node3D=view.mags[id]
    var local_hook:=Timeline.HOOK_PIVOT-Timeline.MAG_INSTALLED
    var p:Vector3=view.weapon.global_transform.affine_inverse()*(mag.global_transform*local_hook)
    return p.distance_to(Timeline.HOOK_PIVOT)

func _mag_angle() -> float:
    var id=view.rules.held_magazine()
    if id=="":id=view.rules.weapon_magazine()
    var b:Basis=view.weapon.global_basis.inverse()*view.mags[id].global_basis
    return rad_to_deg(acos(clampf(b.y.dot(Vector3.UP),-1,1)))

func run_until_idle(dt:float, per_frame:=false, max_steps:=4000) -> void:
    var g:Dictionary=gates.get("reload",{})
    var last_mag={};var last_wrist={}
    var started=false;var rock_prev=-1.0;var peak_rock=0.0
    for i in max_steps:
        view.advance(dt)
        if view.rate!=0.0:started=true
        if per_frame:
            var r=view.rules
            check("total 73",r.total_rounds()==73)
            var where={}
            for id in r.location:where[r.location[id]]=where.get(r.location[id],0)+1
            check("unique owners",where.get("weapon",0)<=1 and where.get("hand",0)<=1,where)
            for k in r.slots.size():
                if r.slots[k]!="":check("slot table",r.location[r.slots[k]]=="pouch:%d"%k)
            if view.rate!=0.0:
                check("ADS locked",view.amount==0.0,view.amount)
                peak("support_goal_mm",view.support_goal_error*1000)
                peak("R_contact_mm",view.contact_error.R*1000)
                for side in ["R","L"]:
                    peak("reload_wrist_residual_twist_deg_%s"%side,absf(rad_to_deg(float(view.twist_report[side].get("after_rad",0)))))
                    peak("twist_wrist_shift_mm",float(view.twist_report[side].get("wrist_shift_m",0))*1000)
                var ph=view.last_phase
                if ph in ["rock_out","rock_in","hook_in","clear_well"] or (ph=="reach_magazine" and view.reload_t>Timeline.T_REACH-0.001):
                    if ph in ["rock_out","rock_in"]:peak("hook_point_mm",_hook_error()*1000)
                    var ang=_mag_angle()
                    if ph=="rock_out" and view.rate>0.0:
                        check("rock out monotonic",ang>=rock_prev-0.01,[ang,rock_prev]);rock_prev=ang
                    peak_rock=maxf(peak_rock,ang)
            for id in view.mags:
                var p:Vector3=view.mags[id].global_position
                if last_mag.has(id):peak("mag_step_mm",p.distance_to(last_mag[id])*1000)
                last_mag[id]=p
            for side in ["R","L"]:
                var w:Vector3=view.IK.world(view.skeleton,view.skeleton.find_bone("wrist."+side)).origin
                if last_wrist.has(side):peak("wrist_step_mm",w.distance_to(last_wrist[side])*1000)
                last_wrist[side]=w
        if started and view.rate==0.0 and not view.pending_begin:break
    if per_frame:peak("rock_peak_deg",peak_rock)

func full_reload(hz:int) -> void:
    var g:Dictionary=gates.get("reload",{})
    view.reset_demo();view.event_log.clear();view.reparent_log.clear();view.request_failures.clear()
    var r=view.request_reload()
    check("%dHz request"%hz,r.ok,r)
    run_until_idle(1.0/hz,hz==60)
    var names=view.event_log.map(func(e):return e.event)
    check("%dHz events in order once"%hz,names==g.get("forward_events"),names)
    check("%dHz no request failures"%hz,view.request_failures.is_empty(),view.request_failures)
    check("%dHz final ownership"%hz,view.rules.location=={"A":"pouch:0","B":"weapon","C":"pouch:2"},view.rules.location)
    check("%dHz B seated transform"%hz,view.mags.B.get_parent()==view.weapon and view.mags.B.transform.is_equal_approx(Timeline.seated()),view.mags.B.transform)
    check("%dHz A in slot0"%hz,view.mags.A.get_parent()==view.pouch_slots[0] and view.mags.A.transform.origin.length()<1e-5)
    check("%dHz idle",view.rules.state=="idle")
    for e in view.reparent_log:
        peak("reparent_world_jump_mm",e.world_jump_m*1000);peak("reparent_residual_mm",e.residual_m*1000)
        peak("reparent_world_jump_deg",e.world_jump_deg);peak("reparent_residual_deg",e.residual_deg)
    if hz==60:
        check("R4 world jump",metrics.reparent_world_jump_mm<=g.R4_world_jump_mm and metrics.reparent_world_jump_deg<=g.R4_world_jump_deg,metrics)
        check("R4 residual",metrics.reparent_residual_mm<=g.R4_residual_mm and metrics.reparent_residual_deg<=g.R4_residual_deg,metrics)
        check("R5 hook point",metrics.hook_point_mm<=g.R5_hook_point_mm,metrics.hook_point_mm)
        check("R5 rock peak",metrics.rock_peak_deg>=g.R5_rock_peak_deg_min,metrics.rock_peak_deg)
        check("R6 support goal",metrics.support_goal_mm<=g.R6_support_goal_mm,metrics.support_goal_mm)
        check("R6 right contact",metrics.R_contact_mm<=g.R6_R_contact_mm,metrics.R_contact_mm)
        check("R7 mag step",metrics.mag_step_mm<=g.R7_mag_step_mm_60hz,metrics.mag_step_mm)
        check("R7 wrist step",metrics.wrist_step_mm<=g.R7_wrist_step_mm_60hz,metrics.wrist_step_mm)
        var hmax=gates.get("hands",{}).get("H4_wrist_residual_twist_deg_max",60)
        check("H4 reload twist",metrics.reload_wrist_residual_twist_deg_L<=hmax and metrics.reload_wrist_residual_twist_deg_R<=hmax,metrics)
        metrics["measured_frames_60hz"]=int(round(Timeline.T_END*60))

func cancels() -> void:
    for tc in [0.10,0.35,0.50,0.70,0.95,1.35,1.50,1.80,2.05,2.15,2.50]:
        view.reset_demo();view.event_log.clear();view.request_failures.clear()
        var init=inventory(view.rules)
        view.request_reload();view._drive_to(tc)
        var c=view.cancel_reload()
        var committed=tc>=Timeline.T_HOOK
        check("cancel %.2f accepted=%s"%[tc,not committed],c.ok==(not committed),c)
        var before_step=float(metrics.get("mag_step_mm",0.0));metrics["mag_step_mm"]=0.0
        run_until_idle(1.0/60.0,true)
        peak("cancel_mag_step_mm",float(metrics.mag_step_mm));metrics["mag_step_mm"]=maxf(before_step,float(metrics.mag_step_mm))
        check("cancel %.2f R7 mag step while unwinding"%tc,float(metrics.cancel_mag_step_mm)<=gates.reload.R7_mag_step_mm_60hz,metrics.cancel_mag_step_mm)
        check("cancel %.2f no request failures"%tc,view.request_failures.is_empty(),view.request_failures)
        if committed:
            check("cancel %.2f completes"%tc,view.rules.location=={"A":"pouch:0","B":"weapon","C":"pouch:2"},view.rules.location)
        else:
            check("cancel %.2f restores"%tc,inventory(view.rules)==init,inventory(view.rules))
            check("cancel %.2f A back in weapon"%tc,view.mags.A.get_parent()==view.weapon and view.mags.A.transform.origin.distance_to(Timeline.MAG_INSTALLED)<1e-4)
            var names=view.event_log.map(func(e):return e.event)
            check("cancel %.2f ends with abort"%tc,names.back()=="reload_abort",names)
        check("cancel %.2f idle"%tc,view.rules.state=="idle" and view.rate==0.0)
    # low frame rate cancel: a 1 s step after cancel must still unwind every inverse event in order
    view.reset_demo();view.event_log.clear();view.request_reload();view._drive_to(1.70);view.cancel_reload()
    view.advance(1.0);view.advance(1.0);view.advance(1.0)
    var names=view.event_log.map(func(e):return e.event)
    check("1Hz cancel inverse order",names==["mag_release","mag_stow","mag_draw","mag_undraw","mag_unstow","mag_return","reload_abort"],names)

func pause_resume() -> void:
    view.reset_demo();view.event_log.clear()
    view.request_reload();view._drive_to(1.0)
    var t=view.reload_t;var n=view.event_log.size()
    view.paused=true
    for i in 50:view.advance(1.0/60.0)
    check("paused holds time",view.reload_t==t and view.event_log.size()==n)
    view.paused=false
    run_until_idle(1.0/60.0)
    check("resume completes once",view.event_log.map(func(e):return e.event)==gates.reload.forward_events,view.event_log)

func reset_mid() -> void:
    view.reset_demo();view.request_reload();view._drive_to(1.60)
    var tok=view.attempt.token
    check("holding B mid reload",view.rules.location.B=="hand")
    view.reset_demo()
    check("reset inventory",view.rules.location=={"A":"weapon","B":"pouch:1","C":"pouch:2"})
    check("reset A seated",view.mags.A.get_parent()==view.weapon and view.mags.A.transform.is_equal_approx(Timeline.seated()))
    check("reset B slot",view.mags.B.get_parent()==view.pouch_slots[1] and view.mags.B.transform.is_equal_approx(Transform3D.IDENTITY))
    check("stale token after reset",not view.rules.request(tok,"mag_seat").ok)
    check("idle after reset",view.rate==0.0 and view.reload_t==0.0)

func ads_lockout() -> void:
    view.reset_demo();view.wants_ads=true
    for i in 40:view.advance(1.0/60.0)
    check("raised to ADS",view.amount==1.0,view.amount)
    view.request_reload()
    var lowered_first=true;var saw_reload=false
    for i in 400:
        view.advance(1.0/60.0)
        if view.rate!=0.0:
            saw_reload=true
            if view.amount!=0.0:lowered_first=false
        elif saw_reload:break
    check("R9 ADS lowered before reload and locked",saw_reload and lowered_first)
    view.wants_ads=false
    for i in 40:view.advance(1.0/60.0)

func second_reload() -> void:
    view.reset_demo();view.request_reload();run_until_idle(1.0/60.0)
    var before=view.rules.rejected
    view.request_reload();view.advance(1.0/60.0)
    check("full magazine reload refused",view.rate==0.0 and view.rules.rejected==before+1 and view.rules.history.back().detail=="magazine_full",view.rules.history.back())
    check("demo consume",view.rules.debug_consume_round() and view.rules.rounds.B==29)
    view.event_log.clear();view.request_reload();run_until_idle(1.0/60.0)
    check("second reload draws C, stows B to freed slot1",view.rules.location=={"A":"pouch:0","B":"pouch:1","C":"weapon"},view.rules.location)
    check("second reload total",view.rules.total_rounds()==72)
