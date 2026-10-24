extends RefCounted
## Formal furnished-villa adapter. Legacy builders and their tests remain available.
## Per-scene state is metadata, never a static sample shared across scene reloads.
const World=preload("res://scripts/world/villa_exterior_builder.gd")
const D=preload("res://scripts/world/level_definition.gd")
const O=preload("res://scripts/world/objectives.gd")
const SPEC="res://data/levels/villa_round2_mission.json"
static func read() -> Dictionary:return JSON.parse_string(FileAccess.get_file_as_string(SPEC))
static func point(root: Node3D, id: String) -> Vector3:
    return D.vec3(root.get_meta("villa_mission").definition.anchors[id].position)
static func configure_player(player: Player) -> void:
    # Villa-only skyline: default Player far=90m would clip every distant tower.
    player.cam.far=900.0
static func get_player_entry_for(root: Node3D) -> Vector3:
    return point(root,root.get_meta("villa_mission_spec").entry)+Vector3.UP*.03
static func get_buddy_entry_for(root: Node3D) -> Vector3:
    return point(root,root.get_meta("villa_mission_spec").buddy)+Vector3.UP*.03
static func fit_error(root: Node3D, sample: Dictionary, at: Vector3) -> String:
    var cap:=CapsuleShape3D.new();cap.radius=.34;cap.height=1.8
    var q:=PhysicsShapeQueryParameters3D.new();q.shape=cap;q.collision_mask=1|4
    q.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*.93)
    if not root.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():return "occupied"
    var map:=root.get_world_3d().navigation_map
    var snap:=NavigationServer3D.map_get_closest_point(map,at)
    if NavigationServer3D.map_get_closest_point_owner(map,at)!=sample.nav_region.get_rid():return "wrong_nav_owner"
    if Vector2(at.x-snap.x,at.z-snap.z).length()>.05 or absf(at.y-snap.y)>float(sample.definition.data.profile.max_climb):return "off_nav"
    return ""
static func initialize(root: Node3D) -> Dictionary:
    var spec:=read()
    if spec.get("version")!=1:return {"ok":false,"error":"invalid_mission_version"}
    var s: Dictionary=World.create(root)
    if not s.ok:return s
    var nav: Dictionary=await World.bake(s.root)
    if not nav.ready:return {"ok":false,"error":nav}
    var ids: Array=[spec.entry,spec.buddy,spec.exit,spec.hold,spec.charge]
    ids.append_array(spec.ingress);ids.append_array(spec.hostages)
    for row in spec.enemies:ids.append(row.anchor)
    for row in spec.evidence:ids.append(row.approach)
    for id in ids:
        if not s.definition.anchors.has(id):return {"ok":false,"error":"missing_anchor: "+str(id)}
        var problem:=fit_error(root,s,D.vec3(s.definition.anchors[id].position))
        if not problem.is_empty():return {"ok":false,"error":problem+": "+str(id)}
    for id in s.doors:
        s.doors[id].set_meta("ai_open_from",D.vec3(s.definition.portals[id].start))
    var traffic:=preload("res://scripts/world/villa_door_traffic.gd").new()
    traffic.name="VillaDoorTraffic"
    s.root.add_child(traffic)
    root.set_meta("villa_mission",s)
    root.set_meta("villa_mission_spec",spec)
    return {"ok":true}
static func spawn_enemies(root: Node3D, sd: int, plan: Dictionary={}) -> int:
    var spec: Dictionary=root.get_meta("villa_mission_spec")
    var amount:=mini(int(plan.get("enemies",12)),spec.enemies.size())
    # Round-robin floor order guarantees all three floors on every difficulty.
    # No jitter: each authored footprint was checked, and RNG cannot move it into furniture.
    var rng:=RandomNumberGenerator.new();rng.seed=sd
    for i in amount:
        var row: Dictionary=spec.enemies[i]
        var e:=preload("res://scripts/ai/villa_mission_enemy.gd").new()
        e.name="Villa_"+str(i)
        e.position=point(root,row.anchor)+Vector3.UP*.03
        e.kind=Enemy.Kind.MARKSMAN if i<int(plan.get("marksmen",2)) else (Enemy.Kind.RUSH if i<int(plan.get("marksmen",2))+int(plan.get("rush",3)) else Enemy.Kind.RIFLE)
        e.behavior=row.get("behavior","hold")
        e.patrol_points=[e.position]
        e.squad_id=i%3
        e.home_yaw=rng.randf_range(-PI,PI)
        e.rotation.y=e.home_yaw
        root.add_child(e)
    return amount
static func spawn_hostages(root: Node3D, _sd: int) -> int:
    var spec: Dictionary=root.get_meta("villa_mission_spec")
    for id in spec.hostages:
        var h:=Hostage.new();h.position=point(root,id)+Vector3.UP*.03;root.add_child(h)
    return spec.hostages.size()
static func spawn_evidence(root: Node3D, _sd: int) -> int:
    var spec: Dictionary=root.get_meta("villa_mission_spec")
    for row in spec.evidence:
        var ev:=Evidence.new();ev.setup(row.label,D.vec3(row.position));root.add_child(ev)
    return spec.evidence.size()
static func configure_scenario(row: Dictionary, root: Node3D) -> Dictionary:
    var out:=row.duplicate(true)
    var s: Dictionary=root.get_meta("villa_mission_spec")
    out.exfil={"center":point(root,s.exit),"radius":1.8,"name":"前院撤离点"}
    out.hold={"center":point(root,s.hold),"radius":2.2,"name":"一层客厅"}
    out.hold_name="一层客厅"
    out.charge={"center":point(root,s.charge),"name":"二层起居室"}
    out.ingress=[]
    for id in s.ingress:out.ingress.append(point(root,id))
    out.span_note="整栋别墅 · B1 / 1F / 2F"
    if int(out.op)==O.SWEEP:
        out["villa_extraction"]=true
        out.brief_head="制服整栋嫌犯、收齐三份物证，返回前院绿色撤离圈"
        out.rule="制服全部嫌犯 + 三份物证 + 前院撤离"
        out.story=["书房桌、二层主卧柜面、地下休息室桌面各有一份物证。", "B1、1F、2F 均有嫌犯；搭档协助，不会自动清楼。"]
    elif int(out.op)==O.RESCUE:
        out.brief_head="扶起二层浴室与地下档案室的人质（保留背铐），护送到前院绿色撤离圈"
        out.story=["解救后跟紧他们；8m外会停下等你。"]
    elif int(out.op)==O.HOLD:
        out.brief_head="守住一层客厅黄色区域，增援从外围进入"
    elif int(out.op)==O.RAID:
        out.brief_head="引信结束前收齐三份物证，拆除二层起居室装置"
        out.story=["物证位于书房、主卧和地下休息室；装置在二层起居室。"]
    return out

static func make_buddy() -> Buddy:
    return preload("res://scripts/ai/villa_mission_buddy.gd").new()
