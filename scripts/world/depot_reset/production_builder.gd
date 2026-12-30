extends RefCounted
## Opt-in host adapter. Not selected by Missions; full-project integration NOT accepted.
## Reuses original CQB classes without forking their behavior or using AI stubs.
const Geometry = preload("res://scripts/world/depot_reset/geometry.gd")
const DefenseRuntime = preload("res://scripts/telemetry/defense_plan_runtime.gd")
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

## 候选池提取（enemy_layout 与布防接线共用同一份，池子本身不许接线改动）。
static func _enemy_candidates() -> Array:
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
    return candidates

static func enemy_layout(sd: int,plan: Dictionary = {}) -> Array:
    var candidates: Array = _enemy_candidates()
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

## Bot 学习 P1 布防接线入口：计划未生效 → 原 enemy_layout 逐字回退；
## 生效 → 同一候选池按计划倍率加权抽选（kind 仍按结果序分配，与基线同规则）。
## 返回 [layout, rt]，rt 供 spawn 侧记 station_assignment 审计账。
static func enemy_layout_defense(sd: int,plan: Dictionary = {}) -> Array:
    var rt := DefenseRuntime.new()
    rt.setup("depot",GameState.defense_adaptation)
    if not rt.active():
        return [enemy_layout(sd,plan),rt]
    var candidates: Array = _enemy_candidates()
    var count := mini(int(plan.get("enemies",12)),candidates.size())
    var dkeys: Array = []
    var dweights: Array = []
    for a in candidates:
        dkeys.append(String(a.id))
        dweights.append(rt.weight_for_id(String(a.id)))
    var picked := rt.choose(dkeys,dweights,count,rt.seed_mix(sd))
    var result: Array = []
    for i in picked:
        result.append(candidates[i])
    for i in result.size():
        result[i]["kind"] = 2 if i<int(plan.get("marksmen",2)) else 0
    return [result,rt]

static func spawn_enemies(root: Node3D,sd: int,plan: Dictionary = {}) -> int:
    var script = load("res://scripts/ai/enemy.gd")
    if script == null or not script.can_instantiate():
        push_error("DEPOT production Enemy unavailable; no proxy fallback")
        return -1
    var holder := Node3D.new()
    holder.name = "Enemies"
    root.add_child(holder)
    var wired := enemy_layout_defense(sd,plan)
    var layout: Array = wired[0]
    var rt = wired[1]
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
    if rt.active():
        var assignment: Array = []
        for a in layout:
            assignment.append({"enemy":String(a.id),"station":String(a.id),
                "weight":rt.weight_for_id(String(a.id)),"floor":rt.floor_for_id(String(a.id))})
        root.set_meta("defense_assignment",{"map":"depot","assignments":assignment})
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
