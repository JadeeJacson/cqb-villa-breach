extends SceneTree
const Motion=preload("res://scripts/fps/motion/fps_action_motion.gd")
const AK=preload("res://scripts/fps/ak/fps_ak_reload_motion.gd")
const Timeline=preload("res://scripts/fps/ak/fps_reload_timeline.gd")
var checks:=0
var failures:Array[String]=[]
func check(label:String,ok:bool) -> void:
    checks+=1
    if not ok:failures.append(label)
func _initialize() -> void:
    check("empty profile identity",Motion.sample(1.0,[]).is_equal_approx(Transform3D.IDENTITY))
    check("zero duration finite",Motion.pulse(1,1,0,.3,.3)==0)
    check("positive force peak",is_equal_approx(Motion.pulse(1,1,.2,.3,.3),1.0))
    check("opposite rebound",Motion.pulse(1.1,1,.2,.3,.3)<0)
    check("before identity",AK.sample(-1).is_equal_approx(Transform3D.IDENTITY))
    check("ready identity",AK.sample(0).is_equal_approx(Transform3D.IDENTITY))
    check("end identity",AK.sample(Timeline.T_END).is_equal_approx(Transform3D.IDENTITY))
    for p in AK.PROFILE:
        var start:float=p.at-p.duration*p.attack*.5
        var finish:float=start+p.duration
        for t in [start,start+p.duration*p.attack,finish]:
            var left:=Motion.pulse(t-.00001,p.at,p.duration,p.attack,p.rebound)
            var right:=Motion.pulse(t+.00001,p.at,p.duration,p.attack,p.rebound)
            check("pulse C1 boundary",absf(left-right)<0.00001)
    for drive in [0.55,0.8,1.0,1.35,1.65,3.0]:
        check("stroke endpoints",Motion.progress(-1,drive)==0.0 and Motion.progress(2,drive)==1.0)
        var previous:=0.0
        for i in 1001:
            var value:=Motion.progress(float(i)/1000.0,drive)
            check("stroke bounded monotonic",value>=previous and value>=0.0 and value<=1.0)
            previous=value
    check("seat delayed drive",Motion.progress(.5,1.65)<Motion.progress(.5,1.0))
    check("clear early drive",Motion.progress(.5,.8)>Motion.progress(.5,1.0))
    var max_move:=0.0
    var max_angle:=0.0
    for i in 2801:
        var t:=float(i)/1000.0
        var xf:=AK.sample(t)
        max_move=maxf(max_move,xf.origin.length())
        max_angle=maxf(max_angle,xf.basis.get_rotation_quaternion().get_angle())
        check("finite bounded",xf.origin.is_finite() and xf.origin.length()<.012 and xf.basis.get_rotation_quaternion().get_angle()<deg_to_rad(3.0))
        # Random-access sampling, including rewinding, must not depend on prior evaluation.
        AK.sample(Timeline.T_END-t)
        check("seek rewind repeat deterministic",xf.is_equal_approx(AK.sample(t)))
    check("zero strength reaction identity",AK.sample(Timeline.T_SEAT,0.0).is_equal_approx(Transform3D.IDENTITY))
    check("zero strength hold identity",AK.hold(2.0,0,0,0.0).is_equal_approx(Transform3D.IDENTITY))
    check("hold startup identity",AK.hold(0,0,0).is_equal_approx(Transform3D.IDENTITY))
    for at in [0.0,0.5,1.0]:
        var a:=Motion.damped_wave(at-0.000001,0.0,0.5)
        var b:=Motion.damped_wave(at+0.000001,0.0,0.5)
        check("damped endpoint continuity",absf(a-b)<0.00001)
    var hold_move:=0.0
    var hold_angle:=0.0
    for i in 1501:
        var clock:=float(i)/100.0
        var hip:=AK.hold(clock,0,0)
        var ads:=AK.hold(clock,1,0)
        hold_move=maxf(hold_move,hip.origin.length())
        hold_angle=maxf(hold_angle,hip.basis.get_rotation_quaternion().get_angle())
        check("hold bounds",hip.origin.is_finite() and hip.origin.length()<.005 and hip.basis.get_rotation_quaternion().get_angle()<deg_to_rad(2.0))
        check("ads attenuation",ads.origin.length()<=hip.origin.length()*0.121+0.000001)
    var report={"checks":checks,"failed":failures.size(),"failures":failures,"max_move_mm":max_move*1000,"max_angle_deg":rad_to_deg(max_angle),"hold_max_move_mm":hold_move*1000,"hold_max_angle_deg":rad_to_deg(hold_angle),"preset":"stronger preview, reaction_gain=3, strength=1","scope":"pure motion curves only; not visual acceptance"}
    var path:=OS.get_environment("CQB_ACTION_MOTION_REPORT")
    if not path.is_empty():FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
    print("FPS_ACTION_MOTION_DONE ",JSON.stringify(report))
    quit(0 if failures.is_empty() else 1)
