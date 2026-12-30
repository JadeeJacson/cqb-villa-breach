extends SceneTree
const View=preload("res://scripts/fps/ak/fps_ak_reload_view.gd")
var checks:=0
var failures:Array[String]=[]
var metrics:={}
var view
func _initialize() -> void:call_deferred("run")
func check(label:String,ok:bool) -> void:
    checks+=1
    if not ok:failures.append(label)
func run() -> void:
    var eye=Node3D.new();eye.position=Vector3(0,1.62,0);root.add_child(eye)
    view=View.new();view.automatic=false;eye.add_child(view)
    check("ready",view.failure.is_empty())
    view.reset_demo();view.sample(0)
    var reference:=Transform3D.IDENTITY
    for hz in [1,4,10,30,60,144]:
        view.reset_demo();view.sample(0)
        for i in hz:view.advance(1.0/float(hz))
        check("hold real-time clock",absf(view.motion_clock-1.0)<0.00001)
        if hz==1:reference=view.weapon.transform
        check("hold partition-independent pose",reference.is_equal_approx(view.weapon.transform))
        check("hold R contact",view.contact_error.R<.001)
        check("hold L contact",view.contact_error.L<.001)
    for hz in [1,4,10,20,30,60]:
        view.reset_demo();view.event_log.clear();view.sample(0);view.request_reload()
        for i in hz*3:view.advance(1.0/float(hz))
        check("real clock including endpoint overrun",absf(view.motion_clock-3.0)<.00001)
        check("five events",view.event_log.size()==5)
        for e in view.event_log:
            check("marker uses exact real clock not frame end",absf(float(e.motion_clock)-float(e.t))<.00001)
        check("inventory conserved",view.rules.total_rounds()==73)
    view.reset_demo();view.advance(1.0)
    var before:Transform3D=view.weapon.transform
    var clock:float=view.motion_clock
    view.paused=true;view.advance(1.0)
    check("pause freezes clock",is_equal_approx(view.motion_clock,clock))
    check("pause freezes pose",view.weapon.transform.is_equal_approx(before))
    view.paused=false;view.advance(-1.0)
    check("negative dt ignored",is_equal_approx(view.motion_clock,clock))
    view.reset_demo();view.sample(0);view.request_reload();view.advance(1.0)
    check("cancel before hook",view.cancel_reload().ok)
    view.advance(1.0)
    check("reverse retains forward real clock",is_equal_approx(view.motion_clock,2.0))
    check("reverse restores total",view.rules.total_rounds()==73)
    var reverse_events:=0
    for e in view.event_log:
        if e.event=="mag_return":
            reverse_events+=1
            check("inverse marker real clock",absf(float(e.motion_clock)-1.66)<.0001)
    check("inverse marker exists",reverse_events==1)
    check("no IK failures",view.solver_failures.is_empty())
    check("no request failures",view.request_failures.is_empty())
    var report={"checks":checks,"failed":failures.size(),"failures":failures,"scope":"view clock, marker substeps, hold contact, pause/reset/cancel at stronger default preset"}
    var path:=OS.get_environment("CQB_MOTION_CLOCK_REPORT")
    if not path.is_empty():FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
    print("FPS_MOTION_CLOCK_DONE ",JSON.stringify(report));quit(0 if failures.is_empty() else 1)
