extends Node3D
## Run the DEFAULT 120s registry policy through actual fixed physics frames.
## No manual tick, reduced TTL, capacity eviction or explicit clear used for success.
var checks:=0
var failures:=0
var retired:Array[Dictionary]=[]
func expect(value:bool,label:String)->void:
    checks+=1
    if not value:failures+=1;push_error(label)
    print("PRODUCTION_EXPIRY ",label,": ",value)
func _ready()->void:run.call_deferred()
func run()->void:
    Effects.level_root=self
    var floor_body:=StaticBody3D.new();floor_body.collision_layer=1
    var collision:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(30,.2,30)
    collision.shape=box;collision.position.y=-.1;floor_body.add_child(collision);add_child(floor_body)
    await get_tree().physics_frame
    var actors:Array[CharacterBody3D]=[Enemy.new(),Hostage.new(),Buddy.new()]
    var owned:Array[WeakRef]=[]
    for i in actors.size():
        var actor:=actors[i];actor.position=Vector3((i-1)*4,0,0);add_child(actor)
        actor.set_process(false);actor.set_physics_process(false)
        for warm in 4:actor._rig.update(1.0/60.0,0.0)
        if actor is Enemy:actor._die(false)
        elif actor is Hostage:actor._die(false)
        else:actor._die()
        expect(actor._rig.death_presenter.started,"real role uses presenter "+str(i))
        for node in [actor._rig.actor,actor._rig.death_aftermath,actor._rig.death_audio,actor._rig.death_presenter.dropped_weapon]:
            if is_instance_valid(node):owned.append(weakref(node))
    var registry=actors[0]._rig.death_registry
    registry.retired.connect(func(id:int,reason:String):retired.append({"id":id,"reason":reason}))
    expect(registry.entries.size()==3 and registry.lifetime_seconds==120.0,"all roles share unchanged default120s policy")
    var start_frame:=Engine.get_physics_frames()
    for frame in 7140:await get_tree().physics_frame
    expect(Engine.get_physics_frames()-start_frame>=7140,"119 seconds of actual fixed physics elapsed")
    expect(registry.entries.size()==3 and retired.is_empty(),"no premature corpse retirement before120s")
    for actor in actors:expect(is_instance_valid(actor._rig.actor),"each skin survives119s")
    for frame in 90:await get_tree().physics_frame
    expect(registry.entries.is_empty() and retired.size()==3,"all roles naturally expire after120s")
    var expired_only:=true
    for row in retired:expired_only=expired_only and row.reason=="expired"
    expect(expired_only,"retirement reason is expired, not capacity/reset/manual")
    var remaining:=0
    for ref in owned:
        if is_instance_valid(ref.get_ref()):remaining+=1
    expect(remaining==0,"skin weapon aftermath and observer weak references all cleared")
    for actor in actors:
        expect(is_instance_valid(actor) and actor._rig.actor==null and not actor._rig.visible,"mission actor survives visual expiration")
        actor._physics_process(1.0/60.0)
    print("PRODUCTION_DEATH_EXPIRY_DONE checks=%d failures=%d elapsed_physics_frames=%d"%[checks,failures,Engine.get_physics_frames()-start_frame])
    AudioManager.request_quit(failures)
