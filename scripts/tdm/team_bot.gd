extends CharacterBody3D

const TeamRig = preload("res://scripts/tdm/team_rig.gd")

var match_controller: Node
var team_id := 0
var slot_id := 1
var hp := 100.0
var is_dead := false
var spawn_protection := 2.0
var shots_fired := 0
var distance_travelled := 0.0
var lane := 0
var target: Node3D
var _visual: TeamRig
var _nav: NavigationAgent3D
var _muzzle: Node3D
var _rng := RandomNumberGenerator.new()
var _weapon: WeaponData
var _scan_clock := 0.0
var _reaction := 0.0
var _fire_clock := 0.0
var _burst_left := 4
var _ammo := 30
var _reload_clock := 0.0
var _route: Array[Vector3] = []
var _route_index := 0
var _last_seen := Vector3.ZERO
var _memory := 0.0
var _goal := Vector3.ZERO
var _goal_clock := 0.0
var _stuck_clock := 0.0
var _last_position := Vector3.ZERO
var _step_distance := 0.0
var _exclude: Array[RID] = []
var _corpse_id := -1
var _hold_long := false
var _gun_id := "ak"
var _reaction_scale := 1.0
var _spread_scale := 1.0


func _ready() -> void:
    collision_layer = 8
    collision_mask = 1 | 2 | 8
    add_to_group("tdm_combatants")
    set_meta("target", self)
    _rng.seed = match_controller.match_seed + slot_id * 101 + int(match_controller.roster[slot_id].deaths) * 37
    lane = slot_id % 3
    _route = match_controller.map.route_points(team_id, lane)
    # 装备与 AI 强度由规则层/自定义房决定（gungame 按进度、武器限制按类别）。
    _gun_id = match_controller.rules.gun_for(slot_id) if match_controller.rules != null else "ak"
    _weapon = WeaponData.make(_gun_id)
    _ammo = _weapon.mag_size
    match String(match_controller.config.get("ai_level", "veteran")):
        "rookie":
            _reaction_scale = 1.8
            _spread_scale = 1.55
        "elite":
            _reaction_scale = 0.62
            _spread_scale = 0.72
    _scan_clock = _rng.randf_range(0.05, 0.24)
    _last_position = global_position
    var capsule := CollisionShape3D.new()
    var shape := CapsuleShape3D.new()
    shape.radius = 0.34
    shape.height = 1.8
    capsule.shape = shape
    capsule.position.y = 0.9
    add_child(capsule)
    _nav = NavigationAgent3D.new()
    _nav.radius = 0.4
    _nav.height = 1.8
    _nav.path_desired_distance = 0.45
    _nav.target_desired_distance = 0.65
    _nav.avoidance_enabled = true
    _nav.max_speed = 3.6
    _nav.avoidance_priority = 0.4 + float(slot_id) * 0.04
    _nav.velocity_computed.connect(_move_safe)
    add_child(_nav)
    _build_visual()
    SoundBus.heard.connect(_on_heard)
    _choose_goal()


## 军备竞赛热换枪：进阶后立即换枪（弹药重置满匣、手里的视图拔旧挂新）。
func apply_gun(id: String) -> void:
    if is_dead:
        return
    _gun_id = id
    _weapon = WeaponData.make(id)
    _ammo = _weapon.mag_size
    var mount: Node3D = _visual.joint("Hand_R").get_node("WeaponMount")
    for c in mount.get_children():
        c.queue_free()
    var visual_id := _visual_family()
    var gun_visual := NpcWeaponVisual.held_instance(visual_id)
    if gun_visual != null:
        mount.add_child(gun_visual)
    _muzzle = Node3D.new()
    _muzzle.position.z = NpcWeaponVisual.muzzle_z(visual_id)
    mount.add_child(_muzzle)


## 手里那把的皮：NPC 视觉库只有 ak/br01/vk9/m870 四族，其余 id 按槽类回落
## （行为层走真 _weapon 数据，视觉只是皮）。
func _visual_family() -> String:
    if NpcWeaponVisual.supported(_gun_id):
        return _gun_id
    var kind := String(_weapon.model_kind)
    return "m870" if kind == "shotgun" else ("vk9" if kind == "smg" else "ak")


func _build_visual() -> void:
    _visual = TeamRig.new()
    _visual.name = "Rig"
    add_child(_visual)
    var color := Color(0.08, 0.35, 0.65) if team_id == 0 else Color(0.78, 0.22, 0.08)
    _visual.build({
        "cloth": CharacterMaterials.fabric(color),
        "skin": Effects.mat(Color(0.55, 0.42, 0.34)),
        "vest": CharacterMaterials.fabric(Color(0.10, 0.12, 0.15), true),
        "helmet": CharacterMaterials.rigid(color.darkened(0.3)),
        "boots": CharacterMaterials.rigid(Color(0.07, 0.07, 0.08), true),
    })
    var mount := Node3D.new()
    mount.name = "WeaponMount"
    mount.transform = HumanoidRig.weapon_hand_local()
    _visual.joint("Hand_R").add_child(mount)
    var visual_id := _visual_family()
    var gun := NpcWeaponVisual.held_instance(visual_id)
    if gun != null:
        mount.add_child(gun)
    _muzzle = Node3D.new()
    _muzzle.position.z = NpcWeaponVisual.muzzle_z(visual_id)
    mount.add_child(_muzzle)
    Hitboxes.attach(self, _visual)
    _exclude.append(get_rid())
    for area: Area3D in get_meta("hitboxes"):
        _exclude.append(area.get_rid())
    _visual.set_pose_named("aim")
    _visual.aim_weight = 1.0
    _visual.update(1.0 / 60.0, 0.0)
    if team_id == 0:
        var tag := Label3D.new()
        tag.text = str(match_controller.roster[slot_id].name)
        tag.font_size = 32
        tag.pixel_size = 0.006
        tag.position.y = 2.12
        tag.modulate = Color(0.35, 0.76, 1.0)
        tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        tag.no_depth_test = false
        add_child(tag)


func _physics_process(delta: float) -> void:
    if is_dead or match_controller.phase != "running":
        return
    spawn_protection = maxf(0.0, spawn_protection - delta)
    _scan_clock -= delta
    _fire_clock -= delta
    _reaction -= delta
    _memory = maxf(0.0, _memory - delta)
    _goal_clock -= delta
    if _reload_clock > 0.0:
        _reload_clock -= delta
        if _reload_clock <= 0.0:
            _ammo = _weapon.mag_size
    if _scan_clock <= 0.0:
        _scan_clock = 0.18 + _rng.randf_range(0.0, 0.06)
        _scan()
    var engaging: bool = is_instance_valid(target) and not target.is_dead
    if engaging:
        var aim_point := _aim_point(target)
        var offset := aim_point - eye_position()
        rotation.y = lerp_angle(rotation.y, atan2(-offset.x, -offset.z), minf(delta * 10.0, 1.0))
        _visual.aim_pitch = atan2(offset.y, Vector2(offset.x, offset.z).length())
        _visual.set_gaze_target(aim_point)
        if _reaction <= 0.0 and _fire_clock <= 0.0 and _reload_clock <= 0.0:
            _try_fire()
    else:
        _visual.set_gaze_target(Vector3.ZERO, false)
        _visual.aim_pitch = 0.0
    if _goal_clock <= 0.0 or global_position.distance_to(_goal) < 0.9:
        _choose_goal()
    var next := _nav.get_next_path_position()
    var direction := next - global_position
    direction.y = 0.0
    var speed := 3.4
    if engaging:
        speed = 1.7
        if _reload_clock > 0.0:
            speed = 3.2
    var wanted := direction.normalized() * speed if direction.length() > 0.15 else Vector3.ZERO
    if not engaging and wanted.length_squared() > 0.1:
        rotation.y = lerp_angle(rotation.y, atan2(-wanted.x, -wanted.z), minf(delta * 7.0, 1.0))
    _nav.velocity = wanted
    var travelled := global_position.distance_to(_last_position)
    distance_travelled += travelled
    _step_distance += travelled
    _last_position = global_position
    if travelled < delta * 0.25 and wanted.length() > 0.5:
        _stuck_clock += delta
    else:
        _stuck_clock = 0.0
    if _stuck_clock > 1.5:
        lane = (lane + 1) % 3
        _route = match_controller.map.route_points(team_id, lane)
        _route_index = (_route_index + 1) % _route.size()
        _memory = 0.0
        _goal_clock = 0.0
        _stuck_clock = 0.0
    _visual.recoil = maxf(0.0, _visual.recoil - delta * 7.0)
    _visual.flinch = maxf(0.0, _visual.flinch - delta * 4.0)
    _visual.update(delta, Vector2(velocity.x, velocity.z).length())
    if _step_distance > 1.9:
        _step_distance = 0.0
        AudioManager.play_3d("step_metal", global_position, -23.0, 1.0, 18.0)
        SoundBus.ping(global_position, SoundBus.FOOTWALK, 1.0, self)
    if global_position.y < -4.0:
        match_controller.eliminate_environment(self)


func _move_safe(safe: Vector3) -> void:
    if is_dead or match_controller.phase != "running":
        return
    velocity.x = safe.x
    velocity.z = safe.z
    velocity.y = -0.5 if is_on_floor() else velocity.y - ActorKit.GRAVITY * get_physics_process_delta_time()
    move_and_slide()


func eye_position() -> Vector3:
    return global_position + Vector3.UP * 1.55


func _aim_point(actor: Node3D) -> Vector3:
    if actor is Player:
        return actor.eye_position() - Vector3.UP * 0.35
    return Hitboxes.point_at(actor, Hitboxes.TORSO)


func _scan() -> void:
    var picked: Node3D
    var best := INF
    for other: Node3D in match_controller.opponents(team_id):
        var point := _aim_point(other)
        var distance := global_position.distance_to(other.global_position)
        if distance > 48.0:
            continue
        if distance > 6.0 and (-global_basis.z).dot((point - eye_position()).normalized()) < 0.05:
            continue
        if not _visible(point):
            continue
        var score := distance - (4.0 if other == target else 0.0)
        if score < best:
            picked = other
            best = score
    if picked != target and picked != null:
        _reaction = _rng.randf_range(0.24, 0.46) * _reaction_scale
    target = picked
    if is_instance_valid(target):
        _last_seen = target.global_position
        _memory = 2.5


func _visible(point: Vector3) -> bool:
    var query := PhysicsRayQueryParameters3D.create(eye_position(), point, 1)
    return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Ping 响应（P0）：队友标记即改道/换目标——敌人标优先，位置标给记忆。
func notify_ping(kind: String, at: Vector3, pinged: Node3D = null) -> void:
    if is_dead or match_controller.phase != "running":
        return
    if kind == "enemy" and is_instance_valid(pinged) and not pinged.is_dead:
        target = pinged
        _last_seen = pinged.global_position
    else:
        _last_seen = at
    _memory = 4.0
    _goal_clock = 0.0


func _on_heard(point: Vector3, radius: float, _kind: StringName, source: Node) -> void:
    if is_dead or match_controller.phase != "running" or not is_instance_valid(source):
        return
    if not source.is_in_group("tdm_combatants") or source.team_id == team_id:
        return
    if global_position.distance_to(point) > radius or is_instance_valid(target):
        return
    _last_seen = point
    _memory = 1.5
    _goal_clock = minf(_goal_clock, 0.35)


func _choose_goal() -> void:
    if _route.is_empty():
        return
    var candidate: Vector3
    if is_instance_valid(target) and not target.is_dead:
        var toward := target.global_position - global_position
        toward.y = 0.0
        var side := Vector3(-toward.z, 0.0, toward.x).normalized()
        var sign_side := 1.0 if slot_id % 2 == 0 else -1.0
        candidate = global_position + side * sign_side * _rng.randf_range(1.0, 2.8)
        if toward.length() > 22.0:
            candidate += toward.normalized() * 3.0
        elif toward.length() < 8.0 or _reload_clock > 0.0:
            candidate -= toward.normalized() * 3.0
    elif _memory > 0.0:
        candidate = _last_seen
    else:
        # 模式目标（P1 补强）：bot 也得玩模式——硬点向占点压、杀确认奔狗牌。
        var mode := String(match_controller.rules.mode) if match_controller.rules != null else "tdm"
        if mode == "hardpoint" and _rng.randf() < 0.5:
            var zone: Vector3 = match_controller.rules.zone_status().center
            if global_position.distance_to(zone) > 2.2:
                candidate = zone
            else:
                # 点内架枪：贴点边定驻位、拉长目标周期——不是绕圈巡逻。
                candidate = zone + Vector3(_rng.randf_range(-2.2, 2.2), 0.0, _rng.randf_range(-2.2, 2.2))
                _hold_long = true
        elif mode == "kc" and _rng.randf() < 0.5:
            var tag: Vector3 = match_controller.rules.nearest_tag(global_position)
            if tag.is_finite() and global_position.distance_to(tag) < 28.0:
                candidate = tag
            else:
                if global_position.distance_to(_route[_route_index]) < 1.5:
                    _route_index = (_route_index + 1) % _route.size()
                candidate = _route[_route_index]
        else:
            if global_position.distance_to(_route[_route_index]) < 1.5:
                _route_index = (_route_index + 1) % _route.size()
            candidate = _route[_route_index]
    _goal = NavigationServer3D.map_get_closest_point(_nav.get_navigation_map(), candidate)
    _nav.target_position = _goal
    _goal_clock = _rng.randf_range(2.4, 4.2) if _hold_long else _rng.randf_range(0.9, 1.6)
    _hold_long = false


func _try_fire() -> void:
    if not is_instance_valid(target) or target.is_dead or not _visible(_aim_point(target)):
        return
    var desired := (_aim_point(target) - eye_position()).normalized()
    if (-global_basis.z).dot(Vector3(desired.x, 0.0, desired.z).normalized()) < 0.92:
        return
    if _ammo <= 0:
        _reload_clock = 2.2
        AudioManager.play_3d("reload_click", global_position, -18.0, 1.0, 16.0)
        return
    var clear_query := PhysicsRayQueryParameters3D.create(eye_position(), _muzzle.global_position, 1)
    if not get_world_3d().direct_space_state.intersect_ray(clear_query).is_empty():
        _goal_clock = 0.0
        _fire_clock = 0.15
        return
    var spread := deg_to_rad((1.8 + Vector2(velocity.x, velocity.z).length() * 0.3) * _spread_scale)
    var direction := desired.rotated(Vector3.UP, _rng.randf_range(-spread, spread))
    direction = direction.rotated(global_basis.x, _rng.randf_range(-spread, spread))
    var origin := eye_position()
    var end := origin + direction * 60.0
    var query := PhysicsRayQueryParameters3D.create(origin, end, 1 | 2 | Hitboxes.LAYER, _exclude)
    query.collide_with_areas = true
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    if not hit.is_empty():
        var person: Node = hit.collider.get_meta("target", hit.collider)
        if person.is_in_group("tdm_combatants") and person.team_id == team_id:
            _goal_clock = 0.0
            _fire_clock = 0.18
            return
    spawn_protection = 0.0
    _ammo -= 1
    shots_fired += 1
    _burst_left -= 1
    _fire_clock = 60.0 / _weapon.rpm
    if _burst_left <= 0:
        _burst_left = _rng.randi_range(3, 6)
        _fire_clock += _rng.randf_range(0.25, 0.55)
    _visual.recoil = 1.0
    if not hit.is_empty():
        end = hit.position
        var person: Node = hit.collider.get_meta("target", hit.collider)
        if person.has_method("receive_weapon_hit"):
            var part := str(hit.collider.get_meta("body_part", "torso"))
            var multiplier := _weapon.headshot_mult if part == "head" else _weapon.limb_mult if part.begins_with("limb") else 1.0
            person.receive_weapon_hit(_weapon.damage * multiplier, part == "head", origin, self, part,
                {"position": hit.position, "direction": direction})
        else:
            Effects.impact(hit.position, hit.normal, "metal")
    Effects.tracer(_muzzle.global_position, end, true)
    Effects.muzzle_flash(_muzzle.global_position)
    AudioManager.play_3d(_weapon.sound_key, _muzzle.global_position, -12.0, _rng.randf_range(0.97, 1.03), 65.0)
    SoundBus.ping(global_position, SoundBus.GUNSHOT, 1.0, self)


func receive_weapon_hit(amount: float, head: bool, from_pos: Vector3,
        attacker: Node3D, part: String = "", impact: Dictionary = {}) -> Dictionary:
    return match_controller.damage_actor(self, amount, attacker, head, from_pos, part, impact)


func take_damage(amount: float, head: bool, from_pos: Vector3,
        attacker: Node3D = null, part: String = "", impact: Dictionary = {}) -> void:
    receive_weapon_hit(amount, head, from_pos, attacker, part, impact)


func on_hit(from_pos: Vector3) -> void:
    _visual.flinch = 0.35
    _last_seen = from_pos
    _memory = 2.0
    _goal_clock = 0.0


func on_eliminated(from_pos: Vector3, part: String, head: bool) -> void:
    is_dead = true
    hp = 0.0
    collision_layer = 0
    collision_mask = 0
    _nav.avoidance_enabled = false
    Hitboxes.set_active(self, false)
    var direction := (global_position + Vector3.UP - from_pos).normalized()
    # 生产布娃娃（与主线 enemy 同管线）：present_death 成功＝SkinnedCharacter 尸套件
    # （身体/骨架/ragdoll/presenter）已被死亡注册表 adopt（8 具 / 7s，短时口径）。
    # 尸套件留在本 bot 子树里展示——不能 reparent 摘出去：出树会触发
    # character_ragdoll._exit_tree 的 simulator 拆除，骨骼当场释放、控制器变僵尸
    # （death_aftermath/死亡音频随即刷"previously freed"）。bot 不即刻释放，
    # 注册表 retire 时清套件、我们补刀释放 bot 壳（_on_corpse_retired）；
    # match._spawn 换人也不再从尸体底下抽树（tdm_ragdoll 标记）。
    if _visual.present_death(global_position + Vector3.UP, direction, part, head, _rng.randi()) \
            and _visual.death_registry_id >= 0:
        set_meta("tdm_ragdoll", true)
        _corpse_id = _visual.death_registry_id
        match_controller.deaths.retired.connect(_on_corpse_retired)
    else:
        queue_free()


## 尸体到期（注册表已清套件）：释放 bot 壳。方法回调随 bot 释放自动断开。
func _on_corpse_retired(id: int, _reason: String) -> void:
    if id == _corpse_id and is_instance_valid(self):
        queue_free()
