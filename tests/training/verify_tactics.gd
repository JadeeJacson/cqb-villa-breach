extends SceneTree
const Tactics = preload("res://scripts/flow/training_tactics.gd")
var checks := 0
var failed := 0
func check(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("[FAIL] ",label)
func _initialize() -> void:
    var progress := Tactics.new()
    check(progress.done(),"unstarted lesson inactive")
    check(not progress.observe(true,-1.0,false,true),"unstarted input cannot award completion")
    for night in [false,true]:
        for light in [false,true]:
            progress.begin(night,light)
            check(progress.step == Tactics.Step.CROUCH,"begin resets progress")
            check(not progress.observe(false,-1.0,not night,not light),"out-of-order actions cannot skip crouch")
            check(progress.observe(true,1.0,night,light) and progress.step == Tactics.Step.LEAN_LEFT,"only one step advances")
            check(not progress.observe(true,0.0,night,light),"left lean requires actual stance")
            check(not progress.observe(true,-0.74,night,light),"left lean threshold enforced")
            check(progress.observe(true,-0.75,night,light),"left lean threshold accepted")
            check(not progress.observe(true,-1.0,night,light),"wrong-side lean rejected")
            check(progress.observe(true,0.75,night,light),"right lean accepted")
            check(not progress.observe(false,0.0,night,not light),"light cannot satisfy night lesson")
            check(progress.observe(false,0.0,not night,light),"night changed from entry state")
            check(not progress.observe(false,0.0,not night,light),"night change cannot satisfy restoration")
            check(progress.observe(false,0.0,night,light),"night restored to entry state")
            check(not progress.observe(false,0.0,night,light),"light needs real change")
            check(progress.observe(false,0.0,night,not light),"light changed from entry state")
            check(not progress.observe(false,0.0,night,not light),"light needs restoration")
            check(progress.observe(false,0.0,night,light) and progress.done(),"full lesson completes with entry light/night restored")
            check(not progress.observe(true,-1.0,not night,not light),"finished lesson cannot advance again")
    for lean in [NAN,INF,-INF,-1.1,1.1]:
        progress.begin(false,true)
        check(not progress.observe(true,lean,false,true) and progress.step == Tactics.Step.CROUCH,"invalid observation leaves progress atomic")
    progress.begin(false,true)
    var text := progress.instruction({"crouch":"Custom-C","lean_left":"Custom-L"})
    check(text.contains("Custom-C") and text.contains("1/7"),"bound crouch key shown")
    progress.observe(true,0.0,false,true)
    check(progress.instruction({"lean_left":"Custom-L"}).contains("Custom-L"),"bound lean key shown")
    progress.begin(false,true)
    check(progress.step == Tactics.Step.CROUCH,"restart clears partial progress")
    print("TRAINING-TACTICS checks=",checks," failed=",failed)
    quit(1 if failed else 0)
