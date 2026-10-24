extends SceneTree
const Budget=preload("res://scripts/characters/locomotion/character_update_budget.gd")
const Ground=preload("res://scripts/characters/locomotion/character_ground_cache.gd")
const Perf=preload("res://scripts/characters/locomotion/character_perf.gd")
const Handoff=preload("res://scripts/characters/actions/death_handoff.gd")
var checks:=0
var failures:=0
func check(value:bool,label:String) -> void:
    checks+=1
    if not value:failures+=1;print("FAIL ",label)
func _initialize() -> void:_run.call_deferred()
func _run() -> void:
    _budget_checks();_perf_checks();_handoff_checks()
    await _ground_checks()
    print("CHARACTER_COMPONENT_CHECKS_DONE checks=",checks," failures=",failures)
    quit(1 if failures else 0)
func _budget_checks() -> void:
    Budget.enabled=true;Budget.lod_enabled=true
    var near:=Budget.new();var far:=Budget.new();var bound:=Budget.new()
    var near_total:=0.0;var far_total:=0.0;var bound_total:=0.0
    for frame in 600:
        near_total+=near.step(1.0/60.0,1,Transform3D.IDENTITY,true,0)
        far_total+=far.step(1.0/60.0,1,Transform3D.IDENTITY,true,1)
        bound_total+=bound.step(1.0/60.0,1,Transform3D.IDENTITY,true,2)
    check(near.skipped==0 and near.evaluated==600,"visible/near full rate")
    check(far.skipped>400 and far.evaluated>140,"far stationary reduced only after settle")
    check(bound.skipped>500,"stable bound pose sleeps")
    check(absf(near_total-10.0)<.00001,"near time conserved")
    check(absf(far_total-10.0)<.067,"far time debt bounded")
    check(absf(bound_total-10.0)<.251,"bound time debt bounded")
    var event:=far.step(1.0/60.0,2,Transform3D.IDENTITY,true,1)
    check(is_equal_approx(event,1.0/60.0),"event wakes same tick, no pre-event clock debt")
    check(far.step(0,2,Transform3D.IDENTITY,true,1)==0,"pause does not age schedule")
    check(far.step(-1,2,Transform3D.IDENTITY,true,1)==0,"invalid delta rejected")
    for i in 90:far.step(1.0/60.0,2,Transform3D.IDENTITY,true,1)
    check(far.step(1.0/60.0,2,Transform3D(Basis.IDENTITY,Vector3(.001,0,0)),true,1)>0,"root motion wakes immediately")
    for i in 90:far.step(1.0/60.0,3,Transform3D.IDENTITY,true,1)
    check(far.step(1.0/60.0,3,Transform3D.IDENTITY,true,0)>0,"camera reveals pose immediately")
    var moving:=Budget.new()
    for i in 120:check(moving.step(1.0/60.0,1,Transform3D.IDENTITY,false,1)>0,"moving/combat/action never skipped "+str(i))
    Budget.lod_enabled=false
    var disabled:=Budget.new()
    for i in 120:check(disabled.step(1.0/60.0,1,Transform3D.IDENTITY,true,1)>0,"LOD opt-out full rate "+str(i))
    Budget.enabled=false
    for i in 90:check(bound.step(1.0/60.0,1,Transform3D.IDENTITY,true,2)>0,"reference switch disables stable sleep "+str(i))
    Budget.enabled=true;Budget.lod_enabled=true
func _perf_checks() -> void:
    Perf.enabled=false;Perf.reset();Perf.note("off",9);check(Perf.snapshot().is_empty(),"disabled profiler stores nothing")
    check(Perf.start()==0,"disabled profiler avoids clock read")
    Perf.enabled=true;Perf.note("phase",12);Perf.note("phase",8)
    var data:=Perf.snapshot()
    check(data.phase.samples==2 and data.phase.total_us==20 and data.phase.max_us==12,"CPU aggregate semantics")
    data.phase.total_us=999
    check(Perf.snapshot().phase.total_us==20,"snapshot isolation")
    Perf.reset();check(Perf.snapshot().is_empty(),"reset starts independent sample window")
    Perf.enabled=false
func _handoff_checks() -> void:
    var sk:=Skeleton3D.new()
    for name:String in Handoff.SEGMENTS:sk.add_bone(name)
    var h:=Handoff.new()
    var buffers:Array=[h.previous,h.current,h._scratch]
    check(not is_same(buffers[0],buffers[1]) and not is_same(buffers[0],buffers[2]),"three independently owned buffers")
    check(not h.capture(sk,Vector3.ZERO,0),"zero dt rejected")
    for tick in 300:
        sk.set_bone_pose_position(0,Vector3(float(tick)/60.0,0,0))
        sk.force_update_all_bone_transforms()
        check(h.capture(sk,Vector3.RIGHT,1.0/60.0),"valid capture "+str(tick))
        check(is_same(h.current,buffers[0]) or is_same(h.current,buffers[1]) or is_same(h.current,buffers[2]),"capture reuses owned buffer "+str(tick))
    check(h.ready and h.capture_count==300,"handoff ready after consecutive samples")
    var context:Dictionary=h.make_context(Vector3.RIGHT,Vector3.ZERO,Vector3.FORWARD,2.4,"torso",false,7)
    check(context.bone_motion.pelvis.distance_to(Vector3.RIGHT)<.0001,"native motion velocity retained")
    check(h.mark_presented(context.handoff_serial),"one-shot accepted")
    check(h.make_context(Vector3.RIGHT,Vector3.ZERO,Vector3.FORWARD,2.4,"torso",false,7).is_empty(),"consumed handoff not duplicated")
    var before:=h.current.duplicate()
    check(not h.capture(sk,Vector3(INF,0,0),.01),"invalid sample rejected")
    check(h.current==before,"invalid capture leaves last valid sample intact")
    var replacement:=Skeleton3D.new()
    for name:String in Handoff.SEGMENTS:replacement.add_bone(name)
    check(h.capture(replacement,Vector3.ZERO,.01) and not h.ready,"replacement skeleton resets motion stream")
    h.reset();check(not h.ready and h.capture_count==0,"reset clears readiness")
    sk.free();replacement.free()
func _ground_checks() -> void:
    var world:=Node3D.new();root.add_child(world)
    var floor_body:=StaticBody3D.new();world.add_child(floor_body)
    var collision:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(10,.2,10)
    collision.shape=box;collision.position.y=-.1;floor_body.add_child(collision)
    await physics_frame;await physics_frame
    var at:=Vector3(0,.1,0)
    var query:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.35,at-Vector3.UP*.55,1)
    var hit:=world.get_world_3d().direct_space_state.intersect_ray(query)
    check(not hit.is_empty(),"actual native static-floor ray fixture")
    if hit.is_empty():world.free();return
    var c:=Ground.new()
    c.store("L",hit,at,Transform3D.IDENTITY,0,.2)
    check(not c.read("L",at,Transform3D.IDENTITY,.01,true).is_empty(),"reuse stationary flat support")
    check(c.read("L",at,Transform3D.IDENTITY,.01,false).is_empty(),"moving foot never reuses support")
    check(c.read("L",at,Transform3D.IDENTITY,.21,true).is_empty(),"TTL expiration")
    c.store("L",hit,at,Transform3D.IDENTITY,0,.2)
    check(c.read("L",at+Vector3.RIGHT*.001,Transform3D.IDENTITY,.01,true).is_empty(),"horizontal footprint change probes again")
    c.store("L",hit,at,Transform3D.IDENTITY,0,.2);box.size.y=.3
    check(c.read("L",at,Transform3D.IDENTITY,.01,true).is_empty(),"shape edits invalidate without transform change")
    c.store("L",hit,at,Transform3D.IDENTITY,0,.2);collision.position.y+=.01
    check(c.read("L",at,Transform3D.IDENTITY,.01,true).is_empty(),"moving support invalidates immediately")
    c.store("L",hit,at,Transform3D.IDENTITY,0,.2);collision.disabled=true
    check(c.read("L",at,Transform3D.IDENTITY,.01,true).is_empty(),"disabled collision invalidates")
    collision.disabled=false
    c.store("L",hit,at,Transform3D.IDENTITY,0,.2)
    check(c.read("L",at,Transform3D(Basis.IDENTITY,Vector3.RIGHT),.01,true).is_empty(),"character root change invalidates")
    var slope:Dictionary=hit.duplicate();slope.normal=Vector3(.2,.98,0).normalized()
    c.store("R",slope,at,Transform3D.IDENTITY,0,.2)
    check(c.read("R",at,Transform3D.IDENTITY,.01,true).is_empty(),"sloped support never cached")
    c.store("L",hit,at,Transform3D.IDENTITY,0,.2);floor_body.free();hit.clear();query=null
    check(c.read("L",at,Transform3D.IDENTITY,.01,true).is_empty(),"removed support does not remain alive in cache")
    world.free()
