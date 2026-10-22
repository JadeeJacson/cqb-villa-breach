extends SceneTree
const HitboxScript = preload("res://scripts/ai/hitboxes.gd")
var checks := 0
var failed := 0
func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("[FAIL] ", label)
func _initialize() -> void:
    call_deferred("run")
func settle() -> void:
    await physics_frame
    await physics_frame
    await physics_frame
func shoot(y: float = 1.16, mask: int = 32) -> Dictionary:
    var query := PhysicsRayQueryParameters3D.create(Vector3(0, y, 2), Vector3(0, y, -4), mask)
    query.collide_with_areas = true
    query.collide_with_bodies = false
    return root.get_world_3d().direct_space_state.intersect_ray(query)
func hit_owner(hit: Dictionary, target: Node) -> bool:
    return not hit.is_empty() and hit["collider"].get_meta("target", null) == target
func make_person(rigged: bool) -> Node3D:
    var person := Node3D.new()
    root.add_child(person)
    if rigged:
        var rig := HumanoidRig.new()
        person.add_child(rig)
        for entry in HitboxScript.RIG_PARTS:
            var joint := Node3D.new()
            joint.name = entry["bone"]
            rig.add_child(joint)
            # Synthetic pose: test attachment/activation, NOT visual alignment.
            joint.position = Vector3(0, 1.16, 0) - entry["at"]
        HitboxScript.attach(person, rig)
    else:
        HitboxScript.attach(person)
    return person
func run() -> void:
    for rigged in [false, true]:
        var front := make_person(rigged)
        var rear := make_person(rigged)
        rear.position.z = -2
        await settle()
        check(hit_owner(shoot(), front), "live front hit rig=" + str(rigged))
        HitboxScript.set_active(front, false)
        HitboxScript.set_active(front, false)
        await settle()
        check(hit_owner(shoot(), rear), "inactive front cannot shield rear rig=" + str(rigged))
        check(hit_owner(shoot(1.16, 1 | 4 | 32), rear), "weapon mask sees rear rig=" + str(rigged))
        for area in front.get_meta("hitboxes"):
            check(area.collision_layer == 0, "all front areas leave ray layer")
            check(area.collision_mask == 0, "no physical/monitoring mask added")
            check(not area.monitorable and not area.monitoring, "overlap state off")
        HitboxScript.set_active(front, true)
        await settle()
        check(hit_owner(shoot(), front), "reactivated front hit rig=" + str(rigged))
        for area in front.get_meta("hitboxes"):
            check(area.collision_layer == 32 and area.monitorable, "restored exact hitbox layer")
        if not rigged:
            front.remove_meta("hitboxes")
            HitboxScript.set_active(front, false)
            await settle()
            check(hit_owner(shoot(), rear), "legacy child scan disables rays without metadata")
            HitboxScript.set_active(front, true)
            await settle()
            check(hit_owner(shoot(), front), "legacy child scan re-enables rays")
        front.free()
        rear.free()
        await settle()
    var owner := Node3D.new()
    root.add_child(owner)
    var freed := Area3D.new()
    owner.set_meta("hitboxes", [freed])
    freed.free()
    HitboxScript.set_active(owner, false)
    check(true, "freed metadata ignored")
    owner.free()
    print("HITBOX-LIFECYCLE checks=", checks, " failed=", failed)
    quit(1 if failed else 0)
