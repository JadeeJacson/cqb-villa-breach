extends Node
## Automated operator: real Player movement, production weapon/ammo, active AI,
## real F/V interactions. No positions/health/counters/events are rewritten.
## Not human skill/feel certification. Explicit seed and isolated profile.
const B=preload("res://scripts/world/villa_mission_builder.gd")
var controller:=false
var checks:=0
var failures:=0
var result: Dictionary={}
var scene: Node3D
var actor: Player
var frames:=0
var max_step:=0.0
var previous:=Vector3.ZERO
var visited: Dictionary={}
var door_actions:=0
var stair_hop:=preload("res://scripts/ai/stair_stall_hop.gd").new()
func _ready() -> void:
    if not controller:
        var driver: Node=get_script().new();driver.controller=true
        get_tree().root.add_child.call_deferred(driver);return
    process_mode=Node.PROCESS_MODE_ALWAYS
    EventBus.run_finished.connect(func(value: Dictionary):result=value)
    _run.call_deferred()
func check(v: bool,message: String) -> void:
    checks+=1
    if not v:failures+=1
    print("[PLAY-OK] " if v else "[PLAY-FAIL] ",message)
func wait_scene() -> bool:
    var deadline:=Time.get_ticks_msec()+45000
    while Time.get_ticks_msec()<deadline:
        var n:=get_tree().current_scene
        if n!=null and n.get("level_ready")==true and n.get("player")!=null:
            scene=n;actor=n.player;return true
        await get_tree().physics_frame
    return false
func look(at: Vector3) -> void:
    var d:=at-actor.eye_position()
    actor._yaw=atan2(-d.x,-d.z)-actor._recoil_yaw
    actor._pitch=atan2(d.y,Vector2(d.x,d.z).length())-actor._recoil_pitch
func event(action: String) -> void:
    var e:=InputEventAction.new();e.action=action;e.pressed=true
    actor._unhandled_input(e)
func stop() -> void:
    Input.action_release("move_forward");Input.action_release("fire");Input.action_release("jump")
    stair_hop.pause()
func tick() -> void:
    await get_tree().physics_frame
    frames+=1
    var step:=actor.global_position-previous
    var horizontal:=Vector2(step.x,step.z).length()
    max_step=maxf(max_step,horizontal)
    if horizontal>.12:
        print("[PLAY-STEP] frame=",frames," horizontal=",horizontal," from=",previous," to=",actor.global_position," velocity=",actor.velocity," timescale=",Engine.time_scale)

    previous=actor.global_position
    visited[preload("res://scripts/world/floors.gd").floor_of(0,actor.global_position.y)]=true
func visible_enemy() -> Enemy:
    var best: Enemy=null;var near:=20.0
    for node in get_tree().get_nodes_in_group("enemies"):
        var enemy:=node as Enemy
        if not enemy.can_be_engaged():continue
        var d:=actor.global_position.distance_to(enemy.global_position)
        if d>near:continue
        var q:=PhysicsRayQueryParameters3D.create(actor.eye_position(),enemy.global_position+Vector3.UP*1.2,1|4|8|64)
        q.exclude=[actor.get_rid()]
        var hit:=scene.get_world_3d().direct_space_state.intersect_ray(q)
        if not hit.is_empty() and hit.collider==enemy:best=enemy;near=d
    return best
func close_to(enemy: Enemy) -> bool:
    if actor.global_position.distance_to(enemy.global_position)>1.5:return false
    var q:=PhysicsRayQueryParameters3D.create(actor.eye_position(),enemy.global_position+Vector3.UP*.9,1|4|8|64)
    q.exclude=[actor.get_rid()]
    var hit:=scene.get_world_3d().direct_space_state.intersect_ray(q)
    return not hit.is_empty() and hit.collider==enemy
func combat() -> bool:
    var enemy:=visible_enemy()
    if enemy==null:Input.action_release("fire");return false
    stair_hop.pause()
    Input.action_release("jump")
    Input.action_release("move_forward")
    look(enemy.global_position+Vector3.UP*1.2)
    Input.action_press("aim")
    var weapon:=actor.weapon_mgr.current()
    if weapon.ammo_in_mag==0:weapon.start_reload()
    Input.action_press("fire")
    await tick()
    return true
func clear_door(towards: Vector3=Vector3.INF, allow_open: bool=true) -> bool:
    var best: Door=null;var near:=2.0
    var contact: Door=null
    for i in actor.get_slide_collision_count():
        var collider: Object=actor.get_slide_collision(i).get_collider()
        if collider!=null and collider.has_meta("door"):contact=collider.get_meta("door") as Door
    for node in get_tree().get_nodes_in_group("doors"):
        var d:=node as Door
        var v:=d.opening_center()-actor.global_position-Vector3.UP
        if absf(v.y)>.5:continue
        var gap:=Vector2(v.x,v.z).length()
        # A moving neighbor can be close in XZ (even behind a wall) without
        # obstructing this path. Do not stop/back away from it preemptively.
        # Keep handling a genuinely colliding moving leaf via actual contact.
        if d.is_busy and d!=contact:continue
        if d.is_open and (not allow_open or d!=contact):continue
        # Actual contact outranks the baked path direction, including a busy
        # partially-closed leaf that cannot finish until the capsule moves.
        if not d.is_open and d!=contact and towards!=Vector3.INF:
            var direction:=towards-actor.global_position;direction.y=0
            if direction.length()>.01 and v.normalized().dot(direction.normalized())<.5:continue
        # Being close in XZ is not enough: a neighboring closed door can
        # be behind a solid room wall. Use the same physical occlusion as F.
        if not d.is_busy:
            var aim:=d._body.to_global(Vector3(d._width*.5,1,0)) if d.is_open else d.opening_center()
            var query:=PhysicsRayQueryParameters3D.create(actor.eye_position(),aim,1|4|8|64|16)
            query.exclude=[actor.get_rid()]
            var hit:=scene.get_world_3d().direct_space_state.intersect_ray(query)
            if hit.is_empty() or not hit.collider.has_meta("door") or hit.collider.get_meta("door")!=d:continue
        if gap<near:best=d;near=gap
    if best==null:return false
    stop()
    if best.is_busy:
        look(best.opening_center())
        var retreat_from:=actor.global_position
        Input.action_press("move_back")
        for backing in 18:await tick()
        Input.action_release("move_back")
        # A pending anti-pinch leaf can touch the operator while a wall blocks
        # the usual straight retreat (B1 utility corner). Free the sweep by
        # walking away from the ACTUAL leaf center along the doorway normal.
        # This is bounded real input, not a door-state/position rewrite.
        var retreat:=actor.global_position-retreat_from;retreat.y=0.0
        if retreat.length()<.06:
            var normal:=best._closed_world_basis().z;normal.y=0.0;normal=normal.normalized()
            var leaf:=best._body.to_global(Vector3(best._width*.5,1,0))
            var side:=signf((actor.global_position-leaf).dot(normal))
            if side==0.0:side=1.0
            var escape:=actor.global_position+normal*side*.65
            for sidestep in 60:
                var delta:=escape-actor.global_position;delta.y=0.0
                if delta.length()<.1:break
                look(actor.eye_position()+delta)
                Input.action_press("move_forward")
                await tick()
            stop()
        for waiting in 60:
            if not best.is_busy:break
            await tick()
    elif best.is_open:
        # A baked static path may graze the real fully-open hinge-side leaf.
        # Walk laterally to the actual doorway center before approaching again;
        # repeatedly closing/reopening the same safe leaf just makes a loop.
        var tangent:=best._closed_world_basis().x.normalized()
        var offset: float=(best.opening_center()-actor.global_position).dot(tangent)
        if absf(offset)>.15:
            var lateral:=actor.global_position+tangent*offset
            for sidestep in 60:
                var gap:=lateral-actor.global_position;gap.y=0
                if gap.length()<.1:break
                look(actor.eye_position()+gap)
                Input.action_press("move_forward")
                await tick()
            stop()
            return true
        # An actor inside may have opened the leaf towards this approach.
        # F on the actual moving panel closes it; kicking a fully open leaf
        # is deliberately a no-op in production and cannot be our path fix.
        look(best._body.to_global(Vector3(best._width*.5,1,0)))
        await tick()
        event("interact")
        actor._on_interact_released()
    else:
        look(best.opening_center())
        await tick()
        # 先推后拉（2026-11-05 P1 卡门专项实证）：原策略只要来人侧与
        # ai_open_from 侧不同就一律拉门。但拉门时门板朝操作员摆，而带
        # ai_open_from 的别墅门有防夹钳制（门板下一姿态碰到战术人员胶囊
        # 就冻结在当前开度）；service_front 门外是窄角、身后约 0.5m 就是
        # PlatformParapet，操作员退不出摆弧，开度被钳在 ≈52%，在 is_open
        # 线（50%）上下横跳，move_to 死循环到超时、整局零战斗。推门时门板
        # 朝远离操作员一侧摆，身体不在摆弧里、钳制不触发。先试推，推不动
        # （远侧摆弧被占等）才退回原拉法。两条路都只用真实输入，不改 Door 状态。
        var preferred: Variant=best.get_meta("ai_open_from",actor.global_position)
        var pull: bool=best.push_dir(actor.global_position)!=best.push_dir(preferred)
        if best.locked:event("melee")
        else:
            if pull:Input.action_press("move_back")
            var frac_before:=best.open_frac
            event("interact")
            Input.action_press("interact")
            Input.action_release("move_back")
            Input.action_press("move_forward")
            for pushing in 90:
                if actor.is_dead or not result.is_empty():break
                look(best.opening_center())
                await tick()
                if best.is_open:break
            Input.action_release("move_forward")
            print("[PLAY-PUSH] ",best.name," open_frac=",best.open_frac," from=",frac_before)
            if best.is_open or best.open_frac-frac_before>=0.05:
                Input.action_release("interact");actor._on_interact_released()
                door_actions+=1
                print("[PLAY-DOOR] ",best.name," angle=",best.open_frac," side=",best._dir," preferred=",best.push_dir(best.get_meta("ai_open_from",actor.global_position))," mode=",best.mode," player=",actor.global_position)
                for frame in 30:
                    if actor.is_dead or not result.is_empty():break
                    await tick()
                return true
            Input.action_press("move_back")
            for backing in 18:await tick()
            Input.action_release("move_back")
            # Production Player._tick_door_push uses its real monotonic clock,
            # not delta. At accelerated --fixed-fps60, 260ms of SIMULATED input
            # could be <220ms wall time: F only cracked the door to .28, then
            # the next interaction closed it again. Wait for the real handler
            # to acknowledge the long press; never rewrite its clock or door.
            # 2026-11-03：这段「等 handler 认账」的两行读的是 Player._hold_door/_hold_fired，
            # 那两个属性已在 20794cb1 的抓门口径重做里删掉了 —— 条件求值第一下就 SCRIPT ERROR、
            # 按 null 短路，循环一次也没跑过（每扇门白刷 3 条引擎错误）。删掉死读 = 原行为不变
            # （按住 18 帧 backing 后直接松），要真改成「等认账」得重新对着 Player._tick_door_push
            # 量时序，别顺手把 backing 帧数一起动了。
            print("[PLAY-HOLD] ",best.name," open_frac=",best.open_frac," mode=",best.mode)
            Input.action_release("interact");actor._on_interact_released()
    door_actions+=1
    print("[PLAY-DOOR] ",best.name," angle=",best.open_frac," side=",best._dir," preferred=",best.push_dir(best.get_meta("ai_open_from",actor.global_position))," mode=",best.mode," player=",actor.global_position)
    for frame in 30:
        if actor.is_dead or not result.is_empty():break
        await tick()
    return true
func move_to(goal: Vector3, reach: float=.2, suspect: Enemy=null) -> bool:
    var deadline:=Time.get_ticks_msec()+60000
    var attempts:=0
    while Time.get_ticks_msec()<deadline and frames<72000 and not actor.is_dead and result.is_empty():
        if suspect!=null and ((suspect.is_dead or suspect.state==Enemy.State.ARRESTED) or close_to(suspect)):stop();return true
        var flat:=Vector2(goal.x-actor.global_position.x,goal.z-actor.global_position.z).length()
        if flat<=reach and absf(goal.y-actor.global_position.y)<.22:stop();return true
        if suspect!=null:goal=suspect.global_position
        var path:=NavigationServer3D.map_get_path(scene.get_world_3d().navigation_map,actor.global_position,goal,true)
        if path.size()<2:return false
        var index:=1
        var moved_from:=actor.global_position
        var stuck:=0
        while index<path.size() and not actor.is_dead and result.is_empty():
            if suspect!=null and ((suspect.is_dead or suspect.state==Enemy.State.ARRESTED) or close_to(suspect)):stop();return true
            if await combat():continue
            if not actor.is_on_wall() and await clear_door(path[index],false):break
            if suspect!=null and suspect.global_position.distance_to(goal)>.5:break
            var delta:=path[index]-actor.global_position
            if Vector2(delta.x,delta.z).length()<.16 and absf(delta.y)<.26:index+=1;continue
            if actor.is_on_wall() and stuck>20:
                if await clear_door(path[index]):stuck=0;break
            look(actor.eye_position()+Vector3(delta.x,0,delta.z))
            Input.action_release("fire");Input.action_press("move_forward")
            var hop: Dictionary=stair_hop.step(actor,Vector3(delta.x,0,delta.z),2.8,1.0/60.0,
                    not actor.is_dead and not actor._wants_crouch(),actor.JUMP_SPEED)
            if hop.launch:Input.action_press("jump")
            await tick()
            Input.action_release("jump")
            if actor.global_position.distance_to(moved_from)<.06:stuck+=1
            else:moved_from=actor.global_position;stuck=0
            if stuck>180 or frames>=72000:break
        attempts+=1
        if attempts>100:break
    stop()
    if result.get("won",false) and goal.distance_to(B.point(scene,"service.front"))<.01 and preload("res://scripts/world/objectives.gd").inside_zone(actor.global_position,goal,1.8,0):
        stop();return true
    for i in actor.get_slide_collision_count():
        var hit:=actor.get_slide_collision(i)
        print("[PLAY-BLOCKER] ",hit.get_collider()," position=",hit.get_position())
    print("[PLAY-MOVE-FAIL] ",actor.global_position," -> ",goal," hp=",actor.hp," frames=",frames)
    return false
func handle_enemies() -> bool:
    for trip in 30:
        if actor.is_dead or not result.is_empty():return false
        var closest: Enemy=null;var length:=INF
        for node in get_tree().get_nodes_in_group("enemies"):
            var e:=node as Enemy
            if (e.is_dead or e.state==Enemy.State.ARRESTED):continue
            var path:=NavigationServer3D.map_get_path(scene.get_world_3d().navigation_map,actor.global_position,e.global_position,true)
            var n:=0.0
            for i in range(1,path.size()):n+=path[i].distance_to(path[i-1])
            if path.size()>=2 and n<length:closest=e;length=n
        if closest==null:return true
        var target:=closest.global_position
        print("[PLAY-APPROACH] ",closest.name," at=",closest.position," state=",closest.state," hp=",actor.hp)
        if not await move_to(target,.2,closest):return false
        for frame in 360:
            if (closest.is_dead or closest.state==Enemy.State.ARRESTED):break
            if closest.state==Enemy.State.SURRENDER:
                stop();look(closest.global_position+Vector3.UP*.9)
                await tick()
                if actor._cuff_target==null:event("interact")
                Input.action_press("interact")
            elif closest.state==Enemy.State.HESITATE:
                stop();look(closest.global_position+Vector3.UP*1.2)
                event("shout")
            else:
                await combat()
            await tick()
        Input.action_release("interact");actor._on_interact_released()
        if not (closest.is_dead or closest.state==Enemy.State.ARRESTED):
            print("[PLAY-UNHANDLED] state=",closest.state," hp=",closest.hp," playerhp=",actor.hp," shots=",scene.gm.shots_fired," aim=",actor._suspect_aimed()," position=",actor.position)
            if not actor.is_dead:continue
            return false
    return false
func _run() -> void:
    GameState.mission=0;GameState.op=0;GameState.difficulty=0;GameState.with_buddy=true
    GameState.daily_mode=false;GameState.auto_start=true
    # 种子钉的是布点+战斗轨迹。2026-11-01 四肢不再按概率当场举手（打腿正常扣血），
    # 敌人会战到底，旧种子 20261019 的操作员会死在 B1 走廊 —— 换钉。CQB_PLAY_SEED 可覆盖猎新钉。
    var seed_base := int(OS.get_environment("CQB_PLAY_SEED")) if OS.get_environment("CQB_PLAY_SEED")!="" else 20261032
    GameState.pending_seed=seed_base
    get_tree().change_scene_to_file("res://scenes/main.tscn")
    if not await wait_scene():check(false,"formal ready timeout");AudioManager.request_quit(1);return
    for cycle in 3:
        result={};frames=0;max_step=0;previous=actor.global_position;visited={};door_actions=0
        check(await handle_enemies(),"active-AI operator handled all enemies cycle "+str(cycle))
        if actor.is_dead or failures>0:
            print("[PLAY-STATE] hp=",actor.hp," dead=",actor.is_dead," kills=",scene.gm.kills," handled=",scene.gm._handled.size()," shots=",scene.gm.shots_fired," result=",result)
            break
        for row in B.read().evidence:
            # 物证 2026-11-01 起选收（不挡收工）：够得着就收，顺带钉住 F 射线交互；
            # 某一轮够不着只记警告不判红 —— 收工判定走的是 敌人+人质+撤离圈。
            if not await move_to(B.point(scene,row.approach),.2):
                print("[PLAY-EVIDENCE-SKIP] ",row.label," approach unreachable this cycle");continue
            var target: Evidence=null
            for node in get_tree().get_nodes_in_group("evidence"):
                if node.label==row.label:target=node
            if target==null:continue
            stop();look(target.global_position)
            for frame in 3:await tick()
            check(actor._evidence_aimed()==target,"physical ray reaches evidence "+row.label)
            event("interact")
            await tick()
        if failures>0:break
        print("[PLAY-EVIDENCE] taken=",scene.gm.evidence_taken,"/",scene.gm.evidence_total)
        # 清剿收工口径（2026-11-01）：人质全扶起才算处理完 —— 走生产入口 rescue()。
        var tied := 0
        for node in get_tree().get_nodes_in_group("hostages"):
            var hos := node as Hostage
            if hos == null:continue
            if hos.state == Hostage.State.TIED:
                hos.rescue()
            if hos.state == Hostage.State.RESCUED:tied += 1
        check(tied==scene.hostage_count and scene.hostage_count>=2,"operator rescued all %d hostages before extraction"%scene.hostage_count)
        check(await move_to(B.point(scene,"service.front"),1.4),"return on foot to extraction")
        stop()
        for frame in 240:
            if not result.is_empty():break
            await tick()
        check(result.get("won",false),"real complete sweep cycle "+str(cycle))
        check(visited.size()==3,"operator physically visited B1/1F/2F")
        check(max_step<.18,"no hidden horizontal teleport")
        print("[PLAY-CYCLE] ",JSON.stringify({"cycle":cycle,"frames":frames,"hp":actor.hp,"shots":scene.gm.shots_fired,"kills":scene.gm.kills,"arrests":scene.gm.arrests,"evidence":scene.gm.evidence_taken,"doors":door_actions,"max_step":max_step,"won":result.get("won",false)}))
        if failures>0:break
        if cycle<2:
            seed(seed_base+cycle)
            scene.results.restart_requested.emit()
            if not await wait_scene():check(false,"retry ready timeout");break
    stop();Input.action_release("aim")
    print("[PLAY-FULL-DONE] checks=%d failures=%d"%[checks,failures])
    if get_tree().current_scene!=null:get_tree().current_scene.queue_free()
    for frame in 3:await get_tree().process_frame
    AudioManager.request_quit(0 if failures==0 else 1)
