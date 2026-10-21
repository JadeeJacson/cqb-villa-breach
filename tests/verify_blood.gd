extends Node3D
const Blood = preload("res://scripts/vfx/blood_surface.gd")
var checks := 0
var failed := 0
var system: Node3D
func ok(value: bool, label: String) -> void:
    checks += 1
    if not value: failed += 1
    print("OK " if value else "[FAIL] ", label)
func _ready() -> void:
    run.call_deferred()
func box(pos: Vector3, size: Vector3, layer: int = 1) -> StaticBody3D:
    var b := StaticBody3D.new()
    b.position = pos
    b.collision_layer = layer
    var shape := CollisionShape3D.new()
    var form := BoxShape3D.new()
    form.size = size
    shape.shape = form
    b.add_child(shape)
    add_child(b)
    return b
func actor(pos: Vector3) -> Enemy:
    var e := Enemy.new()
    e.position = pos
    add_child(e)
    e.set_process(false)
    e.set_physics_process(false)
    return e
func clear_marks() -> void:
    system.clear()
    await get_tree().process_frame
func spatter() -> MeshInstance3D:
    var list := get_tree().get_nodes_in_group("blood_spatter")
    return list.back() as MeshInstance3D if not list.is_empty() else null
func run() -> void:
    GameState.blood_level = 2
    Effects.level_root = self
    system = Effects.blood_system()
    var ground := box(Vector3(0, -0.1, 0), Vector3(12, 0.2, 12))
    var wall := box(Vector3(0, 1.5, -1.2), Vector3(3, 3, 0.08))
    var far_wall := box(Vector3(10, 1.5, -2.3), Vector3(3, 3, 0.08))
    var lower_floor := box(Vector3(30, -3.3, 0), Vector3(5, 0.2, 5))
    var narrow := box(Vector3(20, -0.1, 0), Vector3(0.35, 0.2, 0.7))
    var slope := box(Vector3(15, -0.1, 0), Vector3(3, 0.2, 3))
    slope.rotation.z = 0.2
    var door := Door.create(self, Vector3(5, 0, 0), 0.9, 0.0)
    await get_tree().physics_frame
    await get_tree().physics_frame
    var q0: int = system.queries
    ok(not system.hit_person(Vector3(INF, 1, 0), Vector3.FORWARD), "reject nonfinite position")
    ok(not system.hit_person(Vector3.ZERO, Vector3.ZERO), "reject zero direction")
    ok(not system.hit_person(Vector3.ZERO, Vector3(NAN, 0, 0)), "reject nonfinite direction")
    ok(system.queries == q0, "invalid input never queries physics")
    ok(system.death_pool(Vector3(INF, 0, 0)) == null, "reject invalid pool origin")
    ok(system.hit_person(Vector3(0, 1.25, 0), Vector3.FORWARD), "valid ballistic hit accepted")
    var mark := spatter()
    ok(mark != null and mark.get_parent() == wall, "spatter belongs to first actual wall")
    if mark != null:
        ok(absf(mark.global_position.z + 1.16) < 0.01, "wall mark at contact, not body origin")
        var expected_diameter := lerpf(0.26, 0.48, 1.16 / 2.0) * 2.0
        ok(is_equal_approx(mark.mesh.get_aabb().size.x, expected_diameter) and is_equal_approx(mark.mesh.get_aabb().size.z, expected_diameter), "wall footprint doubles linear size on full support")
        ok(mark.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "blood casts no shadow")
        ok(system._ray(Vector3(0, 1.25, 0), Vector3(0, 1.25, -2)).get("collider") == wall, "blood cannot block world ray")
        var vertices: PackedVector3Array = mark.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        var good := true
        for v in vertices:
            var p := mark.to_global(v)
            good = good and absf(p.z + 1.157) < 0.005
        ok(good, "wall vertices stay on contacted face")
        var triangles: PackedInt32Array = mark.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
        var a := vertices[triangles[0]]
        var b := vertices[triangles[1]]
        var c := vertices[triangles[2]]
        ok((b - a).cross(c - a).dot(Vector3.UP) < 0.0, "Godot clockwise front-face winding")
    await clear_marks()
    system.hit_person(Vector3(10, 1.25, 0), Vector3.FORWARD)
    ok(system.counts().splats == 0, "wall beyond 2m receives no blood")
    system.hit_person(Vector3(40, 1.25, 0), Vector3.FORWARD)
    ok(system.counts().splats == 0, "open space receives no floating mark")
    await clear_marks()
    ok(system.death_pool(Vector3(30, 0.2, 0)) == null, "lower floor 3m down is not support")
    ok(system.death_pool(Vector3(50, 0.2, 0)) == null, "no ground means no pool")
    system._rng.seed = 123456
    var standard_pool_diameter := 0.0
    var pool := system.death_pool(Vector3(1, 0.2, 1)) as MeshInstance3D
    ok(pool != null and pool.get_parent() == ground, "pool lands on current floor")
    if pool != null:
        standard_pool_diameter = pool.mesh.get_aabb().size.x
        ok(standard_pool_diameter >= 1.4 and standard_pool_diameter <= 2.1 and is_equal_approx(pool.mesh.get_aabb().size.z, standard_pool_diameter), "pool footprint doubles to 1.4-2.1m on full support")
        var mat := pool.material_override as ShaderMaterial
        ok(float(mat.get_shader_parameter("growth")) < 0.3, "pool starts small")
        system._process(8.0)
        ok(is_equal_approx(float(mat.get_shader_parameter("growth")), 1.0), "pool reaches bounded final shape after 8s")
        system._process(25.0)
        ok(is_equal_approx(float(mat.get_shader_parameter("dry")), 1.0), "pool dries without emission")
        ok(not system.is_processing(), "settled marks stop per-frame updates")
    await clear_marks()
    var clipped := system.death_pool(Vector3(20, 0.2, 0)) as MeshInstance3D
    ok(clipped != null, "small stair tread retains supported patch")
    if clipped != null:
        var arrays := clipped.mesh.surface_get_arrays(0)
        var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
        var good := true
        for index in indices:
            var p := narrow.to_local(clipped.to_global(vertices[index]))
            good = good and absf(p.x) <= 0.176 and absf(p.z) <= 0.351
        ok(good, "referenced pool vertices never overhang stair support")
        ok(indices.size() < Blood.POOL_CELLS * Blood.POOL_CELLS * 6, "unsupported triangles actually removed")
        var edge_colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
        var feathered := false
        var opaque := false
        for index in indices:
            feathered = feathered or edge_colors[index].a < 0.01
            opaque = opaque or edge_colors[index].a > 0.99
        ok(feathered and opaque, "clipped narrow patch has feathered boundary and visible interior")
    await clear_marks()
    var sloped := system.death_pool(Vector3(15, 0.2, 0)) as MeshInstance3D
    ok(sloped != null and sloped.get_parent() == slope, "sloped floor accepts pool")
    if sloped != null:
        ok(sloped.global_basis.y.dot(slope.global_basis.y) > 0.99, "pool normal follows slope")
    await clear_marks()
    system.hit_person(Vector3(5.45, 1.1, 1), Vector3.FORWARD)
    var door_mark := spatter()
    ok(door_mark != null and door_mark.get_parent() == door._body, "closed door blocks blood before other surfaces")
    if door_mark != null:
        var local := door_mark.transform
        var before := door_mark.global_position
        door.restore_to(door.global_position, PI * 0.5, 1.0)
        ok(door_mark.transform.is_equal_approx(local), "door mark retains local transform")
        ok(door_mark.global_position.distance_to(before) > 0.3, "door blood follows real door rotation")
    door.restore_to(door.global_position, 0.0, 1.0)
    await get_tree().physics_frame
    await get_tree().physics_frame
    await clear_marks()
    system.hit_person(Vector3(5.87, 1.1, 1), Vector3.FORWARD)
    var edge := spatter()
    ok(edge != null, "door-edge hit keeps visible supported portion")
    if edge != null:
        var arrays := edge.mesh.surface_get_arrays(0)
        var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
        var good := true
        for index in indices:
            var p := door._body.to_local(edge.to_global(vertices[index]))
            good = good and p.x >= -0.001 and p.x <= 0.901 and p.z > 0.029
        ok(good, "door-edge blood cannot extend past panel or onto back")
    await clear_marks()
    ok(system.hit_person(Vector3(0, 1.25, 0), Vector3.FORWARD, 9, 42), "first pellet produces effect")
    var accepted: int = system.accepted_hits
    ok(not system.hit_person(Vector3(0, 1.25, 0), Vector3.FORWARD, 9, 42), "same shot target coalesces pellets")
    ok(system.accepted_hits == accepted, "coalesced pellet creates no extra spray")
    ok(system.hit_person(Vector3(0, 1.25, 0), Vector3.FORWARD, 10, 42), "same shot different target still receives effect")
    await clear_marks()
    seed(3434)
    var expected := [randi(), randi(), randi()]
    seed(3434)
    system.hit_person(Vector3(0, 1.25, 0), Vector3.FORWARD)
    system.death_pool(Vector3(1, 0.2, 1))
    ok([randi(), randi(), randi()] == expected, "VFX never consumes global gameplay RNG")
    await clear_marks()
    for i in range(101):
        system.hit_person(Vector3(0, 1.25, 0), Vector3.FORWARD)
    for i in range(27):
        system.death_pool(Vector3(1, 0.2, 1))
    ok(system.counts().splats == 96, "spatter hard budget 96")
    ok(system.counts().pools == 24, "pool reserved budget 24")
    ok(system.counts().sprays <= 8, "spray hard budget 8")
    system.set_quality(1)
    ok(system.counts().splats <= 32 and system.counts().pools <= 12, "low mode trims existing budgets")
    await clear_marks()
    system.hit_person(Vector3(0, 1.25, 0), Vector3.FORWARD)
    var low_wall := spatter()
    ok(low_wall != null and is_equal_approx(low_wall.mesh.get_aabb().size.x, lerpf(0.26, 0.48, 1.16 / 2.0) * 2.0 * 0.7), "low wall stays 70 percent of enlarged standard")
    system._rng.seed = 123456
    var low_pool := system.death_pool(Vector3(1, 0.2, 1)) as MeshInstance3D
    ok(low_pool != null and is_equal_approx(low_pool.mesh.get_aabb().size.x, standard_pool_diameter * 0.7), "low pool stays 70 percent of enlarged standard")
    system.set_quality(0)
    ok(system.counts() == {"splats": 0, "pools": 0, "sprays": 0}, "off clears all managed effects")
    ok(not system.hit_person(Vector3(0, 1, 0), Vector3.FORWARD), "off rejects new hit")
    ok(system.death_pool(Vector3(1, 0.2, 1)) == null, "off rejects pool")
    system.set_quality(2)
    await get_tree().process_frame
    await integration()
    await clear_marks()
    var menu := PauseMenu.new()
    add_child(menu)
    ok(menu._blood_btn.text == "血迹：标准", "pause label reads current blood setting")
    menu._blood_btn.pressed.emit()
    ok(GameState.blood_level == 0 and menu._blood_btn.text == "血迹：关闭", "pause button switches to off")
    var cfg := ConfigFile.new()
    ok(cfg.load(GameState.SETTINGS_PATH) == OK and int(cfg.get_value("video", "blood_level", -1)) == 0, "blood setting persists in isolated config")
    menu._blood_btn.pressed.emit()
    ok(GameState.blood_level == 1 and menu._blood_btn.text == "血迹：少量", "pause button switches to low")
    menu._blood_btn.pressed.emit()
    ok(GameState.blood_level == 2 and menu._blood_btn.text == "血迹：标准", "pause button switches back to standard")
    menu.queue_free()
    var branch := Node3D.new()
    add_child(branch)
    Effects.level_root = branch
    var next_system := Effects.blood_system()
    ok(next_system != system and next_system.get_parent() == branch, "changing level root replaces manager")
    await get_tree().process_frame
    branch.free()
    Effects.level_root = self
    var rebuilt := Effects.blood_system()
    ok(is_instance_valid(rebuilt) and rebuilt.get_parent() == self, "freed scene leaves no dangling manager")
    rebuilt.clear()
    AudioManager.stop_all()
    await get_tree().create_timer(0.1).timeout
    print("[BLOOD] checks=%d failed=%d" % [checks, failed])
    AudioManager.request_quit(failed)

func integration() -> void:
    var p := Player.new()
    p.position = Vector3(40, 0, 4)
    add_child(p)
    p.set_process(false)
    p.set_physics_process(false)
    var e := actor(Vector3(40, 0, 0))
    var w: Weapon = p.weapon_mgr.weapons[0]
    var original := w.data
    w.data = WeaponData.make_rifle()
    w.data.damage = 1.0
    var context := {"position": Vector3(40, 1.2, 0.15), "direction": Vector3.FORWARD, "shot_id": Effects.next_blood_shot()}
    await get_tree().physics_frame
    await get_tree().physics_frame
    var old_hp := e.hp
    var before: int = system.accepted_hits
    ok(w._fire_bullet(Vector3(40, 1.25, 4), Vector3.FORWARD, Vector3(40, 1.25, 4)), "real player hitscan reaches actual enemy hitbox")
    ok(e.hp < old_hp, "real player shot still damages")
    ok(system.accepted_hits == before + 1, "real player shot forwards impact context")
    w.data.less_lethal = true
    var second := actor(Vector3(45, 0, 0))
    old_hp = second.hp
    before = system.accepted_hits
    w.apply_hit_on_person(second, "torso", 100.0, Vector3(45, 1, 4), context)
    ok(is_equal_approx(second.hp, old_hp), "less-lethal retains original no-hp rule")
    ok(system.accepted_hits == before, "less-lethal never emits ballistic blood")
    before = system.accepted_hits
    e.take_damage(-1, false, Vector3.ZERO, p, "torso", context)
    ok(system.accepted_hits == before, "invalid damage cannot emit blood")
    var b := Buddy.new()
    b.position = Vector3(40, 0, 3)
    add_child(b)
    b.set_process(false)
    b.set_physics_process(false)
    e.state = Enemy.State.COMBAT
    b._target = e
    await get_tree().physics_frame
    await get_tree().physics_frame
    before = system.accepted_hits
    old_hp = e.hp
    seed(20261015)
    for i in 8:
        b._target = e
        b._fire_one_shot()
    ok(e.hp < old_hp, "actual buddy ray damages enemy")
    ok(system.accepted_hits > before, "actual buddy ray shares blood interface")
    # 一枪多个弹丸沿同方向打同一目标：仍逐发结算伤害、只产生一次视觉。
    var tough := actor(Vector3(50, 0, 0))
    tough.hp = 10000.0
    w.data.less_lethal = false
    w._blood_shot_id = Effects.next_blood_shot()
    await get_tree().physics_frame
    await get_tree().physics_frame
    before = system.accepted_hits
    old_hp = tough.hp
    for i in 8:
        w._fire_bullet(Vector3(50, 1.25, 4), Vector3.FORWARD, Vector3(50, 1.25, 4))
    ok(tough.hp < old_hp - 5.0, "multi-pellet damage is not coalesced")
    ok(system.accepted_hits == before + 1, "multi-pellet actual hitscan visual is coalesced")
    GameState.blood_level = 0
    Effects.set_blood_level(0)
    var off := actor(Vector3(55, 0, 0))
    old_hp = off.hp
    w.apply_hit_on_person(off, "torso", 10.0, Vector3(55, 1, 4), context)
    ok(is_equal_approx(off.hp, old_hp - 10.0), "disabled blood does not change damage")
    ok(system.counts().splats == 0 and system.counts().sprays == 0, "disabled production path produces no visuals")
    GameState.blood_level = 2
    Effects.set_blood_level(2)
    w.data = original
