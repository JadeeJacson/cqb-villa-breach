extends Node3D
## Full-checkout-only real asset/adapter test. NOT run by the isolated component runner.
const Rig=preload("res://scripts/characters/locomotion/gameplay_rig.gd")
const Solver=preload("res://scripts/characters/hold/pose_solver.gd")
const Budget=preload("res://scripts/characters/locomotion/character_update_budget.gd")
const Perf=preload("res://scripts/characters/locomotion/character_perf.gd")
var checks:=0
var failures:=0
func check(value:bool,label:String) -> void:
    checks+=1
    if not value:failures+=1;print("FAIL ",label)
func make_actor(label:String,x:float):
    var body:=CharacterBody3D.new();body.name=label;body.position=Vector3(x,0,40);body.collision_layer=8;body.collision_mask=1
    var capsule:=CollisionShape3D.new();var shape:=CapsuleShape3D.new();shape.height=1.75;shape.radius=.32;capsule.shape=shape;capsule.position.y=.875
    body.add_child(capsule);add_child(body)
    var rig=Rig.new();body.add_child(rig)
    var mats:Dictionary={}
    for name:String in ["cloth","skin","vest","helmet","boots"]:mats[name]=StandardMaterial3D.new()
    rig.build(mats)
    return rig
func _ready() -> void:
    var world_body:=StaticBody3D.new();var collider:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=Vector3(100,.2,100)
    collider.shape=shape;collider.position.y=-.1;world_body.add_child(collider);add_child(world_body)
    var camera:=Camera3D.new();add_child(camera);camera.position=Vector3(0,2,38);camera.look_at(Vector3(0,1,40));camera.current=true
    var reference=make_actor("Reference",-1);var optimized=make_actor("Optimized",1)
    if not is_instance_valid(reference.actor) or not is_instance_valid(optimized.actor):
        check(false,"real assets loaded");_finish();return
    for tick in 4:
        await get_tree().physics_frame
        for rig in [reference,optimized]:
            rig.get_parent().velocity=Vector3(0,-.1,0);rig.get_parent().move_and_slide()
    check(reference.get_parent().is_on_floor() and optimized.get_parent().is_on_floor(),"real floor contact fixture")
    # Same clips/inputs. Compare actual production skeletons, not only solver fixture.
    for tick in 120:
        Solver.batched_limbs=false;Budget.enabled=false;reference.update(1.0/60.0,0.0)
        Solver.batched_limbs=true;Budget.enabled=true;optimized.update(1.0/60.0,0.0)
        var a:Skeleton3D=reference.actor.skeleton;var b:Skeleton3D=optimized.actor.skeleton
        check(a.get_bone_count()==b.get_bone_count(),"same real skeleton topology")
        for i in a.get_bone_count():
            var x:=a.get_bone_global_pose(i);var y:=b.get_bone_global_pose(i)
            check(x.origin.distance_to(y.origin)<.0001 and x.basis.is_equal_approx(y.basis),"production idle equivalence "+str(tick)+"/"+str(i))
    check(optimized._update_budget.skipped==0,"visible production actor full rate")
    # No animation-LOD entry without a current camera.
    camera.current=false
    check(optimized._presentation_tier(optimized.get_parent(),0.0)==0,"no camera stays full rate")
    camera.current=true;camera.position=Vector3(0,2,0);camera.look_at(Vector3(0,2,-1))
    check(optimized._presentation_tier(optimized.get_parent(),0.0)==1,"far offscreen actor enters conservative tier")
    var old_skips:int=optimized._update_budget.skipped
    for tick in 180:optimized.update(1.0/60.0,0.0)
    check(optimized._update_budget.skipped>old_skips,"production rig actually uses schedule")
    # State event must not absorb idle time debt or skip a release transition.
    optimized.begin_surrender(false)
    optimized.update(1.0/60.0,0.0)
    check(optimized.restraint.clock<.02,"surrender starts on current tick, not idle debt")
    for tick in 300:optimized.update(1.0/60.0,0.0)
    check(optimized.restraint.phase()=="surrender_hold","complete surrender timeline while offscreen")
    optimized.begin_cuff(false)
    for tick in 180:optimized.update(1.0/60.0,0.0)
    check(optimized.restraint.phase()=="cuffed_hold","complete cuff transition before sleep")
    check(optimized._update_budget.skipped>old_skips,"stable bound path remains schedulable")
    optimized.cancel_restraint();optimized.update(1.0/60.0,0.0)
    check(optimized.restraint.mode=="none","state change wakes stable bound actor")
    optimized.get_parent().velocity=Vector3(0,0,-.5) # Speed and actual body velocity must agree.
    Perf.enabled=true;Perf.reset();optimized.update(1.0/60.0,.5)
    check(Perf.snapshot().has("ports_hitboxes") and Perf.snapshot().has("death_capture"),"production CPU stages wired")
    Perf.enabled=false
    Solver.batched_limbs=true;Budget.enabled=true
    _finish()
func _finish() -> void:
    print("CHARACTER_PRODUCTION_PERF_DONE checks=",checks," failures=",failures)
    get_tree().quit(1 if failures else 0)
