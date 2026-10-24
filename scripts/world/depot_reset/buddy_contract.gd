extends Node
## Original Buddy FOLLOW behavior on warehouse nav/geometry; no movement override.
const Geometry = preload("res://scripts/world/depot_reset/geometry.gd")
var checks := 0
var failures: Array[String] = []
func check(ok: bool,label: String) -> void:
    checks += 1
    if not ok:
        failures.append(label)
        push_error("DEPOT_BUDDY "+label)

func run(host) -> void:
    host.gm.set_process(false)
    host.director.set_process(false)
    host.player.process_mode = Node.PROCESS_MODE_DISABLED
    for group in ["enemies","hostages"]:
        for actor in get_tree().get_nodes_in_group(group):
            actor.queue_free()
    var buddy := get_tree().get_first_node_in_group("buddies") as Buddy
    check(buddy!=null,"original Buddy exists")
    if buddy==null:
        get_tree().quit(2)
        return
    var data := Geometry.read_data()
    var anchors := {}
    for anchor in data.anchors:
        anchors[anchor.id] = Geometry.v(anchor.position)
    for door in get_tree().get_nodes_in_group("doors"):
        door.restore_to(door.global_position,Door.FULL_ANGLE,1)
    await get_tree().physics_frame
    for route in data.routes:
        var target: Vector3 = anchors[route.to]
        buddy.position = Vector3(-14.5,.06,21)
        buddy.velocity = Vector3.ZERO
        buddy.order = Buddy.Order.FOLLOW
        host.player.position = target+Vector3(-.9,.06,1.8)
        host.player.rotation.y = 0
        var reached := false
        var jumped := false
        for frame in range(2400):
            var before := buddy.position
            await get_tree().physics_frame
            if buddy.position.distance_to(before)>.5:
                jumped = true
            if Vector2(buddy.position.x-target.x,buddy.position.z-target.z).length()<2.6 and absf(buddy.position.y-target.y)<.25:
                reached = true
                break
        check(reached,"original follow reaches "+route.to)
        check(not jumped,"no teleport "+route.to)
        if not reached:
            print("DEPOT_BUDDY_BLOCKED ",route.to," pos=",buddy.position," target=",target)
    print("DEPOT_BUDDY_CONTRACT checks=",checks," failures=",failures.size())
    print(JSON.stringify({"checks":checks,"failures":failures,"scope":"Original Buddy FOLLOW, 28 destination fixtures, open production doors, no hostile combat. Player goal repositioned between fixtures only."}))
    get_tree().quit(0 if failures.is_empty() else 2)
