extends Node3D
## Actual-role 8/16/24 same-physics-frame deaths. CPU timings are not GPU/FPS acceptance.
const Perf=preload("res://scripts/characters/locomotion/character_perf.gd")
var checks:=0
var failures:=0
func expect(value:bool,label:String)->void:
    checks+=1
    if not value:failures+=1;push_error(label)
func _ready()->void:run.call_deferred()
func run()->void:
    for count in [8,16,24]:
        var world:=Node3D.new();add_child(world);Effects.level_root=world
        var floor_body:=StaticBody3D.new();floor_body.collision_layer=1
        var collision:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(80,.2,80)
        collision.shape=box;collision.position.y=-.1;floor_body.add_child(collision);world.add_child(floor_body)
        var camera:=Camera3D.new();camera.position=Vector3(0,8,20);world.add_child(camera);camera.look_at(Vector3(0,1,0));camera.current=true
        var actors:Array[CharacterBody3D]=[];var owned:Array[WeakRef]=[];var build_start:=Time.get_ticks_usec()
        for i in count:
            var actor:CharacterBody3D=Enemy.new() if i%3==0 else (Hostage.new() if i%3==1 else Buddy.new())
            actor.position=Vector3((i%6-3)*3.0,0,(i/6)*3.0);world.add_child(actor)
            actor.set_process(false);actor.set_physics_process(false);actors.append(actor)
        var build_us:=Time.get_ticks_usec()-build_start
        for frame in 8:
            await get_tree().physics_frame
            for actor in actors:
                actor.velocity=Vector3(0,-.1,0);actor.move_and_slide();actor._rig.update(1.0/60.0,0.0)
        Perf.enabled=true;Perf.reset()
        var update_times:Array[int]=[]
        for frame in 30:
            await get_tree().physics_frame
            var began:=Time.get_ticks_usec()
            for actor in actors:actor._rig.update(1.0/60.0,0.0)
            update_times.append(Time.get_ticks_usec()-began)
        var phase_cpu:=Perf.snapshot();Perf.enabled=false
        var death_times:Array[int]=[];var frame_id:=Engine.get_physics_frames();var all_same_frame:=true
        for actor in actors:
            var began:=Time.get_ticks_usec()
            if actor is Buddy:actor._die()
            else:actor._die(false)
            death_times.append(Time.get_ticks_usec()-began)
            all_same_frame=all_same_frame and Engine.get_physics_frames()==frame_id
            expect(actor._rig.death_presenter.started and actor._rig.death_handoff.consumed(),"real role presenter and one-shot P5 ownership")
            for node in [actor._rig.actor,actor._rig.death_aftermath,actor._rig.death_audio,actor._rig.death_presenter.dropped_weapon]:
                if is_instance_valid(node):owned.append(weakref(node))
        var registry=actors[-1]._rig.death_registry
        expect(all_same_frame,"all lethal calls execute in one physics frame")
        expect(registry.max_corpses==12 and registry.entries.size()==mini(count,12),"unchanged corpse cap obeyed on burst")
        var max_active:=0;var finite:=true
        for frame in 240:
            await get_tree().physics_frame
            max_active=maxi(max_active,int(registry.snapshot().active))
            for actor in actors:
                if is_instance_valid(actor._rig.actor):
                    var sk:Skeleton3D=actor._rig.actor.skeleton
                    for bone in sk.get_bone_count():finite=finite and sk.get_bone_global_pose(bone).is_finite()
        expect(max_active<=12,"hard physical activity cap respected")
        expect(finite,"all retained actual skeleton transforms finite")
        registry.clear_all()
        for frame in 3:await get_tree().physics_frame
        var remaining:=0
        for ref in owned:
            if is_instance_valid(ref.get_ref()):remaining+=1
        expect(remaining==0 and registry.entries.is_empty(),"complete kit clears without orphan resources")
        var alive_rules:=true
        for actor in actors:
            alive_rules=alive_rules and is_instance_valid(actor) and actor._rig.actor==null
            actor._physics_process(1.0/60.0)
        expect(alive_rules,"authoritative dead roles survive corpse retirement")
        print("PRODUCTION_BURST_CASE ",JSON.stringify({"count":count,"build_cpu_us":build_us,"live_update_cpu_us":update_times,"live_stage_cpu":phase_cpu,"lethal_call_cpu_us":death_times,"max_active_observed":max_active,"scope":"headless Linux CPU, actual roles, not target GPU/FPS"}))
        world.queue_free();await get_tree().physics_frame;await get_tree().physics_frame
    print("PRODUCTION_BURST_DONE checks=%d failures=%d"%[checks,failures]);AudioManager.request_quit(failures)
