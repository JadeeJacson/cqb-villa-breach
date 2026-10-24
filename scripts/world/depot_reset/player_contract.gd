extends Node
## Real Player._physics_process, Input actions and production door leaves.
## Reposition only between independent route fixtures; no teleport during a route.
const Geometry = preload("res://scripts/world/depot_reset/geometry.gd")
var checks := 0
var failures: Array[String] = []
func check(ok: bool,label: String) -> void:
    checks += 1
    if not ok:
        failures.append(label)
        push_error("DEPOT_PLAYER "+label)

func run(host) -> void:
    host.gm.set_process(false)
    host.director.set_process(false)
    host.hud.visible = false
    host.player.weapon_mgr.process_mode = Node.PROCESS_MODE_DISABLED
    for group in ["enemies","buddies","hostages"]:
        for actor in get_tree().get_nodes_in_group(group):
            actor.queue_free()
    await get_tree().physics_frame
    var data := Geometry.read_data()
    var anchors := {}
    for anchor in data.anchors:
        anchors[anchor.id] = Geometry.v(anchor.position)
    var doors := get_tree().get_nodes_in_group("doors")
    check(doors.size()==10,"ten production doors")
    var space: PhysicsDirectSpaceState3D = host.get_world_3d().direct_space_state
    # Real player capsule swept against original closed/open door geometry.
    for portal in data.portals:
        if portal.kind!="door":
            continue
        var door = host.find_child(portal.id,true,false)
        check(door is Door,"original Door "+portal.id)
        door.restore_to(door.global_position,0,1)
        await get_tree().physics_frame
        var q := PhysicsShapeQueryParameters3D.new()
        q.shape = host.player._capsule_shape
        q.collision_mask = 5
        q.transform = Transform3D(Basis.IDENTITY,Geometry.v(portal.start)+Vector3(0,.96,0))
        q.motion = Geometry.v(portal.end)-Geometry.v(portal.start)
        check(space.cast_motion(q)[0]<1,"closed original door blocks actual player capsule "+portal.id)
        # Sweep this opening in isolation; other leaves may cross the approach
        # in mixed states, tested separately by full-layout route runs below.
        for other in doors:
            if other!=door:
                other.restore_to(other.global_position,0,1)
        await get_tree().physics_frame
        for direction in [-1,1]:
            door.restore_to(door.global_position,Door.FULL_ANGLE,direction)
            await get_tree().physics_frame
            check(space.cast_motion(q)[0]==1,"open original door clears actual player capsule "+portal.id+str(direction))
    # Adjacent entry and cross-door must not foul one another's threshold.
    var dispatch_door = host.find_child("dispatch_corridor",true,false)
    var staff_door = host.find_child("entry_staff",true,false)
    var cross_portal: Dictionary = {}
    for portal in data.portals:
        if portal.id=="dispatch_corridor":
            cross_portal = portal
    var crossing := PhysicsShapeQueryParameters3D.new()
    crossing.shape = host.player._capsule_shape
    crossing.collision_mask = 5
    crossing.transform = Transform3D(Basis.IDENTITY,Geometry.v(cross_portal.start)+Vector3(0,.96,0))
    crossing.motion = Geometry.v(cross_portal.end)-Geometry.v(cross_portal.start)
    for staff_direction in [-1,1]:
        for cross_direction in [-1,1]:
            dispatch_door.restore_to(dispatch_door.global_position,Door.FULL_ANGLE,cross_direction)
            staff_door.restore_to(staff_door.global_position,Door.FULL_ANGLE,staff_direction)
            await get_tree().physics_frame
            check(space.cast_motion(crossing)[0]==1,"adjacent staff/cross doorway mixed swings "+str(staff_direction)+str(cross_direction))
    var nav_map: RID = host.get_world_3d().navigation_map
    for direction in [-1,1]:
        for door in doors:
            door.restore_to(door.global_position,Door.FULL_ANGLE,direction)
        await get_tree().physics_frame
        for route in data.routes:
            for reverse in [false,true]:
                var start: Vector3 = anchors[route.to if reverse else route.from]
                var target: Vector3 = anchors[route.from if reverse else route.to]
                var path := NavigationServer3D.map_get_path(nav_map,start,target,true)
                check(not path.is_empty() and path[-1].distance_to(target)<.35,"path "+route.id+str(reverse)+str(direction))
                host.player.position = start+Vector3(0,.06,0)
                host.player.velocity = Vector3.ZERO
                await get_tree().physics_frame
                var ok: bool = await walk(host.player,path,target)
                check(ok,"real player route "+route.id+" reverse="+str(reverse)+" leaf="+str(direction))
                if not ok:
                    print("DEPOT_PLAYER_BLOCKED pos=",host.player.position," goal=",target)
        print("DEPOT_PLAYER_ROUTE_SET leaf=",direction," checks=",checks," failures=",failures.size())
    Input.action_release("move_forward")
    print("DEPOT_PLAYER_CONTRACT checks=",checks," failures=",failures.size())
    print(JSON.stringify({"checks":checks,"failures":failures,"scope":"Original Player physics/input route following, original door closed/open capsule sweeps; no AI combat or manual input acceptance."}))
    get_tree().quit(0 if failures.is_empty() else 2)

func walk(player,path: PackedVector3Array,target: Vector3) -> bool:
    var idx := 0
    var length := 0.0
    for i in range(1,path.size()):
        length += path[i-1].distance_to(path[i])
    var frames := int((length/3.0+8)*60)
    for frame in range(frames):
        while idx<path.size() and Vector2(player.position.x-path[idx].x,player.position.z-path[idx].z).length()<.24:
            idx += 1
        if idx>=path.size():
            Input.action_release("move_forward")
            return Vector2(player.position.x-target.x,player.position.z-target.z).length()<.4 and absf(player.position.y-target.y)<.25
        var direction: Vector3 = path[idx]-player.position
        direction.y = 0
        player._yaw = atan2(-direction.x,-direction.z)
        player.rotation.y = player._yaw
        Input.action_press("move_forward")
        await get_tree().physics_frame
    Input.action_release("move_forward")
    return false
