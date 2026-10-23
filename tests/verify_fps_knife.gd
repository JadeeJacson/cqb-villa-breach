extends SceneTree
const Machine=preload("res://scripts/fps/core/fps_state_machine.gd")
const Profile=preload("res://scripts/fps/knife/fps_knife_profile.gd")
const View=preload("res://scripts/fps/knife/fps_knife_view.gd")
const Strike=preload("res://scripts/weapons/knife_strike.gd")
var checks=0
var failed=0
func check(ok:bool,label:String) -> void:
    checks+=1
    if not ok:failed+=1;push_error(label)
func _initialize() -> void:call_deferred("run")
func machine():return Machine.new(Profile.make(),7)
func run() -> void:
    var expected=[]
    for fps in [4,15,30,60,144,240]:
        var sm=machine();var weak=weakref(sm);var hits=[];var forbidden=[]
        sm.event_emitted.connect(func(n,d):
            if n==&"marker" and d.marker==&"knife_hit":
                hits.append([d.stage,d.tick]);weak.get_ref().request(&"melee")
            if n in [&"shot",&"dry_fire",&"reload_commit"]:forbidden.append(n))
        check(sm.request(&"melee"),"start")
        for f in fps*3:sm.step(1.0/fps,{"on_floor":true})
        check(hits.size()==3,"three hits at %d FPS: %s"%[fps,hits])
        check(forbidden.is_empty(),"no bullets/dry fire/reload")
        check(sm.snapshot().combo_stage==0,"combo returns idle")
        if expected.is_empty():expected=hits.duplicate(true)
        else:check(hits==expected,"fixed contact ticks at %d"%fps)
    var held=machine();var held_hits=[]
    held.event_emitted.connect(func(n,d):
        if n==&"marker":held_hits.append(d))
    for f in 240:held.step(1.0/120,{"fire":true,"ads":true})
    check(held_hits.size()==1,"hold does not auto loop")
    check(held.ads==0,"no knife ADS zoom")
    check(not held.request(&"reload"),"no knife reload")
    var early=machine();early.request(&"melee")
    check(not early.request(&"melee"),"early click not buffered")
    early.step(.7,{})
    check(early.snapshot().combo_stage==0,"early spam cannot chain")
    for reason in ["switch","death"]:
        var sm=machine();var hits=[]
        sm.event_emitted.connect(func(n,d):
            if n==&"marker":hits.append(d))
        sm.request(&"melee");sm.step(.10,{})
        if reason=="death":sm.die()
        else:check(sm.request(&"switch",1),"switch interrupts knife windup")
        sm.step(1.0,{})
        check(hits.is_empty(),"cancel has no phantom contact: "+reason)
    # Real Godot physics, not a pre-canned hit return.
    var world=Node3D.new();root.add_child(world)
    var person=Node3D.new();world.add_child(person)
    var target=StaticBody3D.new();target.collision_layer=64;target.set_meta("target",person)
    var shape=CollisionShape3D.new();var box=BoxShape3D.new();box.size=Vector3(.6,.6,.2);shape.shape=box
    target.add_child(shape);target.position=Vector3(0,0,-1.1);world.add_child(target)
    await physics_frame;await physics_frame
    var strike=Strike.new();var exclude:Array[RID]=[]
    var hit=strike.resolve(world.get_world_3d().direct_space_state,Transform3D.IDENTITY,exclude,1,"one")
    check(not hit.is_empty() and hit.target==person,"physics target in range")
    check(strike.resolve(world.get_world_3d().direct_space_state,Transform3D.IDENTITY,exclude,1,"one").is_empty(),"duplicate token ignored")
    target.position.z=-2.0;await physics_frame;await physics_frame
    check(strike.resolve(world.get_world_3d().direct_space_state,Transform3D.IDENTITY,exclude,1,"far").is_empty(),"out of reach")
    target.position.z=-1.1
    var wall=StaticBody3D.new();wall.collision_layer=1
    var ws=CollisionShape3D.new();var wb=BoxShape3D.new();wb.size=Vector3(1,1,.1);ws.shape=wb
    wall.add_child(ws);wall.position=Vector3(0,0,-.5);world.add_child(wall)
    await physics_frame;await physics_frame
    check(strike.resolve(world.get_world_3d().direct_space_state,Transform3D.IDENTITY,exclude,3,"wall").is_empty(),"wall prevents damage")
    wall.queue_free();await physics_frame;await physics_frame
    check(not strike.resolve(world.get_world_3d().direct_space_state,Transform3D.IDENTITY,exclude,3,"third").is_empty(),"third contact works")
    var view=View.new();world.add_child(view)
    check(view.failure.is_empty(),"knife V4 view imports")
    var max_error=0.0
    for stage in [1,2,3]:
        for i in 61:
            view.sync_state(1.0/60,{"action":6,"action_p":i/60.0,"combo_stage":stage},0)
            for side in ["L","R"]:max_error=maxf(max_error,float(view.contact_error[side]))
            for b in view.skeleton.get_bone_count():
                check(view.skeleton.get_bone_pose_position(b).is_equal_approx(view.baseline_positions[b]),"unchanged bone origin")
                check(view.skeleton.get_bone_pose_scale(b).is_equal_approx(view.baseline_scales[b]),"unchanged bone scale")
    check(view.solver_failures.is_empty(),"IK convergence: "+str(view.solver_failures))
    check(max_error<.004,"wrist target error <4 mm: "+str(max_error))
    print("KNIFE_CHECKS=",checks," FAILED=",failed," MAX_WRIST_MM=",max_error*1000," CONTACT_TICKS=",expected)
    world.queue_free();await process_frame;quit(1 if failed else 0)
