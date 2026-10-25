extends RefCounted
## Opt-in host adapter. Not selected by Missions; full-project integration NOT accepted.
## Reuses original CQB classes without forking their behavior or using AI stubs.
const Geometry = preload("res://scripts/world/depot_reset/geometry.gd")
const PLAYER_ENTRY := Vector3(-13,.06,21)
const BUDDY_ENTRY := Vector3(-14.5,.06,21)

static func initialize(root: Node3D) -> Dictionary:
    var door_script = load("res://scripts/world/door.gd")
    if door_script == null or not door_script.can_instantiate():
        return {"ok":false,"error":"Production Door dependency unavailable; no proxy fallback"}
    var factory := func(parent: Node3D,p: Dictionary) -> void:
        var yaw := 0.0 if p.axis=="x" else -PI*.5
        var hinge := Geometry.v(p.center)-Basis(Vector3.UP,yaw).x*float(p.width)*.5
        var door = door_script.create(parent,hinge,float(p.width),yaw,1.0,bool(p.locked),.02,2.15)
        door.name = p.id
    var data := Geometry.build(root,factory)
    if data.is_empty():
        return {"ok":false,"error":"North Depot blueprint failed validation"}
    await root.get_tree().physics_frame
    Geometry.bake(root)
    var ok: bool = await Geometry.wait_ready(root)
    if ok:
        root.set_meta("depot_cover_audit",Geometry.audit_structural_cover(root))
    return {"ok":ok,"error":"" if ok else "North Depot navigation readiness timeout"}

static func _rng(sd: int,key: String) -> RandomNumberGenerator:
    # Local Godot stream; not claimed equivalent to Python/NumPy generators.
    var rng := RandomNumberGenerator.new()
    rng.seed = sd ^ int(key.hash())
    return rng

static func enemy_layout(sd: int,plan: Dictionary = {}) -> Array:
    var d := Geometry.read_data()
    var candidates: Array = []
    for a in d.anchors:
        if not String(a.id).begins_with("enemy_"):
            continue
        var safe := true
        for h in d.anchors:
            if String(h.id).begins_with("hostage_") and Geometry.v(a.position).distance_to(Geometry.v(h.position))<2.8:
                safe = false
        if safe:
            candidates.append(a.duplicate(true))
    var rng := _rng(sd,"depot-enemy-pick")
    for i in range(candidates.size()-1,0,-1):
        var j := rng.randi_range(0,i)
        var swap = candidates[i]
        candidates[i] = candidates[j]
        candidates[j] = swap
    var count := mini(int(plan.get("enemies",12)),candidates.size())
    var result: Array = candidates.slice(0,maxi(0,count))
    for i in result.size():
        # No forced rush behavior: warehouse begins with defended zones.
        result[i]["kind"] = 2 if i<int(plan.get("marksmen",2)) else 0
    return result

static func spawn_enemies(root: Node3D,sd: int,plan: Dictionary = {}) -> int:
    var script = load("res://scripts/ai/enemy.gd")
    if script == null or not script.can_instantiate():
        push_error("DEPOT production Enemy unavailable; no proxy fallback")
        return -1
    var holder := Node3D.new()
    holder.name = "Enemies"
    root.add_child(holder)
    var layout := enemy_layout(sd,plan)
    var room_ids: Array = []
    for a in layout:
        var actor = script.new()
        actor.name = a.id
        actor.position = Geometry.v(a.position)+Vector3(0,.06,0)
        actor.rotation.y = atan2(-float(a.facing[0]),-float(a.facing[2]))
        actor.kind = int(a.kind)
        actor.behavior = "hold"
        if not room_ids.has(a.room):
            room_ids.append(a.room)
        actor.squad_id = room_ids.find(a.room)
        # No position jitter into untested furniture, and position BEFORE _ready.
        actor.patrol_points.append(actor.position)
        holder.add_child(actor)
    # Existing Enemy._ready uses global RNG for personality, intentionally unchanged.
    # Layout repeatability is NOT a claim of replay-identical AI personality.
    return layout.size()

static func spawn_hostages(root: Node3D,_sd: int) -> int:
    var script = load("res://scripts/ai/hostage.gd")
    if script == null or not script.can_instantiate():
        return -1
    var hostages: Array = []
    for a in Geometry.read_data().anchors:
        if not String(a.id).begins_with("hostage_"):
            continue
        var actor = script.new()
        actor.position = Geometry.v(a.position)+Vector3(0,.06,0)
        actor.name = a.id
        hostages.append(actor)
    # 噩梦档：门后站立人盾 + 看守（与别墅同一条 helper/门控）；其余档原地跪绑
    if bool(GameState.diff_cfg().get("vigilant", false)):
        load("res://scripts/ai/hostage_guards.gd").arrange(root, hostages,
            func() -> Node: return load("res://scripts/ai/shield_guard.gd").new())
    for actor in hostages:
        root.add_child(actor)
    return hostages.size()

static func spawn_evidence(root: Node3D,_sd: int) -> int:
    var script = load("res://scripts/world/evidence.gd")
    if script == null or not script.can_instantiate():
        return -1
    var count := 0
    for a in Geometry.read_data().anchors:
        if not String(a.id).begins_with("evidence_"):
            continue
        var at := Geometry.v(a.stand_position) if a.has("stand_position") else Geometry.v(a.position)+Vector3(0,0,-1.05)
        var item = script.new()
        # Stand top .90 plus evidence half-height .15; not a floating floor pickup.
        item.setup(String(a.id).trim_prefix("evidence_")+" / seized record",at+Vector3(0,1.05,0))
        root.add_child(item)
        count += 1
    return count
