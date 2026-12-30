extends Node3D
const S=preload("res://scripts/characters/hold/pose_solver.gd")
const FormalEnemy=preload("res://scripts/ai/villa_mission_enemy.gd")
const FormalBuddy=preload("res://scripts/ai/villa_mission_buddy.gd")
var checks:=0
var failed:=0
func ok(value:bool,label:String) -> void:
    checks+=1
    if not value:failed+=1
    print("TRANSITION ","OK " if value else "FAIL ",label)
func _ready() -> void:run.call_deferred()
func run() -> void:
    Effects.level_root=self
    var floor_body:=StaticBody3D.new();floor_body.collision_layer=1
    var cs:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(50,.2,50);cs.shape=box;cs.position.y=-.1;floor_body.add_child(cs);add_child(floor_body)
    await get_tree().physics_frame
    var roles:Array=[Enemy.new(),Buddy.new(),FormalEnemy.new(),FormalBuddy.new(),Hostage.new()]
    for idx in roles.size():
        var body:CharacterBody3D=roles[idx];body.name="MatrixRole"+str(idx);body.position.x=idx*3.0;add_child(body);body.set_process(false);body.set_physics_process(false)
        var rig=body._rig;var sk:Skeleton3D=rig.actor.skeleton
        if body is Hostage:
            body.rescue()
            for i in 140:rig.update(1.0/60,0)
        else:
            for i in 60:rig.update(1.0/60,0)
        var initial:=body.global_transform;var max_step:=0.0;var max_scale:=0.0;var last:Dictionary={}
        for name:String in ["head","wrist.R","wrist.L","foot.R","foot.L"]:last[name]=S.point(sk,name)
        var bound_safe:=true;var support_error:=0.0
        for frame in 420:
            var block:=int(frame/35)%6
            var speed:float=[0.0,1.15,2.4,.85,0.0,0.0][block]
            body.velocity=Vector3(0,0,-speed)
            rig.crouch=1.0 if block==3 else 0.0
            rig.lean=-1.0 if block==4 else (1.0 if block==5 else 0.0)
            rig.set_pose_named("aim" if block in [3,4,5] else "relaxed")
            rig.update(1.0/60,speed)
            for name:String in last:
                var at:=S.point(sk,name);max_step=maxf(max_step,at.distance_to(last[name]));last[name]=at
            for i in sk.get_bone_count():max_scale=maxf(max_scale,(sk.get_bone_pose_scale(i)-Vector3.ONE).length())
            if body is Hostage:
                if not rig.restraint.bound or S.point(sk,"wrist.R").distance_to(S.point(sk,"wrist.L"))>.18:bound_safe=false
            else:
                var right:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
                support_error=maxf(support_error,(right*rig.actor.support_grip).origin.distance_to(S.point(sk,"wrist.L")))
        ok(body.global_transform==initial,"presentation never moves role "+str(idx))
        ok(max_scale<.001,"native bone lengths preserved role "+str(idx))
        ok(max_step<.18,"move/aim/crouch/lean continuous role %d peak=%.4fm"%[idx,max_step])
        ok(bound_safe if body is Hostage else support_error<.035,"bound/weapon grip maintained role %d error=%.5fm"%[idx,support_error])
        if body is Enemy:
            body.velocity=Vector3.ZERO;body._crouch_amt=0;body._lean_amt=0
            body._surrender();var immediate:bool=body.out_of_fight()
            for i in 35:body._update_rig(1.0/60)
            body.arrest()
            for i in 120:body._update_rig(1.0/60)
            ok(immediate and body.state==Enemy.State.ARRESTED and rig.restraint.bound and not body._gun.visible,"mid-action surrender/cuff authoritative role "+str(idx))
            body._die(false)
            ok(not rig.pickup.active() and rig.restraint.mode=="none","death cancels all action writers role "+str(idx))
        elif body is Buddy:
            body._die()
            ok(body.is_dead and rig.restraint.mode=="none","buddy death cannot retain restraint writer role "+str(idx))
        elif body is Hostage:
            ok(body.state==Hostage.State.RESCUED and rig.restraint.bound,"rapid changes cannot uncuff rescued hostage")
        var prop:RigidBody3D=body._gun_world if body is Enemy else null
        body.free()
        if is_instance_valid(prop):prop.free()
        await get_tree().physics_frame
    Effects.level_root=null
    print("[TRANSITION-MATRIX] checks=%d failed=%d"%[checks,failed]);AudioManager.request_quit(failed)
