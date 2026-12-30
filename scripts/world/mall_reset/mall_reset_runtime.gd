extends Node3D
## Four-floor mall action. Keeps legacy mall scores/versioned records separate.
signal built
signal mission_finished(won: bool)
const Guide = preload("res://scripts/world/mall_reset/mall_wayfinding.gd")
const Builder = preload("res://scripts/world/mall_reset/site/site_builder.gd")
const Dressing = preload("res://scripts/world/mall_reset/mall_reset_dressing.gd")
const VisualProfile := preload("res://scripts/world/mall_reset/mall_visual_profile.gd")
const FixtureLighting := preload("res://scripts/world/mall_reset/mall_fixture_lighting.gd")
const Foliage := preload("res://scripts/world/mall_reset/mall_planter_foliage.gd")
const CommercialWalls := preload("res://scripts/world/mall_reset/mall_commercial_walls.gd")
const CharacterPerf = preload("res://scripts/characters/locomotion/character_perf.gd")
const Perf = preload("res://scripts/ui/perf_probe.gd")
const Ui := preload("res://scripts/ui/ui_kit.gd")
const NavigationGate = preload("res://scripts/world/level_sample_builder.gd")
const Interface = preload("res://scripts/world/mall_reset/mall_reset_interface.gd")
const Records = preload("res://scripts/world/mall_reset/mall_reset_records.gd")
const TelemetryRecorder = preload("res://scripts/telemetry/telemetry_recorder.gd")
const DefenseRuntime = preload("res://scripts/telemetry/defense_plan_runtime.gd")
const DATA := "res://data/levels/mall_reset/mall_reset."
@export var encounter_seed := 20261023
@export var spawn_actors := true
@export var spawn_hostiles := true
@export var dress_map := true
@export var realistic_visuals := true
var _pbr_enabled := false
var _fixture_enabled := false
var _finish_v2_enabled := false
var _rooted_foliage_enabled := false
var level: Dictionary
var geometry: Dictionary
var nav: NavigationRegion3D
var player: Player
var buddy: Buddy
var doors: Dictionary = {}
var enemies: Array[Enemy] = []
var evidence: Array[Evidence] = []
var nav_ready := false
var build_finished := false
var failure := ""
var stats: Dictionary = {}
var collected := 0
var mission_over := false
var mission_won := false
var ammo_hud: Label
var hud: Label
var world: Node3D
# Keep imported resources alive for this one roster only. Never share nodes or poses.
const ArmTiles = preload("res://scripts/fps/arms/fps_arm_materials.gd")
var _tiles_worker: Thread
var _navigation_worker: Thread
var prepare_roster := false
var _prepared: Array[Resource] = []
var _start_ms := 0
var interface: CanvasLayer
var use_game_settings := false
var in_menu := false
var with_buddy := true
var daily_key := ""
var elapsed := 0.0
var evidence_complete_at := -1.0
var area_clear_at := -1.0
var last_contact_at := -1.0
var _last_was_surrendering := false
var _last_surrender_seconds := 0.0
var exit_point := Vector3.ZERO
var _hud_signature: Array = []
var _ammo_text := ""
var shots := 0
var hits := 0
var result: Dictionary = {}
var persist_records := false
var telemetry: Node
var defense_assignment: Array = []
var defense_plan_desc: Dictionary = {}
var _taken: Dictionary = {}
var menu_camera: Camera3D

func _ready() -> void:
    process_mode = Node.PROCESS_MODE_PAUSABLE
    _start_ms = Time.get_ticks_msec()
    for pair in [["mall_reset_launch","use_game_settings"],["mall_reset_show_menu","in_menu"],["mall_reset_seed","encounter_seed"],["mall_reset_daily","daily_key"]]:
        if Engine.has_meta(pair[0]):
            set(pair[1],Engine.get_meta(pair[0]))
            Engine.remove_meta(pair[0])
    _make_hud()
    interface = Interface.new()
    interface.runtime = self
    add_child(interface)
    var perf := Perf.new()
    perf.name = "PerfProbe"
    add_child(perf)
    call_deferred("_build")

func anchor(id: String) -> Vector3:
    for row: Dictionary in level.anchors:
        if row.id == id: return vec(row.position)
    push_error("Unknown mall anchor " + id)
    return Vector3(INF,INF,INF)

static func vec(a: Array) -> Vector3:
    return Vector3(a[0],a[1],a[2])

func _build() -> void:
    # Present the loading HUD before synchronous structure/import work.
    await get_tree().process_frame
    await get_tree().process_frame
    var prepare := (spawn_actors or prepare_roster) and not in_menu and not "--mall-cold" in OS.get_cmdline_user_args()
    if prepare and ArmTiles.needs_images() and not OS.has_feature("web"):
        _tiles_worker = Thread.new()
        if _tiles_worker.start(ArmTiles.decode_images)!=OK:
            _tiles_worker = null
            push_warning("Mall arm tiles will load synchronously")
    var sources: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/environment/mall_reset/reused/source-manifest.json"))
    if not sources is Dictionary or not sources.has("files"):
        _fail("Missing source asset manifest")
        return
    for row: Dictionary in sources.files:
        var path: String = "res://"+row.path
        if OS.has_feature("editor"):
            # 工程源态：原始文件在磁盘上，强校验 sha256 防篡改（.source 后缀是
            # 绕开导入器的原始件回退，历史口径保留）。
            var bytes_path := path if FileAccess.file_exists(path) else path+".source"
            if not FileAccess.file_exists(bytes_path) or FileAccess.get_sha256(bytes_path)!=row.sha256:
                _fail("Source asset hash mismatch: "+row.path)
                return
        elif not ResourceLoader.exists(path):
            # 导出包：原始 gltf 不进 pck（重映射为导入产物，FileAccess 看不到，sha256
            # 必不匹配）——在场校验走重映射感知的 ResourceLoader（villa 同口径）。
            _fail("Source asset missing: "+row.path)
            return
    stats.source_assets_verified = sources.files.size()
    level = JSON.parse_string(FileAccess.get_file_as_string(DATA + "level.json"))
    geometry = JSON.parse_string(FileAccess.get_file_as_string(DATA + "geometry.json"))
    if level.is_empty() or geometry.is_empty():
        _fail("Missing map export")
        return
    nav = NavigationRegion3D.new()
    nav.name = "MallNavigation"
    NavigationGate.configure_navigation_region(nav)
    var mesh := NavigationMesh.new()
    mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
    mesh.geometry_collision_mask = 1
    mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
    mesh.cell_size = level.profile.cell_size
    mesh.cell_height = level.profile.cell_height
    mesh.agent_radius = level.profile.nav_radius
    mesh.agent_height = level.profile.nav_height
    mesh.agent_max_climb = level.profile.max_climb
    mesh.agent_max_slope = level.profile.max_slope
    add_child(nav)
    world = Node3D.new()
    world.name = "MallWorld"
    nav.add_child(world)
    Effects.level_root = world
    var builder := Builder.new()
    builder.name = "StructureExport"
    builder.build_on_ready = false
    builder.geometry_path = DATA + "geometry.json"
    world.add_child(builder)
    var dressing := Dressing.new()
    for key in ["wall_ext","wall_int","slab","roof","rail","stair","frame"]:
        var m := StandardMaterial3D.new()
        m.albedo_color = Color("d5d0bf") if key.begins_with("wall") else Color("768087")
        m.roughness = .85
        builder.materials[key] = m
    var wall_material := ShaderMaterial.new()
    wall_material.shader = preload("res://scripts/world/mall_reset/wall_finish.gdshader")
    builder.materials.wall_ext = wall_material
    builder.materials.wall_int = wall_material
    var floor_material := ShaderMaterial.new()
    floor_material.shader = preload("res://scripts/world/mall_reset/terrazzo.gdshader")
    builder.materials.slab = floor_material
    var glass := StandardMaterial3D.new()
    glass.albedo_color = Color(.65,.82,.87,.14)
    glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    glass.cull_mode = BaseMaterial3D.CULL_DISABLED
    glass.roughness = .15
    builder.materials.glass = glass
    _pbr_enabled = realistic_visuals and VisualProfile.enabled()
    dressing.use_realistic_materials = _pbr_enabled
    _finish_v2_enabled = _pbr_enabled and FixtureLighting.enabled() and VisualProfile.finish_v2_enabled()
    dressing.use_finish_v2 = _finish_v2_enabled
    _rooted_foliage_enabled = _finish_v2_enabled and dress_map and Foliage.enabled()
    dressing.use_rooted_foliage = _rooted_foliage_enabled
    dressing.use_unit_box_batches = _rooted_foliage_enabled and CommercialWalls.enabled() and Dressing.unit_box_batches_enabled()
    _fixture_enabled = _pbr_enabled and dress_map and FixtureLighting.enabled()
    dressing.use_local_fixtures = _fixture_enabled
    if _pbr_enabled: VisualProfile.install_structure(builder.materials,_finish_v2_enabled)
    stats.visual_profile = (VisualProfile.FINISH_V2 if _finish_v2_enabled else VisualProfile.VERSION) if _pbr_enabled else "legacy"
    stats.foliage_profile = Foliage.VERSION if _rooted_foliage_enabled else "legacy-spheres"
    stats.commercial_walls = {}
    if _rooted_foliage_enabled and CommercialWalls.enabled():
        var wall_finish := CommercialWalls.install(level,geometry)
        builder.wall_material_overrides = wall_finish.overrides
        stats.commercial_walls = wall_finish.stats
    stats.structure = builder.build()
    builder.get_node("Doors").free()
    for row: Dictionary in geometry.doors:
        var along := Vector3(float(row.along),0,0) if row.axis=="z" else Vector3(0,0,float(row.along))
        var normal := Vector3(0,0,float(row.swing_side)) if row.axis=="z" else Vector3(float(row.swing_side),0,0)
        var direction := signf(along.cross(normal).y)
        var door := Door.create(world,vec(row.hinge),row.width,atan2(-along.z,along.x),direction,row.locked,.12,row.height-.12)
        door.name = row.id.replace(".","_")
        door.set_meta("portal_id",row.id)
        doors[row.id] = door
    stats.dressing = dressing.build(world,level) if dress_map else {}
    if not _glass_physics(builder):
        _fail("Exported glass collider mismatch")
        return
    exit_point = anchor("mall.a.exit")
    if dress_map and _finish_v2_enabled:
        stats.directory_count = Guide.install(world,geometry,dressing,exit_point)
    _architecture_details(dressing,glass)
    _lighting()
    stats.fixture_fittings = FixtureLighting.install_fittings(world,level,geometry,dressing.material("metal_dark"),dressing.material("led_warm")) if _fixture_enabled else {}
    stats.reflection_probes = VisualProfile.install_probes(world, level) if _pbr_enabled else 0
    var map := get_world_3d().navigation_map
    NavigationServer3D.map_set_cell_size(map,mesh.cell_size)
    NavigationServer3D.map_set_cell_height(map,mesh.cell_height)
    await get_tree().physics_frame
    # Parse on the main thread. Own the bake worker so scene teardown can join
    # it before the navigation server shuts down. Publish the mesh after joining.
    var source := NavigationMeshSourceGeometryData3D.new()
    NavigationServer3D.parse_source_geometry_data(mesh,source,nav)
    _navigation_worker = Thread.new()
    var bake_error := _navigation_worker.start(NavigationServer3D.bake_from_source_geometry_data.bind(mesh,source))
    if bake_error != OK:
        _navigation_worker = null
        _fail("Could not start NavMesh bake: " + error_string(bake_error))
        return
    var deadline := Time.get_ticks_msec()+60000
    if prepare:
        await _prepare_resources()
    while _navigation_worker.is_alive() and Time.get_ticks_msec()<deadline:
        await get_tree().process_frame
    if _navigation_worker.is_alive():
        _fail("NavMesh bake timeout; no actors spawned")
        return
    _join_navigation_worker()
    nav.navigation_mesh = mesh
    var ready_deadline := Time.get_ticks_msec()+8000
    var frame := 0
    while Time.get_ticks_msec()<ready_deadline:
        await get_tree().physics_frame
        if frame % 10 == 0: NavigationServer3D.map_force_update(map)
        if NavigationGate.navigation_status(nav).queryable:
            nav_ready = true
            break
        frame += 1
    stats.navigation = NavigationGate.navigation_status(nav)
    if not nav_ready:
        _fail("Navigation server not queryable; no actors spawned")
        return
    # Every mission route must terminate at the requested 3D destination, not another floor.
    stats.routes = []
    for route: Dictionary in level.routes:
        var report := route_report(anchor(route.from),anchor(route.to))
        stats.routes.append(report)
        if not report.ok:
            nav_ready = false
            _fail("Disconnected mission route: "+route.id)
            return
    stats.cover_points = _cover_points()
    if spawn_actors and not in_menu: start_action(use_game_settings)
    if in_menu:
        menu_camera = Camera3D.new()
        menu_camera.position = Vector3(-3,1.7,8)
        add_child(menu_camera)
        menu_camera.look_at(Vector3(-8,1.7,-5))
        menu_camera.current = true
        interface.show_menu()
    Perf.reset_window()
    stats.build_ms = Time.get_ticks_msec()-_start_ms
    build_finished = true
    print("MALL_RESET_READY ",JSON.stringify(stats))
    built.emit()

func _prepare_resources() -> void:
    # Use time already spent waiting for navigation. Load at most one resource per
    # frame and stop as soon as baking completes. Normal spawn retains all checks.
    var paths := PackedStringArray(["res://assets/fps/ak/hands_v4/arms_ads.gltf"])
    if with_buddy or spawn_hostiles:
        const ROOT := "res://assets/characters/hold/"
        var modules: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROOT+"manifest.json"))
        if modules is Dictionary:
            for row: Dictionary in modules.get("modules",[]):
                paths.append(ROOT.path_join(row.path).simplify_path())
        var clips: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROOT+"animations.json"))
        if clips is Dictionary:
            for row: Dictionary in clips.get("clips",{}).values():
                paths.append(ROOT.path_join(row.path))
    var peak := 0
    var total := 0
    for path in paths:
        if not _navigation_worker.is_alive():break
        var tick := Time.get_ticks_usec()
        var resource := ResourceLoader.load(path)
        if resource!=null:_prepared.append(resource)
        var cost := Time.get_ticks_usec()-tick
        peak = maxi(peak,cost)
        total += cost
        await get_tree().process_frame
    var join_tick := Time.get_ticks_usec()
    if _tiles_worker!=null:
        var images: Dictionary = _tiles_worker.wait_to_finish()
        _tiles_worker = null
        ArmTiles.publish_images(images)
    stats.prepared = {"resources":_prepared.size(),"peak_us":peak,"total_us":total,"tile_join_us":Time.get_ticks_usec()-join_tick}

func route_report(a: Vector3, b: Vector3) -> Dictionary:
    if nav == null or not nav_ready: return {"ok":false,"reason":"not_ready"}
    var map := nav.get_navigation_map()
    var sa := NavigationServer3D.map_get_closest_point(map,a)
    var sb := NavigationServer3D.map_get_closest_point(map,b)
    var owner_ok := NavigationServer3D.map_get_closest_point_owner(map,a)==nav.get_rid() and NavigationServer3D.map_get_closest_point_owner(map,b)==nav.get_rid()
    var path := NavigationServer3D.map_get_path(map,sa,sb,true)
    var endpoint := INF if path.is_empty() else path[-1].distance_to(sb)
    return {"ok":owner_ok and sa.distance_to(a)<.55 and sb.distance_to(b)<.55 and endpoint<.25,"points":path.size(),"start_snap":sa.distance_to(a),"end_snap":sb.distance_to(b),"endpoint_error":endpoint,"owner_ok":owner_ok}

func start_action(configured: bool = false) -> void:
    if not nav_ready or player!=null:return
    use_game_settings = configured
    persist_records = configured
    in_menu = false
    if configured:
        GameState.prepare_bot_profile()
        with_buddy = GameState.with_buddy
        if daily_key.is_empty():daily_key = GameState.daily_key()
        if encounter_seed==20261023:encounter_seed = GameState.pending_seed
    if menu_camera!=null:menu_camera.queue_free()
    _apply_variant()
    _spawn_actors()
    _prepared.clear()
    # Bot 学习 P1：重置图不经 main._start_run，记录器在此补装（正式出击口径
    # use_game_settings 才装，与 main 同口径，只加装配、不改任何结算）。
    if use_game_settings and player!=null and TelemetryRecorder.enabled():
        telemetry = TelemetryRecorder.new()
        telemetry.name = "Telemetry"
        add_child(telemetry)
        var tmeta := _telemetry_meta()
        tmeta["map_id"] = "mall"
        tmeta["map_index"] = 3
        tmeta["mode"] = "商场重置 · 证物撤离"
        tmeta["op"] = GameState.op
        tmeta["seed"] = encounter_seed
        tmeta["difficulty"] = GameState.difficulty
        tmeta["defense_plan"] = defense_plan_desc
        tmeta["defense_adaptation"] = GameState.defense_adaptation
        telemetry.begin_round(tmeta)
        telemetry.bind_player(player)
        if not defense_assignment.is_empty():
            TelemetryRecorder.evt("station_assignment",
                {"map": "mall", "assignments": defense_assignment})
    EventBus.stats_shot_fired.connect(func():
        if not mission_over:shots+=1)
    EventBus.stats_shot_hit.connect(func():
        if not mission_over:hits+=1)
    AudioManager.start_ambient()
    Perf.reset_window()
    var net := preload("res://scripts/world/world_net.gd").new()
    net.name = "MallWorldNet"
    add_child(net)

func _spawn_actors() -> void:
    seed(encounter_seed)
    stats.encounter_seed = encounter_seed
    var spawn_tick := CharacterPerf.start()
    player = Player.new()
    player.name = "Player"
    player.position = anchor("mall.a.player")+Vector3.UP*.08
    add_child(player)
    player.cam.current = true
    CharacterPerf.phase("spawn_player",spawn_tick)
    if with_buddy:
        buddy = Buddy.new()
        buddy.name = "Buddy"
        buddy.position = anchor("mall.a.buddy")+Vector3.UP*.08
        add_child(buddy)
    for id in ["mall.a.office","mall.a.evidence"]:
        var item := Evidence.new()
        item.setup("管理办公室记录" if id=="mall.a.office" else "地下仓储账本",anchor(id)+Vector3.UP*.25)
        item.set_meta("mall_objective_id",id)
        add_child(item)
        evidence.append(item)
    EventBus.evidence_taken.connect(_on_evidence_taken)
    if spawn_hostiles:
        # 角店中心布点，每层四店（B1/1F/2F/3F 各 4 个 = 16）。
        # 2026-10-26 修正：旧表只有 14 个点，噩梦档 DIFF_PLAN 要 16 人，索引 14 越界后
        # 刷兵中断（run_started 都不发）。新增两点追加在尾部——标准 12 / 硬核 14 取前缀，
        # 既有难度的种子布点逐字节不动；新点与同层已验点位同构（同店型同中心），生产入口
        # 的 route_report 会逐点从 mall.a.entry 实测可达，不通当场 fail-closed。
        var spots := [Vector3(-17,0,-6),Vector3(17,0,5),Vector3(-17,-3.6,-6),Vector3(17,4.2,-6),Vector3(17,8.4,5),Vector3(-18,8.4,-15),Vector3(17,-3.6,5),Vector3(-17,4.2,5),Vector3(17,0,-5),Vector3(-17,0,5),Vector3(17,4.2,5),Vector3(-17,8.4,-5),Vector3(17,8.4,-5),Vector3(-17,-3.6,5),Vector3(17,-3.6,-5),Vector3(-17,4.2,-5)]
        # Keep the production difficulty table's 12 / 14 / 16 counts, not a second UI-only plan.
        # The unconfigured engineering scene deliberately retains its six-defender baseline.
        var count: int = int(GameState.diff_cfg().enemies) if use_game_settings else 6
        if count > spots.size():
            _fail("Difficulty needs %d encounter slots, table has %d" % [count, spots.size()])
            return
        # Bot 学习 P1 布防接线：计划站位是遥测反推口径，按坐标对齐 spots。
        # 只动「选哪几个点刷」；未生效时 order=原序，下面的循环逐字回退。
        # 投掷微调条目（本图已触发）只记账：敌人无闪光库存可调，见加载器头注。
        var rt := DefenseRuntime.new()
        # 未配置的工程场景保留六人基线，接线只认正式出击口径（与遥测装配同门）。
        rt.setup("mall", GameState.defense_adaptation and use_game_settings)
        defense_plan_desc = rt.describe()
        var dkeys: Array = []
        var dweights: Array = []
        var dstations: Array = []
        var dfloors: Array = []
        for i in spots.size():
            var m := rt.match_by_pos(spots[i])
            dkeys.append("spot#"+str(i))
            dweights.append(float(m["multiplier"]))
            dstations.append(String(m["id"]) if String(m["id"])!="" else "spot#"+str(i))
            dfloors.append(int(m["floor"]))
        var order := rt.choose(dkeys, dweights, count, rt.seed_mix(encounter_seed))
        for n in count:
            var i: int = order[n]
            var at: Vector3 = spots[i]
            spawn_tick = CharacterPerf.start()
            if not route_report(anchor("mall.a.entry"),at).ok:
                _fail("Unreachable encounter slot "+str(i))
                return
            spawn_tick = CharacterPerf.phase("spawn_route",spawn_tick)
            var enemy := Enemy.new()
            enemy.position = at+Vector3.UP*.08
            enemy.behavior = "hold"
            enemy.rotation.y = PI*.5
            add_child(enemy)
            enemies.append(enemy)
            CharacterPerf.phase("spawn_enemy",spawn_tick)
            if rt.active():
                defense_assignment.append({"enemy": "enemy#"+str(n+1),
                    "station": dstations[i], "weight": dweights[i], "floor": dfloors[i]})
    stats.enemy_count = enemies.size()
    EventBus.run_started.emit()
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_evidence_taken(item: Evidence) -> void:
    if mission_over or not evidence.has(item) or _taken.has(item.get_instance_id()):return
    _taken[item.get_instance_id()] = true
    _taken[item.get_meta("mall_objective_id","")] = true
    collected += 1
    if collected == 2: evidence_complete_at = elapsed

func hostiles_remaining() -> int:
    var total := 0
    for enemy in enemies:
        if is_instance_valid(enemy) and not enemy.is_dead and enemy.state!=Enemy.State.ARRESTED: total += 1
    return total

func can_extract(at: Vector3) -> bool:
    return nav_ready and not mission_over and collected==2 and hostiles_remaining()==0 and at.distance_to(exit_point)<Guide.EXIT_RADIUS

func _process(delta: float) -> void:
    if hud==null: return
    if not failure.is_empty():
        hud.text = "商场构建失败（禁止生成角色）："+failure
        return
    if not build_finished:
        hud.text = "正在构建商场与四层导航，请稍候…"
        return
    if player==null:
        hud.text = "商场已就绪 · 检查模式"
        return
    if mission_over: return
    elapsed += delta
    if player.is_dead:
        finish(false)
        return
    var remaining := 0
    var surrendering := 0
    for enemy in enemies:
        if not is_instance_valid(enemy) or enemy.is_dead or enemy.state==Enemy.State.ARRESTED: continue
        remaining += 1
        if enemy.state==Enemy.State.SURRENDER: surrendering += 1
    # Charge the preceding unpaused interval to the last observed state.
    # A surrender can be interrupted. Do not attribute all subsequent time to it.
    if _last_was_surrendering and area_clear_at<0:
        _last_surrender_seconds += delta
    _last_was_surrendering = remaining==1 and surrendering==1
    if remaining==1 and last_contact_at<0: last_contact_at = elapsed
    if remaining==0 and area_clear_at<0: area_clear_at = elapsed
    if collected==2 and remaining==0 and can_extract(player.global_position):
        finish(true)
        return
    if player.weapon_mgr!=null:
        var weapon = player.weapon_mgr.current()
        var ammo := "%02d  /  %d 匣\n%s" % [weapon.ammo_in_mag,weapon.mags_remaining(),"换弹中…" if weapon.is_reloading else "R 换弹 · 滚轮切换"]
        if ammo != _ammo_text:
            _ammo_text = ammo
            ammo_hud.text = ammo
    var floor_id := Guide.floor_for(player.position.y)
    var distance := ceili(player.position.distance_to(exit_point)) if collected==2 and remaining==0 else 0
    var state := [floor_id,int(player.hp),int(elapsed),collected,remaining,surrendering,distance,player.current_interact_text]
    if state==_hud_signature: return
    _hud_signature = state
    var text := "南门商场  /  %s    HP %d    %02d:%02d\n" % [Guide.FLOORS[floor_id],player.hp,int(elapsed)/60,int(elapsed)%60]
    text += "证物 %d/2   ·   待处理 %d   ·   待上铐 %d\n" % [collected,remaining,surrendering]
    text += Guide.instruction(_taken,remaining,surrendering,player.position,exit_point)
    text += "\nF 交互" + ("  ·  F1/F2 队友" if with_buddy else "") + "  ·  M 楼层图  ·  Esc 暂停"
    if not player.current_interact_text.is_empty(): text += "\n"+player.current_interact_text
    hud.text = text

## 遥测局元数据：房间/楼层只读本图 level 数据现成表，组装口径与
## main._telemetry_meta 一致（bounds = [x0,x1,z0,z1]）。
func _telemetry_meta() -> Dictionary:
    var rooms: Array = []
    var covers: Array = []
    var elev: Dictionary = {}
    for f in level.get("floors", []):
        elev[String(f.get("id", ""))] = float(f.get("elevation", 0.0))
    for r in level.get("rooms", []):
        rooms.append({"id": String(r.get("id", "")), "floor_elev": elev.get(String(r.get("floor", "")), 0.0),
            "bounds": r.get("bounds", [])})
    for a in level.get("anchors", []):
        if String(a.get("role", "")) == "cover":
            covers.append({"id": String(a.get("id", "")), "pos": a.get("position", [])})
    for cp in get_tree().get_nodes_in_group("cover_points"):
        var n := cp as Node3D
        if n != null:
            covers.append({"id": "cp_%d" % n.get_instance_id(),
                "pos": [n.global_position.x, n.global_position.y, n.global_position.z]})
    return {"rooms": rooms, "cover_points": covers}

func finish(won: bool) -> void:
    if mission_over: return
    mission_over = true
    mission_won = won
    var arrests := 0
    var kills := 0
    for enemy in enemies:
        if not is_instance_valid(enemy):continue
        if enemy.is_dead:kills+=1
        elif enemy.state==Enemy.State.ARRESTED:arrests+=1
    result = {"version":Records.VERSION,"won":won,"elapsed":elapsed,"evidence":collected,"arrests":arrests,"kills":kills,"shots":shots,"hits":hits,"seed":encounter_seed,"difficulty":GameState.difficulty,"difficulty_name":GameState.diff_name(),"variant":GameState.level_variant,"buddy":with_buddy,"daily":daily_key}
    result["evidence_complete_s"] = evidence_complete_at
    result["area_clear_s"] = area_clear_at
    if last_contact_at>=0 and area_clear_at>=last_contact_at:
        result["last_contact_s"] = area_clear_at-last_contact_at
        result["last_surrender_s"] = _last_surrender_seconds
    if won and area_clear_at>=0 and evidence_complete_at>=0:
        result["return_s"] = maxf(0.0,elapsed-maxf(area_clear_at,evidence_complete_at))
    if telemetry != null:
        telemetry.finish_round(result)
        telemetry.queue_free()
        telemetry = null
    var saved := false
    if persist_records:
        var key := Records.key_for(GameState.difficulty,with_buddy,GameState.level_variant,daily_key)
        var error := Records.store(key,result)
        saved = error==OK
        if not saved:push_warning("Mall result could not be saved: "+str(error))
    interface.show_result(result,saved)
    AudioManager.play_2d("victory" if won else "defeat",-4)
    if player!=null: player.process_mode = Node.PROCESS_MODE_DISABLED
    if buddy!=null: buddy.process_mode = Node.PROCESS_MODE_DISABLED
    for enemy in enemies:
        if is_instance_valid(enemy): enemy.process_mode = Node.PROCESS_MODE_DISABLED
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    mission_finished.emit(won)

func _make_hud() -> void:
    var canvas := CanvasLayer.new()
    canvas.layer = 10 # Above production viewmodel (5), below modal interface (30).
    add_child(canvas)
    # 字号与描边改走 ui_kit（17 / 20 与原来一致，描边从 6 收到主线 HUD 那份 3）：
    # 这一层原本自己 load 字体、自己定 edf2ee / 101820，和主 HUD 不是一套。
    hud = Ui.label(canvas, "正在构建商场与四层导航，请稍候…", Ui.S_BODY, Ui.INK,
        Vector2(18, 18), Vector2(900, 300), HORIZONTAL_ALIGNMENT_LEFT, false, 3)
    ammo_hud = Ui.label(hud, "", Ui.S_LEAD, Ui.INK, Vector2(984, 620), Vector2(260, 60),
        HORIZONTAL_ALIGNMENT_LEFT, true, 3)
func _lighting() -> void:
    var env := WorldEnvironment.new()
    env.name = "MallEnvironment"
    var setting := Environment.new()
    setting.background_mode = Environment.BG_COLOR
    var variant: int = clampi(GameState.level_variant,0,2) if use_game_settings else 1
    setting.background_color = [Color("111b29"),Color("617888"),Color("172331")][variant]
    setting.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    setting.ambient_light_color = Color("d6e2ea")
    setting.ambient_light_energy = [.25,.48,.3][variant]
    setting.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    setting.ssao_enabled = true
    setting.ssao_radius = .9
    setting.ssao_intensity = 1.5
    setting.glow_enabled = true
    setting.glow_intensity = .55
    setting.glow_bloom = .04
    setting.glow_hdr_threshold = 1.1
    if _pbr_enabled: VisualProfile.tune_environment(setting)
    env.environment = setting
    add_child(env)
    var sun := DirectionalLight3D.new()
    sun.name = "MallSun"
    sun.rotation_degrees = Vector3(-55,-30,0)
    sun.light_energy = [.12,.8,.18][variant]
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 65
    add_child(sun)
    stats.fixture_lights = FixtureLighting.install_lights(world,level,_fixture_enabled)
    var marker := Dressing.new()
    if not _finish_v2_enabled:
        marker.sign_at(world,"撤离集合点\n收集两份证物并控制全部嫌犯",anchor("mall.a.exit")+Vector3.UP*2.3)
    # This sign has a real facade panel. Align it with the panel face in M4.
    var entrance := marker.sign_at(world,"南 门 商 场",Vector3(0,3.15,18.305 if _finish_v2_enabled else 18.4))
    entrance.font_size = 40
    entrance.pixel_size = .006
    entrance.modulate = Color("f4ead6")

func _fail(reason: String) -> void:
    failure = reason
    build_finished = true
    push_error("MALL_RESET_FAILED "+reason)
    built.emit()

func _architecture_details(dressing: RefCounted, glass: StandardMaterial3D) -> void:
    # Decorative facade frame: does not create competing room/portal coordinates.
    dressing.box(world,Vector3(16,.5,.35),Vector3(0,3.15,18.12),"metal_dark",false)
    for x in [-6.6,-3.6,3.6,6.6]:
        dressing.box(world,Vector3(.35,3.0,.35),Vector3(x,1.5,18.12),"wood_light",false)
    # Real roof closure above the central void: translucent skylight, not a walk route.
    var edges: Dictionary = {}
    for room: Dictionary in level.rooms:
        match String(room.id):
            "3f.gallery_w":edges.w=room.bounds[1]
            "3f.gallery_e":edges.e=room.bounds[0]
            "3f.gallery_n":edges.n=room.bounds[3]
            "3f.gallery_s":edges.s=room.bounds[2]
    var bounds: Array = [edges.w,edges.e,edges.n,edges.s] if edges.size()==4 else []
    var roof_y := -INF
    for slab: Dictionary in geometry.slabs:
        if slab.get("roof",false):roof_y = maxf(roof_y,float(slab.min[1]))
    if bounds.size()!=4 or not is_finite(roof_y):
        push_error("Missing exported atrium/roof for skylight")
        return
    var width: float = bounds[1]-bounds[0]
    var depth: float = bounds[3]-bounds[2]
    var cx: float = (bounds[0]+bounds[1])*.5
    var cz: float = (bounds[2]+bounds[3])*.5
    var roof: MeshInstance3D = dressing.box(world,Vector3(width,.08,depth),Vector3(cx,roof_y+.05,cz),"glass",true)
    roof.material_override = glass
    roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    for i in 5:
        var x := lerpf(bounds[0],bounds[1],float(i)/4)
        dressing.box(world,Vector3(.09,.15,depth),Vector3(x,roof_y-.03,cz),"metal_dark",false)
    for i in 3:
        var z := lerpf(bounds[2],bounds[3],float(i)/2)
        dressing.box(world,Vector3(width,.15,.09),Vector3(cx,roof_y-.03,z),"metal_dark",false)

func _join_navigation_worker() -> void:
    if _navigation_worker != null:
        _navigation_worker.wait_to_finish()
        _navigation_worker = null

func _exit_tree() -> void:
    _join_navigation_worker()
    if _tiles_worker!=null:
        _tiles_worker.wait_to_finish()
        _tiles_worker = null
    AudioManager.stop_all()
    if not is_instance_valid(Effects.level_root) or is_ancestor_of(Effects.level_root):Effects.level_root = null
    # Exit from a paused scene must never strand the next scene in paused state.
    if get_tree()!=null:get_tree().paused = false

func _glass_physics(builder: Node3D) -> bool:
    var structure := builder.get_node("Structure")
    for window: Dictionary in geometry.windows:
        var body := StaticBody3D.new()
        body.name = "Glass_"+String(window.id).replace(".","_")
        body.collision_layer = 1
        body.collision_mask = 0
        body.set_meta("pen_mat","glass")
        world.add_child(body)
        var center := (vec(window.min)+vec(window.max))*.5
        var moved := 0
        for child in structure.get_children():
            if child is Node3D and child.position.is_equal_approx(center):
                if (child is MeshInstance3D and String(child.name).ends_with("_glass")) or (child is CollisionShape3D and String(child.name).ends_with("_glass_col")):
                    child.reparent(body,true)
                    moved += 1
        if moved!=2:return false
    return true

func _cover_points() -> int:
    var holder := Node3D.new()
    holder.name = "CoverPoints"
    world.add_child(holder)
    holder.set_meta("cover_surveyed",true)
    var space := get_world_3d().direct_space_state
    var capsule := CapsuleShape3D.new()
    capsule.radius = .34
    capsule.height = 1.8
    var total := 0
    for node in world.find_children("*","StaticBody3D",true,false):
        var body := node as StaticBody3D
        if not body.has_meta("mall_cover_box"): continue
        var size: Vector3 = body.get_meta("mall_cover_box")
        for side in [-1.0,1.0]:
            var at := body.global_transform*Vector3(0,-size.y*.5,side*(size.z*.5+.65))
            var map := nav.get_navigation_map()
            if NavigationServer3D.map_get_closest_point_owner(map,at)!=nav.get_rid():continue
            if NavigationServer3D.map_get_closest_point(map,at).distance_to(at)>.35:continue
            var query := PhysicsShapeQueryParameters3D.new()
            query.shape = capsule
            query.collision_mask = 1|4
            query.transform = Transform3D(Basis(),at+Vector3.UP*.92)
            if not space.intersect_shape(query,1).is_empty():continue
            var top: float = body.global_position.y+size.y*.5-at.y
            var eye := at+Vector3.UP*minf(.9,top*.75)
            var target := Vector3(body.global_position.x,eye.y,body.global_position.z)
            var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye,target,1))
            if hit.is_empty() or hit.collider!=body:continue
            var point := Node3D.new()
            holder.add_child(point)
            point.global_position = at
            point.add_to_group("cover_points")
            point.set_meta("normal",(target-eye).normalized())
            point.set_meta("usable",true)
            point.set_meta("block_h",top)
            point.set_meta("blocker",body.get_instance_id())
            point.set_meta("block_key","mall_physics_box")
            total += 1
    return total

func _apply_variant() -> void:
    var env := get_node_or_null("MallEnvironment") as WorldEnvironment
    var sun := get_node_or_null("MallSun") as DirectionalLight3D
    if env==null or sun==null:return
    var variant: int = clampi(GameState.level_variant,0,2) if use_game_settings else 1
    env.environment.background_color = [Color("111b29"),Color("617888"),Color("172331")][variant]
    env.environment.ambient_light_energy = [.25,.48,.3][variant]
    sun.light_energy = [.12,.8,.18][variant]
