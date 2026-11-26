extends RefCounted
## Formal furnished-villa adapter. Legacy builders and their tests remain available.
## Per-scene state is metadata, never a static sample shared across scene reloads.
const World=preload("res://scripts/world/villa_exterior_builder.gd")
const D=preload("res://scripts/world/level_definition.gd")
const O=preload("res://scripts/world/objectives.gd")
const SPEC="res://data/levels/villa_round2_mission.json"
const DefenseRuntime=preload("res://scripts/telemetry/defense_plan_runtime.gd")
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
    # P3 计划-突袭：行动计划面板选定的入口经 Engine meta 传入（同进程跨重载），
    # 覆盖 spec.entry；不改 JSON/存档。锚点存在性在下方 ids 校验里照常验。
    if Engine.has_meta("plan_entry_override"):
        var ov:=String(Engine.get_meta("plan_entry_override"))
        if not ov.is_empty():spec.entry=ov
        Engine.remove_meta("plan_entry_override")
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
    # 时段第 4 档「停电」：进图大部分灯灭、地下设备间配电箱总控（villa_blackout.gd）
    var blackout: Dictionary=preload("res://scripts/world/villa_blackout.gd").apply(s) if preload("res://scripts/world/villa_blackout.gd").is_active() else {}
    if not blackout.is_empty():
        if not bool(blackout.ok):return {"ok":false,"error":String(blackout.error)}
        root.set_meta("villa_blackout",blackout)
    # 可破坏小件：素材库 vendored 模型摆上台面（manifest 强校验，失败即建图失败）
    var props: Dictionary=preload("res://scripts/world/villa_breakable_props.gd").apply(root)
    if not bool(props.ok):return {"ok":false,"error":String(props.error)}
    root.set_meta("villa_breakable_props",props)
    # 二期：可交互家具（贴墙、烘焙后进树）+ 表面扫描扩量的 box 可碎件
    var props2: Dictionary=preload("res://scripts/world/villa_interactive_props.gd").apply(root)
    if not bool(props2.ok):return {"ok":false,"error":String(props2.error)}
    root.set_meta("villa_interactive_props",props2)
    # 主线软墙（墙体破坏丰富化 H）：出厂关闭，别墅逐字不变；
    # --villa-soft-wall 开启才在地下室加一道可炸石膏隔断（不替换验收墙）。
    var softwall: Dictionary=preload("res://scripts/world/villa_soft_wall.gd").apply(s,root)
    if not softwall.is_empty() and not bool(softwall.ok):return {"ok":false,"error":String(softwall.error)}
    if not softwall.is_empty():root.set_meta("villa_soft_wall_result",softwall)
    return {"ok":true}
static func spawn_enemies(root: Node3D, sd: int, plan: Dictionary={}) -> int:
    var spec: Dictionary=root.get_meta("villa_mission_spec")
    var anchors: Array=spec.enemies
    var requested:=int(plan.get("enemies",12))
    # Round-robin floor order guarantees all three floors on every difficulty.
    # No jitter: each authored footprint was checked, and RNG cannot move it into furniture.
    # 噩梦档（vigilant）人数可超锚点数：同锚点的第二/第三人沿侧向分散 1.5~2.0m
    # ——「两三人一组、组内分散」的落点；派生点过 navmesh+胶囊，站不住退回锚点原位。
    # 其余档 amount 仍封顶锚点数，布点逐字不变。
    var amount:=mini(requested,anchors.size())
    var vigilant:=bool(plan.get("vigilant", false))
    if vigilant:
        amount=requested
    var rng:=RandomNumberGenerator.new();rng.seed=sd
    # Bot 学习 P1 布防接线：计划站位是遥测反推口径（derived.*），按坐标对齐
    # 到锚点。只动「先刷哪几个锚点」：amount<锚点数时按倍率抽选子集（原序刷），
    # amount>=锚点数时全池必刷、顺序与原轮转逐字一致（choose 的全序回退）。
    # 未生效时 order=原序，下面的循环与接线前逐字等价（含 rng 消耗序列）。
    var rt:=DefenseRuntime.new()
    rt.setup("villa",GameState.defense_adaptation)
    var dkeys:Array=[];var dweights:Array=[];var dstations:Array=[]
    for row in anchors:
        var apos:=point(root,row.anchor)
        var m:=rt.match_by_pos(apos)
        dkeys.append(String(row.anchor))
        dweights.append(float(m["multiplier"]))
        dstations.append(String(m["id"]) if String(m["id"])!="" else String(row.anchor))
    var order:=rt.choose(dkeys,dweights,mini(amount,anchors.size()),rt.seed_mix(sd))
    var assignment:Array=[]
    var dropped:=0
    for i in amount:
        var ai:int=order[i%order.size()]
        var row: Dictionary=anchors[ai]
        var e:=preload("res://scripts/ai/villa_mission_enemy.gd").new()
        e.name="Villa_"+str(i)
        var pos:=point(root,row.anchor)+Vector3.UP*.03
        if i>=order.size():
            # 复用锚点的组员：多方向×多距离采样（0.7~2.0m），全失败宁可不生成也不叠在人身上
            var spread:=_spread_from(root,pos,rng)
            if spread==Vector3.INF:
                dropped+=1
                continue
            pos=spread
        e.position=pos
        e.kind=Enemy.Kind.MARKSMAN if i<int(plan.get("marksmen",2)) else (Enemy.Kind.RUSH if i<int(plan.get("marksmen",2))+int(plan.get("rush",3)) else Enemy.Kind.RIFLE)
        e.behavior=row.get("behavior","hold")
        e.patrol_points=[e.position]
        e.squad_id=i%3
        e.home_yaw=rng.randf_range(-PI,PI)
        e.rotation.y=e.home_yaw
        root.add_child(e)
        if rt.active():
            assignment.append({"enemy":e.name,"station":dstations[ai],
                "weight":dweights[ai],"floor":rt.floor_for_id(dstations[ai])})
    if dropped>0:
        push_warning("VillaMission: %d 名组员无合法分散点，跳过生成（不叠人）"%dropped)
    if rt.active():
        root.set_meta("defense_assignment",{"map":"villa","assignments":assignment})
    return amount-dropped

## 组内分散的派生点（纯几何 + 局部 rng，不碰全局随机流）：
## 锚点周围 5 个方向 × 3 档距离采样，navmesh 吸附 + 胶囊占位都过才用；
## 全部失败返回 INF（调用方跳过生成 —— 叠在队友身上的敌人比少一个敌人更糟）。
static func _spread_from(root: Node3D, at: Vector3, rng: RandomNumberGenerator) -> Vector3:
    var dirs: Array[Vector3]=[]
    for ang in [0.0,72.0,144.0,216.0,288.0]:
        var r:=deg_to_rad(ang+rng.randf_range(-18.0,18.0))
        dirs.append(Vector3(sin(r),0,cos(r)))
    for dist in [1.9,1.4,0.9]:
        for d in dirs:
            var cand: Vector3=at+d*dist*rng.randf_range(0.9,1.1)
            var map:=root.get_world_3d().navigation_map
            var snap:=NavigationServer3D.map_get_closest_point(map,cand)
            if Vector2(snap.x-cand.x,snap.z-cand.z).length()>.5 or absf(snap.y-cand.y)>.8:continue
            var cap:=CapsuleShape3D.new();cap.radius=.34;cap.height=1.8
            var q:=PhysicsShapeQueryParameters3D.new();q.shape=cap;q.collision_mask=1|4
            q.transform=Transform3D(Basis.IDENTITY,snap+Vector3.UP*.93)
            if root.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():
                return snap+Vector3.UP*.03
    return Vector3.INF
static func spawn_hostages(root: Node3D, _sd: int) -> int:
    var spec: Dictionary=root.get_meta("villa_mission_spec")
    var hostages: Array=[]
    for id in spec.hostages:
        var h:=Hostage.new();h.position=point(root,id)+Vector3.UP*.03;hostages.append(h)
    # 噩梦档：人质挪到门后站立成盾、配看守（见 hostage_guards.gd）；
    # 其余档原地跪绑 —— 两条路径的差别只有这里一个 if，低难度逐字保留旧布点。
    if bool(GameState.diff_cfg().get("vigilant", false)):
        var made:=preload("res://scripts/ai/hostage_guards.gd").arrange(root,hostages,
            func()->Node:return preload("res://scripts/ai/shield_guard.gd").new())
        if made<hostages.size():
            push_warning("VillaMission: %d/%d 人质看守未生成（回退布防）"%[made,hostages.size()])
    for h in hostages:
        root.add_child(h)
    return spec.hostages.size()
static func spawn_evidence(root: Node3D, _sd: int) -> int:
    var spec: Dictionary=root.get_meta("villa_mission_spec")
    for row in spec.evidence:
        var ev:=Evidence.new();ev.setup(row.label,D.vec3(row.position));root.add_child(ev)
    return spec.evidence.size()
static func configure_scenario(row: Dictionary, root: Node3D) -> Dictionary:
    var out:=preload("res://scripts/world/villa_mission_brief.gd").describe(row)
    var s: Dictionary=root.get_meta("villa_mission_spec")
    out.exfil={"center":point(root,s.exit),"radius":1.8,"name":"前院撤离点"}
    out.hold={"center":point(root,s.hold),"radius":2.2,"name":"一层客厅"}
    out.hold_name="一层客厅"
    out.charge={"center":point(root,s.charge),"name":"二层起居室"}
    out.ingress=[]
    for id in s.ingress:out.ingress.append(point(root,id))
    return out

static func make_buddy() -> Buddy:
    return preload("res://scripts/ai/villa_mission_buddy.gd").new()
