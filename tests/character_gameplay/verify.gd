extends Node3D
var checks:=0
var failed:=0
func ok(value:bool,label:String) -> void:
    checks+=1
    if not value:failed+=1;push_error(label)
    print("CHECK ",label,": ",value)
func _ready() -> void:
    run.call_deferred()
func run() -> void:
    seed(20261020);Effects.level_root=self
    var enemy:=Enemy.new();add_child(enemy);enemy.set_process(false);enemy.set_physics_process(false)
    var buddy:=Buddy.new();buddy.position.x=3;add_child(buddy);buddy.set_process(false);buddy.set_physics_process(false)
    for body:CharacterBody3D in [enemy,buddy]:
        var rig=body._rig
        ok(rig.actor.movement_ready,"native loader")
        ok(rig.actor.skeleton.get_bone_count()==164,"164 deform bones")
        for row:Array in [[Vector3(0,0,-1.1),"walk_forward"],[Vector3(0,0,-2.55),"run_forward"],[Vector3(.85,0,0),"strafe_right"],[Vector3(-.85,0,0),"strafe_left"],[Vector3(0,0,.75),"walk_backward"],[Vector3(.7,0,-.7),"walk_forward_right"],[Vector3(-.7,0,.7),"walk_backward_left"]]:
            body.velocity=row[0];rig.crouch=0;rig.set_pose_named("relaxed")
            for i in 20:rig.update(1.0/60,body.velocity.length())
            ok(rig.movement==row[1],"actual local velocity "+row[1])
            ok(rig.joint("Head").global_position.distance_to(rig.actor.skeleton.to_global(rig.actor.PoseSolver.point(rig.actor.skeleton,"head")))<.001,"head port matches skin")
        body.rotation.y=PI*.5;body.velocity=body.global_basis*Vector3(0,0,-1.1);rig.update(.016,1.1)
        ok(rig.movement=="walk_forward","rotated local direction")
        body.rotation.y=0;rig.crouch=1;body.velocity=Vector3(.43,0,0);rig.update(.2,.43)
        ok(rig.movement=="crouch_right","crouch direction")
        body.velocity=Vector3.ZERO;rig.update(.2,0)
        ok(rig.movement=="crouch_idle","stop settles crouch")
        rig.set_pose_named("kneel");rig.update(.2,0)
        ok(rig.actor.current_clip=="kneel_hands_up","surrender pose")
        ok(not rig.actor.weapon_meshes[0].visible,"surrender hides native gun")
        rig.set_pose_named("cuffed");rig.update(.2,0)
        ok(rig.actor.current_clip=="cuffed_idle","arrest pose")
        rig.set_pose_named("aim");rig.crouch=0;rig.lean=.8;rig.aim_pitch=-20;rig.update(.2,0)
        ok(rig.actor.weapon_meshes[0].visible,"rearmed native gun")
        ok(rig.actor.animation_player.current_animation=="hold/ready_idle","rearm exits diagnostic animation")
        ok(rig._muzzle!=null,"muzzle recovered")
        var sk:Skeleton3D=rig.actor.skeleton
        var point:=sk.to_global(sk.get_bone_global_pose(sk.find_bone("wrist.R"))*rig._muzzle_in_hand)
        ok(rig._muzzle.global_position.distance_to(point)<.001,"muzzle matches authored prop")
    # Each bearing is exercised on both actual production character types.
    var rows:Array=[[Vector3(0,0,-1),"forward"],[Vector3(1,0,-1),"forward_right"],[Vector3(1,0,0),"right"],[Vector3(1,0,1),"backward_right"],[Vector3(0,0,1),"backward"],[Vector3(-1,0,1),"backward_left"],[Vector3(-1,0,0),"left"],[Vector3(-1,0,-1),"forward_left"]]
    for body:CharacterBody3D in [enemy,buddy]:
        var rig=body._rig
        for row:Array in rows:
            for low:bool in [false,true]:
                body.velocity=(row[0] as Vector3).normalized()*(.43 if low else 1.1)
                var before:=body.global_transform;var velocity:=body.velocity
                rig.crouch=1.0 if low else 0.0;rig.update(.2,velocity.length())
                var expected:=str("crouch_" if low else "walk_")+str(row[1])
                if not low and row[1] in ["left","right"]:expected="strafe_"+str(row[1])
                ok(rig.movement==expected,"eight bearings "+expected)
                ok(body.global_transform==before and body.velocity==velocity,"visual does not drive world motion")
    var floor_body:=StaticBody3D.new();floor_body.collision_layer=1
    var floor_shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(20,.2,20)
    floor_shape.shape=box;floor_shape.position.y=-.1;floor_body.add_child(floor_shape);add_child(floor_body)
    for i in 8:
        for body:CharacterBody3D in [enemy,buddy]:
            body.velocity=Vector3(0,-1,0);body.move_and_slide();body._rig.crouch=0;body._rig.update(1.0/60,0)
        await get_tree().physics_frame
    for body:CharacterBody3D in [enemy,buddy]:
        ok(body.is_on_floor(),"real collision-supported body")
        ok(body._rig.ground_contacts==2,"both native feet query physical support")
    floor_body.free()
    ok(enemy._rig.actor.animation_player.get_animation_library("move")==buddy._rig.actor.animation_player.get_animation_library("move"),"shared animation cache")

    var dropped:=enemy._drop_weapon_visual()
    ok(dropped!=null,"native dropped weapon exists without renderer")
    ok(dropped.get_child_count()>1,"native drop has mesh and collision")
    ok(not enemy._gun.visible,"drop preserves gameplay gun flag")
    dropped.free()
    enemy.free();buddy.free();Effects.level_root=null
    await get_tree().process_frame
    print("[CHARACTER-GAMEPLAY] checks=%d failed=%d"%[checks,failed])
    get_tree().quit(failed)
