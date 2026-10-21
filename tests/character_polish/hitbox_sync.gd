extends Node3D
var checks:=0
var failed:=0
func ok(good:bool,label:String) -> void:
    checks+=1
    if not good:failed+=1
    print("SYNC ","OK " if good else "FAIL ",label)
func _ready() -> void:run.call_deferred()
func run() -> void:
    Effects.level_root=self
    var p:=Player.new();p.position=Vector3(50,0,50);add_child(p);p.set_physics_process(false);p.set_process(false)
    var e:=Enemy.new();e.name="SyncSubject";add_child(e);e.set_physics_process(false);e.set_process(false)
    var w:=Weapon.new();add_child(w);w.data=WeaponData.make("ar15");w._player=p
    var head:Area3D=e.get_meta("hitboxes")[0]
    for i in 3:await get_tree().physics_frame
    var misses:=0
    for i in 16:
        # Immediate animation/turn/translation before hitscan, with NO render
        # or physics yield to accidentally hide stale collision transforms.
        e.position=Vector3(float(i%4)*.7,24,float(i/4)*.4)
        e.rotation.y=float(i%4)*PI/2
        e.state=Enemy.State.PATROL;e.hp=1000;e.surrendered=false
        e._rig.cancel_restraint();e._rig.set_pose_named("aim" if i%2 else "relaxed")
        for frame in 60:e._rig.update(1.0/60,0)
        var at:Vector3=(head.get_child(0) as CollisionShape3D).global_position
        var from:=at+e.global_basis*Vector3(0,0,-3)
        var q:=PhysicsRayQueryParameters3D.create(from,at,Hitboxes.LAYER)
        q.collide_with_areas=true;q.collide_with_bodies=false
        var hit:=get_world_3d().direct_space_state.intersect_ray(q)
        var right:bool=not hit.is_empty() and hit.collider.get_meta("target",null)==e
        ok(right,"same-tick native head hit after pose/root update "+str(i))
        if not right:misses+=1
        var before:=e.hp;w._fire_bullet(from,(at-from).normalized(),from)
        ok(e.hp<before,"real AR hitscan damages current native silhouette "+str(i))
    # Native muzzle/head sampling and collision flush must not expose a dead target.
    e._die(false)
    await get_tree().physics_frame
    ok(not e.is_protected_target() or e.is_dead,"death state remains authoritative")
    e.free();p.free();w.free();Effects.level_root=null
    print("[HITBOX-SYNC] checks=%d failed=%d misses=%d"%[checks,failed,misses])
    AudioManager.request_quit(failed)
