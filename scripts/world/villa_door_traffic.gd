extends Node
## Furnished-villa local dynamic-leaf recovery. NavMesh keeps door portals
## traversable so agents can plan to closed doors and use production ai_open.
## The actual animated leaf can cover a DIFFERENT path in a narrow corridor.
## On physical contact, close that open leaf using the normal occupancy guard.
## Never hide panels, alter body dimensions, teleport, or declare a path reached.
var contacts: Dictionary={}
var jobs: Dictionary={}
var stalled: Dictionary={}
var recovery_count:=0
var blocked_count:=0
## 生产挂载验证用的可观测计数：节点进树且未暂停时每物理帧 +1。
## tests/villa_round2/verify_door_traffic_node.gd 直接断言它 >0；
## 别用 find_children(...,"*") 找本节点——4.7.2 该通配类型匹配不到任何东西（探针实证）。
var ticks:=0
## --perf 时给本 tick 计毫秒（scripts/dev/physics_probe.gd）：全量 bodies×doors 扫描值多少钱看这里
const PhysProbe = preload("res://scripts/dev/physics_probe.gd")
func _physics_process(delta: float) -> void:
    ticks+=1
    PhysProbe.enter("door_traffic")
    var active: Dictionary=contacts.duplicate()
    for key in active.keys():
        active[key]=maxf(0.0,float(active[key])-delta*.25)
        if active[key]<.005:active.erase(key)
    for group in ["buddies","enemies","motel_civilians"]:
        for body in get_tree().get_nodes_in_group(group):
            if body is CharacterBody3D and body.get("_nav")!=null and body.is_on_wall() and not body.has_meta("villa_door_recovery"):
                var id:=body.get_instance_id()
                stalled[id]=float(stalled.get(id,0.0))+delta
                if stalled[id]>.6:
                    body._nav.target_position=body._nav.target_position
                    stalled[id]=0.0
            elif body is CharacterBody3D:stalled.erase(body.get_instance_id())
            if body is CharacterBody3D and body.get("_nav")!=null and not body.has_meta("villa_door_recovery"):
                for candidate in get_tree().get_nodes_in_group("doors"):
                    var d:=candidate as Door
                    if not d.has_meta("ai_open_from"):continue
                    if absf(d.global_position.y-body.global_position.y)>.5 or d.opening_center().distance_to(body.global_position+Vector3.UP)>2.2:continue
                    if d.is_busy and d._panel_pose_occupied(move_toward(d._a,d._target,d._rate*delta),body):
                        _retreat(body,d)
                        break
                    if not d.is_open or d.is_busy:continue
                    if is_equal_approx(d._dir,d.push_dir(d.get_meta("ai_open_from"))):continue
                    if not d.doorway_occupied():
                        d.ai_close()
                        recovery_count+=1
                    else:_retreat(body,d)
            if not body is CharacterBody3D or not body.is_on_wall() or body.has_meta("villa_door_recovery"):continue
            for i in body.get_slide_collision_count():
                var collider: Object=body.get_slide_collision(i).get_collider()
                if collider==null or not collider.has_meta("door"):continue
                var door:=collider.get_meta("door") as Door
                if door==null or not door.is_open or door.is_busy:continue
                var key:=str(body.get_instance_id())+":"+str(door.get_instance_id())
                active[key]=float(active.get(key,0.0))+delta
                if active[key]>.4:
                    var before:=door.mode
                    door.ai_close()
                    if door.mode!=before:
                        recovery_count+=1
                        active.erase(key)
                    else:
                        _retreat(body,door)
                        active.erase(key)
    contacts=active
    PhysProbe.leave("door_traffic")

func _retreat(body: CharacterBody3D, door: Door) -> void:
    var nav: NavigationAgent3D=body._nav
    var direction:=body.global_position-door.opening_center()
    direction.y=0
    if direction.length()<.05:direction=body.global_transform.basis.z
    direction=direction.normalized()
    var cap:=CapsuleShape3D.new();cap.height=1.75;cap.radius=.34
    var map:=body.get_world_3d().navigation_map
    for side in [direction,Vector3(direction.z,0,-direction.x),Vector3(-direction.z,0,direction.x)]:
        var raw: Vector3=body.global_position+side*1.0
        var snap:=NavigationServer3D.map_get_closest_point(map,raw)
        if Vector2(snap.x-raw.x,snap.z-raw.z).length()>.15 or absf(snap.y-raw.y)>.4:continue
        var q:=PhysicsShapeQueryParameters3D.new();q.shape=cap;q.collision_mask=1|4
        q.transform=Transform3D(Basis.IDENTITY,Vector3(snap.x,body.global_position.y+.9,snap.z))
        if not body.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():continue
        jobs[body.get_instance_id()]={"door":door,"goal":nav.target_position,"retreat":snap,"left":7.0,"arrival":nav.target_desired_distance,"opening":door.mode!=Door.Mode.CLOSE}
        nav.target_desired_distance=.12 # local retreat must actually leave the occupancy guard
        if OS.get_environment("ROUND2_TRAFFIC_TRACE")=="1":print("[TRAFFIC-RETREAT] ",body.global_position," -> ",snap," door=",door.name)
        body.set_meta("villa_door_recovery",self)
        return
    blocked_count+=1
    if body is Buddy:EventBus.objective_beat.emit("搭档门口没有退让空间，请清开通道后重新下令",false)

func recover(body: CharacterBody3D, delta: float) -> bool:
    var id:=body.get_instance_id()
    if not jobs.has(id):body.remove_meta("villa_door_recovery");return false
    var job: Dictionary=jobs[id]
    var door: Door=job.door if is_instance_valid(job.door) else null
    job.left-=delta
    var unavailable: bool=(body.state==Hostage.State.DEAD or body.evacuated) if body is Hostage else (body.is_dead or (body is Buddy and body.is_downed) or (body is Enemy and body.out_of_fight()))
    if unavailable or not is_instance_valid(door) or job.left<=0 or (door!=null and not door.is_busy and ((job.opening and door.is_open) or (not job.opening and door.is_closed()))):
        if OS.get_environment("ROUND2_TRAFFIC_TRACE")=="1":print("[TRAFFIC-END] at=",body.global_position," left=",job.left)
        body._nav.target_desired_distance=job.arrival
        body._nav.target_position=job.goal
        if body is Enemy:body._nav_active=true
        body.remove_meta("villa_door_recovery");jobs.erase(id)
        if job.left<=0:
            blocked_count+=1
            if body is Buddy:EventBus.objective_beat.emit("搭档退让超时，清开门口后重新下令",false)
        return false
    # A closing leaf may itself be waiting on this capsule. Continue the
    # physical retreat instead of holding inside its swept volume forever.
    if not job.opening and not door.is_busy and not door.doorway_occupied():
        door.ai_close()
        if door.mode==Door.Mode.CLOSE:
            recovery_count+=1
            if OS.get_environment("ROUND2_TRAFFIC_TRACE")=="1":print("[TRAFFIC-CLOSING] ",door.name," at=",body.global_position)
    body._nav.target_position=job.retreat
    if body.has_method("_move_door_recovery"):body._move_door_recovery(delta)
    elif body is Buddy:body._move_nav(Buddy.FOLLOW_SPEED,delta)
    else:
        body._nav_active=true
        body._move(3.4,delta)
    return true

