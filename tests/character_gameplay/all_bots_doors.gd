extends Node3D
const Ai = preload("res://scripts/ai/ai_common.gd")
var checks:=0
var failed:=0
func ok(value:bool,label:String)->void:
    checks+=1
    if not value:failed+=1
    print("  OK   " if value else "[FAIL] ",label)
func _ready()->void:run.call_deferred()
func wait_space()->void:
    await get_tree().physics_frame
    await get_tree().physics_frame
func operate(body:CharacterBody3D,dir:Vector3)->void:
    if body is Buddy:body._try_open_door(dir)
    elif body is Enemy:body._try_open_door_ahead(dir)
    else:body._push_a_door(dir)
func run()->void:
    seed(20261020);Effects.level_root=self
    var floor_body:=StaticBody3D.new();add_child(floor_body)
    var floor_shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(20,.2,20);floor_shape.shape=box;floor_shape.position.y=-.1;floor_body.add_child(floor_shape)
    for kind:String in ["Enemy","Buddy","Hostage"]:
        var body:CharacterBody3D=Enemy.new() if kind=="Enemy" else (Buddy.new() if kind=="Buddy" else Hostage.new())
        add_child(body);body.set_process(false);body.set_physics_process(false)
        if body is Hostage:
            body.rescue();body.order_evac(Vector3(0,0,-4))
            for i in 140:body._rig.update(1.0/60,0)
        else:body._nav.avoidance_enabled=false
        var d:=Door.create(self,Vector3(-.7,0,0),1.4,0);d.set_physics_process(false)
        body.position=Vector3(0,0,1);body.rotation.y=PI/2
        await wait_space()
        operate(body,Vector3.FORWARD)
        ok(d.is_busy,kind+" opens closed blocker using travel direction despite sideways body")
        for i in 100:d._physics_process(1.0/60)
        ok(d.is_open,kind+" handle action reaches real full opening")
        d.restore_to(Vector3(-.7,0,0),deg_to_rad(20),1);body.position=Vector3(0,0,.30);body.velocity=Vector3.ZERO
        await wait_space()
        ok(d.doorway_occupied(),kind+" real body participates in anti-pinch occupancy, even rescued")
        operate(body,Vector3.FORWARD)
        ok(d.is_busy and d.mode==Door.Mode.SWING,kind+" occupied narrow leaf opens rather than deadlocking on refused close")
        for i in 100:d._physics_process(1.0/60)
        # A fully-open panel is physically across a different desired path.
        var normal:=d.global_transform.basis.z.normalized()
        var center:=d.to_global(Vector3(.7,1,0))
        body.global_position=center+normal*.8-Vector3.UP
        body.velocity=Vector3.ZERO
        await wait_space()
        ok(not d.doorway_occupied(),kind+" full-leaf close fixture is outside doorway safety volume")
        operate(body,-normal)
        ok(d.is_busy and d.mode==Door.Mode.CLOSE,kind+" closes a fully-open leaf that blocks another corridor")
        for i in 100:d._physics_process(1.0/60)
        ok(d.is_closed(),kind+" blocking open leaf physically closes, collider preserved")
        # Occupied full leaf cannot close until this body physically steps away.
        d.restore_to(Vector3(-.7,0,0),Door.FULL_ANGLE,1)
        body.position=Vector3.ZERO;body.velocity=Vector3.ZERO
        await wait_space()
        var toward_leaf:=d.to_global(Vector3(.65,1,0))-(body.global_position+Vector3.UP)
        var before_retreat:=body.global_position
        var recovery:=Ai.resolve_blocking_door(body,toward_leaf,not body is Hostage)
        ok(recovery.action==&"wait_clear" and not d.is_busy,kind+" refuses closing an open panel on an occupied doorway")
        ok((recovery.retreat as Vector3).length()>.9 and body.global_position==before_retreat,kind+" selects supported clear retreat without teleporting")
        operate(body,toward_leaf)
        var retry:float=body._door_retreat_left if body is Hostage else body._door_retreat_left
        ok(retry>0,kind+" schedules bounded physical back-step while keeping original task")
        if body is Hostage:body._ensure_nav()
        var nav:NavigationAgent3D=body._nav
        nav.target_position=Vector3(0,0,-4)
        var goal:=nav.target_position
        var saved_order:int=body.order if body is Buddy else -1
        var retreat_start:=body.global_position
        var player_stub:=Node3D.new();add_child(player_stub);player_stub.add_to_group("player");player_stub.position=Vector3(0,0,2)
        for frame in 90:
            if body is Buddy:body._move_nav(3.4,1.0/60)
            elif body is Enemy:body._move(3.4,1.0/60)
            else:body._physics_process(1.0/60)
            await get_tree().physics_frame
            if body.global_position.distance_to(retreat_start)>.82:break
        ok(body.global_position.distance_to(retreat_start)>.8 and body.global_position.distance_to(retreat_start)<1.1,kind+" actual movement completes safe back-step, not one-frame RVO cancellation")
        ok(nav.target_position==goal and (not body is Buddy or body.order==saved_order),kind+" physical recovery preserves original navigation goal and order")
        player_stub.free()
        ok(not d.doorway_occupied(),kind+" physical retreat really clears the anti-pinch volume")
        d.restore_to(Vector3(-.7,0,0),0,1);d.locked=true;body.position=Vector3(0,0,1)
        await wait_space()
        var kicks:int=d._kicks
        operate(body,Vector3.FORWARD)
        if body is Hostage:
            ok(d.locked and d._kicks==kicks and not d.is_busy,"Hostage cannot unlock or kick; player must clear locked route")
            ok(body._rig.restraint.bound and body.state==Hostage.State.RESCUED,"Hostage door handling preserves back cuffs and rescued protection")
            ok(body.collision_mask==(1|4) and body.collision_layer==Door.SAFE_ACTOR_LAYER,"Hostage meets physical walls/doors without rejoining damage or navigation collision layers")
            var hp:float=body.hp;body.take_damage(999,true,Vector3.ZERO)
            ok(body.hp==hp,"Rescued hostage remains damage-protected after handle interactions")
        else:
            ok(d._kicks==kicks+1,kind+" retains existing tactical locked-door breach policy")
        d.locked=false;d.restore_to(Vector3(-.7,0,0),0,1)
        # A wall must occlude the handle ray; no opening doors through walls.
        body.position=Vector3(0,0,1);body.velocity=Vector3.ZERO
        var wall:=StaticBody3D.new();add_child(wall)
        var wall_cs:=CollisionShape3D.new();var wall_box:=BoxShape3D.new();wall_box.size=Vector3(2,2,.12);wall_cs.shape=wall_box;wall.position=Vector3(0,1,.5);wall.add_child(wall_cs)
        await wait_space()
        operate(body,Vector3.FORWARD)
        ok(not d.is_busy,kind+" cannot operate a door through an intervening real wall")
        wall.free();await wait_space()
        # Non-door wall contact never grants a handle action on an unrelated door.
        body.position=Vector3(4,0,4);body.velocity=Vector3.ZERO
        await wait_space();body.move_and_slide()
        operate(body,Vector3.RIGHT)
        ok(not d.is_busy,kind+" ignores unrelated doors when no real blocker lies on travel")
        # No valid floor means no retreat into a drop; physical position untouched.
        body.position=Vector3(40,0,40)
        await wait_space()
        var before:=body.global_position
        ok(Ai.door_retreat(body,d)==Vector3.ZERO and body.global_position==before,kind+" refuses unsupported retreat and never teleports")
        body._door_retreat_left=1.2
        if body is Buddy:body.set_order(Buddy.Order.HOLD)
        elif body is Enemy:body._surrender()
        else:body.order_evac(Vector3(0,0,-5))
        ok(body._door_retreat_left==0,kind+" new command or protected surrender cancels stale local retreat")
        body.free();d.free();await wait_space()
    print("[ALL-BOTS-DOORS] checks=%d failed=%d"%[checks,failed]);AudioManager.request_quit(failed)
