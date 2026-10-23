extends Node3D
## Standalone integration scene. Does not rewrite old mission IDs, saves, villa or weapons.
signal built
signal mission_finished(won: bool)
const Builder = preload("res://scripts/world/mall_reset/site/site_builder.gd")
const Dressing = preload("res://scripts/world/mall_reset/mall_reset_dressing.gd")
const Perf = preload("res://scripts/ui/perf_probe.gd")
const NavigationGate = preload("res://scripts/world/level_sample_builder.gd")
const DATA := "res://data/levels/mall_reset/mall_reset."
@export var encounter_seed := 20261023
@export var spawn_actors := true
@export var spawn_hostiles := true
@export var dress_map := true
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
var hud: Label
var world: Node3D
var _start_ms := 0

func _ready() -> void:
    _start_ms = Time.get_ticks_msec()
    _make_hud()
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
    var sources: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/environment/mall_reset/reused/source-manifest.json"))
    if not sources is Dictionary or not sources.has("files"):
        _fail("Missing source asset manifest")
        return
    for row: Dictionary in sources.files:
        var path: String = "res://"+row.path
        if not FileAccess.file_exists(path) or FileAccess.get_sha256(path)!=row.sha256:
            _fail("Source asset hash mismatch: "+row.path)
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
    var glass := StandardMaterial3D.new()
    glass.albedo_color = Color(.65,.82,.87,.14)
    glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    glass.cull_mode = BaseMaterial3D.CULL_DISABLED
    glass.roughness = .15
    builder.materials.glass = glass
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
    _architecture_details(dressing,glass)
    _lighting()
    var map := get_world_3d().navigation_map
    NavigationServer3D.map_set_cell_size(map,mesh.cell_size)
    NavigationServer3D.map_set_cell_height(map,mesh.cell_height)
    await get_tree().physics_frame
    # Parse on main thread, bake off-thread, then wait for queryable server ownership.
    var source := NavigationMeshSourceGeometryData3D.new()
    NavigationServer3D.parse_source_geometry_data(mesh,source,nav)
    var result := {"done":false}
    NavigationServer3D.bake_from_source_geometry_data_async(mesh,source,func():result.done=true)
    var deadline := Time.get_ticks_msec()+60000
    while not result.done and Time.get_ticks_msec()<deadline: await get_tree().process_frame
    if not result.done:
        _fail("NavMesh bake timeout; no actors spawned")
        return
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
    if spawn_actors: _spawn_actors()
    Perf.reset_window()
    stats.build_ms = Time.get_ticks_msec()-_start_ms
    build_finished = true
    print("MALL_RESET_READY ",JSON.stringify(stats))
    built.emit()

func route_report(a: Vector3, b: Vector3) -> Dictionary:
    if nav == null or not nav_ready: return {"ok":false,"reason":"not_ready"}
    var map := nav.get_navigation_map()
    var sa := NavigationServer3D.map_get_closest_point(map,a)
    var sb := NavigationServer3D.map_get_closest_point(map,b)
    var owner_ok := NavigationServer3D.map_get_closest_point_owner(map,a)==nav.get_rid() and NavigationServer3D.map_get_closest_point_owner(map,b)==nav.get_rid()
    var path := NavigationServer3D.map_get_path(map,sa,sb,true)
    var endpoint := INF if path.is_empty() else path[-1].distance_to(sb)
    return {"ok":owner_ok and sa.distance_to(a)<.55 and sb.distance_to(b)<.55 and endpoint<.25,"points":path.size(),"start_snap":sa.distance_to(a),"end_snap":sb.distance_to(b),"endpoint_error":endpoint,"owner_ok":owner_ok}

func _spawn_actors() -> void:
    seed(encounter_seed)
    stats.encounter_seed = encounter_seed
    player = Player.new()
    player.name = "Player"
    player.position = anchor("mall.a.player")+Vector3.UP*.08
    add_child(player)
    player.cam.current = true
    buddy = Buddy.new()
    buddy.name = "Buddy"
    buddy.position = anchor("mall.a.buddy")+Vector3.UP*.08
    add_child(buddy)
    for id in ["mall.a.office","mall.a.evidence"]:
        var item := Evidence.new()
        item.setup("管理办公室记录" if id=="mall.a.office" else "地下仓储账本",anchor(id)+Vector3.UP*.25)
        add_child(item)
        evidence.append(item)
    EventBus.evidence_taken.connect(_on_evidence_taken)
    if spawn_hostiles:
        for at in [Vector3(-17,0,-6),Vector3(17,0,5),Vector3(-17,-3.6,-6),Vector3(17,4.2,-6),Vector3(17,8.4,5),Vector3(-18,8.4,-15)]:
            var enemy := Enemy.new()
            enemy.position = at+Vector3.UP*.08
            enemy.behavior = "hold"
            enemy.rotation.y = PI*.5
            add_child(enemy)
            enemies.append(enemy)
    EventBus.run_started.emit()
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_evidence_taken(item: Evidence) -> void:
    if evidence.has(item): collected += 1

func hostiles_remaining() -> int:
    var total := 0
    for enemy in enemies:
        if is_instance_valid(enemy) and not enemy.is_dead and not enemy.out_of_fight(): total += 1
    return total

func can_extract(at: Vector3) -> bool:
    return nav_ready and collected==2 and hostiles_remaining()==0 and at.distance_to(anchor("mall.a.exit"))<2.2

func _process(_delta: float) -> void:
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
    if not mission_over:
        if player.is_dead: finish(false)
        elif can_extract(player.global_position): finish(true)
    var floor_label := "B1" if player.position.y < -1.6 else ("1F" if player.position.y<2.1 else ("2F" if player.position.y<6.3 else "3F"))
    hud.text = "商场重制 · "+floor_label+"  HP %d\n" % player.hp
    hud.text += "管理室 3F / 仓储 B1：证物 %d/2  未控制嫌犯 %d\n" % [collected,hostiles_remaining()]
    hud.text += "清理并收集后，返回南广场东侧撤离点 (5,24)\n"
    hud.text += "WASD 移动 · F 交互 · F1/F2 队友跟随/待命 · Esc 释放鼠标 · F3 性能 · F6 重试 · F5 主菜单\n"+player.current_interact_text
    if mission_over: hud.text += "\n"+("任务完成" if mission_won else "任务失败")+" · F6 重新开始"

func finish(won: bool) -> void:
    if mission_over: return
    mission_over = true
    mission_won = won
    if player!=null: player.process_mode = Node.PROCESS_MODE_DISABLED
    if buddy!=null: buddy.process_mode = Node.PROCESS_MODE_DISABLED
    for enemy in enemies:
        if is_instance_valid(enemy): enemy.process_mode = Node.PROCESS_MODE_DISABLED
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    mission_finished.emit(won)

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode==KEY_ESCAPE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        elif event.keycode==KEY_F5:
            get_tree().paused = false
            GameState.auto_start = false
            get_tree().change_scene_to_file("res://scenes/main.tscn")
        elif event.keycode==KEY_F6: get_tree().reload_current_scene()
    elif event is InputEventMouseButton and event.pressed and not mission_over:
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _make_hud() -> void:
    var canvas := CanvasLayer.new()
    add_child(canvas)
    hud = Label.new()
    hud.position = Vector2(18,18)
    hud.add_theme_font_override("font",load("res://fonts/NotoSansSC-Regular.ttf"))
    hud.add_theme_font_size_override("font_size",19)
    hud.add_theme_color_override("font_shadow_color",Color.BLACK)
    hud.add_theme_constant_override("shadow_offset_x",2)
    hud.add_theme_constant_override("shadow_offset_y",2)
    canvas.add_child(hud)
    var cross := Label.new()
    cross.text = "+"
    cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    cross.position = Vector2(638,348)
    canvas.add_child(cross)

func _lighting() -> void:
    var env := WorldEnvironment.new()
    var setting := Environment.new()
    setting.background_mode = Environment.BG_COLOR
    setting.background_color = Color("303c46")
    setting.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    setting.ambient_light_color = Color("d6e2ea")
    setting.ambient_light_energy = .55
    env.environment = setting
    add_child(env)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-55,-30,0)
    sun.light_energy = .85
    sun.shadow_enabled = true
    add_child(sun)
    for floor: Dictionary in level.floors:
        for x in [-17.0,0.0,17.0]:
            var light := OmniLight3D.new()
            light.position = Vector3(x,float(floor.elevation)+2.8,0)
            light.omni_range = 20
            light.light_energy = 1.3
            light.light_color = Color("ffe4bb")
            light.shadow_enabled = false
            world.add_child(light)
    var marker := Dressing.new()
    marker.sign_at(world,"撤离集合点\n收集两份证物并控制全部嫌犯",anchor("mall.a.exit")+Vector3.UP*2.3)
    marker.sign_at(world,"南门 · 商场重制\n1F 零售 / 2F 生活 / 3F 餐饮 / B1 后勤",Vector3(0,3,18.15))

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
    var roof: MeshInstance3D = dressing.box(world,Vector3(12,.08,8),Vector3(0,12.65,0),"glass",true)
    roof.material_override = glass
    roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    for x in [-6.0,-3.0,0.0,3.0,6.0]:
        dressing.box(world,Vector3(.09,.15,8),Vector3(x,12.57,0),"metal_dark",false)
    for z in [-4.0,0.0,4.0]:
        dressing.box(world,Vector3(12,.15,.09),Vector3(0,12.57,z),"metal_dark",false)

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
