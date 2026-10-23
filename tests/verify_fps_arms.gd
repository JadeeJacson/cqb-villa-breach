extends SceneTree
## Real V4 rigs, deterministic 60Hz view sampling. No inventory/ballistics/full-game claim.
const Pistol=preload("res://scripts/fps/pistol/fps_pistol_view.gd")
const Rifle=preload("res://scripts/fps/ak/fps_ak_v4_view.gd")
var checks:=0
var failed:=0
var metrics:Dictionary={}
func check(ok:bool,label:String):
    checks+=1
    if not ok:failed+=1;print("[FPS-ARMS] FAIL ",label)
func _initialize():call_deferred("run")
func peak(key:String,value:float):metrics[key]=maxf(float(metrics.get(key,0.0)),value)
func audit(v,previous:Dictionary,label:String,reload:bool):
    for side in ["L","R"]:
        var report:Dictionary=v.twist_report[side]
        var angle:float=report.before_rad
        peak(label+"_twist_deg_"+side,absf(rad_to_deg(angle)))
        check(absf(angle)<deg_to_rad(165),label+" bounded forearm twist "+side)
        check(float(report.wrist_shift_m)<0.00001,label+" twist preserves wrist "+side)
        if previous.has(side):
            var step:=absf(rad_to_deg(angle-float(previous[side])))
            peak(label+"_step_deg_"+side,step)
            check(step<30.0,label+" no branch spin at 60Hz "+side)
        previous[side]=angle
        check(v.contact_error[side]<.002,label+" wrist target error "+side)
    var elbow=v.IK.world(v.skeleton,v.skeleton.find_bone("lowerarm01.L")).origin
    if reload:check(elbow.y<-.10,label+" left elbow below eye by >100mm")
    check(v.solver_failures.is_empty(),label+" reachable targets")
func run():
    var p=Pistol.new();p.automatic=false;root.add_child(p)
    var r=Rifle.new();r.automatic=false;root.add_child(r)
    check(p.failure.is_empty() and r.failure.is_empty(),"views assemble")
    if not p.failure.is_empty() or not r.failure.is_empty():quit(1);return
    var originals={}
    for v in [p,r]:
        var bones=[]
        for i in v.skeleton.get_bone_count():bones.append([v.skeleton.get_bone_pose_position(i),v.skeleton.get_bone_pose_scale(i)])
        originals[v]=bones
        var previous={}
        for i in range(61):
            v.sample(i/60.0);audit(v,previous,"pistol_ads" if v==p else "ak_ads",false)
            var elbow=v.IK.world(v.skeleton,v.skeleton.find_bone("lowerarm01.L")).origin
            var shoulder=v.IK.world(v.skeleton,v.skeleton.find_bone("upperarm01.L")).origin
            var wrist=v.IK.world(v.skeleton,v.skeleton.find_bone("wrist.L")).origin
            check(elbow.y<shoulder.y-.04,"ADS elbow down, not chicken-wing")
            check(elbow.y<wrist.y-.10,"ADS forearm slopes up from elbow")
    for action in [4,5]:
        var duration:=1.82 if action==4 else 2.14
        p.cancel_action(false);p.enter(17);p.begin_reload(action==5)
        var previous={}
        for tick in range(int(ceil(duration*60))+1):
            var t:=minf(tick/60.0,duration)
            p.sync_state(1.0/60,{"action":action,"action_t":t,"action_p":t/duration,"ads":0.0},17)
            audit(p,previous,"pistol_reload_%d"%action,true)
        p.cancel_action(false)
    r.reset_demo();r.sample(0)
    var previous={}
    for tick in range(169):
        r._drive_to(tick/60.0);audit(r,previous,"ak_reload",true)
    # Numeric invariants are not final skin collision/anatomy acceptance.
    for v in [p,r]:
        for i in v.skeleton.get_bone_count():
            check(v.skeleton.get_bone_pose_position(i).is_equal_approx(originals[v][i][0]),"bone origin unchanged")
            check(v.skeleton.get_bone_pose_scale(i).is_equal_approx(originals[v][i][1]),"bone scale unchanged")
    print("[FPS-ARMS] metrics=",JSON.stringify(metrics))
    p.queue_free();r.queue_free();await process_frame
    print("[FPS-ARMS] checks=",checks," failed=",failed)
    quit(1 if failed else 0)
