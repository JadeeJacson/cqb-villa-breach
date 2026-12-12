extends CharacterBody3D

const TeamRig = preload("res://scripts/tdm/team_rig.gd")
const CombatStyle = preload("res://scripts/tdm/combat_style.gd")
const TdmAi = preload("res://scripts/tdm/tdm_ai.gd")
const EffectCover = preload("res://scripts/tactics/effect_occlusion.gd")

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
# 档位带来的三项「打得不准」的账（真值表见 tdm_ai.gd）：
#   _spread_floor 散布锥下限、_aim_lag 瞄点滞后、_aim_error_deg 本轮点射系统性偏差
var _spread_floor := 0.0
var _aim_lag := 0.0
var _aim_error_deg := 0.0
var _burst_min := 3
var _burst_max := 6
var _aim_bias := Vector2.ZERO
# 滑铲（机动风格）：沿导航方向的短促爆发 + 蹲姿权重；冷却用对局种子驱动，可复现。
var _slide_t := 0.0
var _slide_speed0 := 0.0
var _slide_cd := 0.0
var _was_engaging := false
# 战术道具（机动风格）：每条命 1 闪光 + 1 破片；致盲/引信/伤害全走真实管线。
var _blind_t := 0.0
var _flash_count := 0
var _frag_count := 0
var _throw_cd := 0.0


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
    var level: Dictionary = TdmAi.row(String(match_controller.config.get("ai_level", TdmAi.DEFAULT)))
    _reaction_scale = float(level["reaction_scale"])
    _spread_scale = float(level["spread_scale"])
    _spread_floor = float(level["spread_floor"])
    _aim_lag = float(level["lag_s"])
    _aim_error_deg = float(level["error_deg"])
    _burst_min = int(level["burst"][0])
    _burst_max = int(level["burst"][1])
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
    _nav.max_speed = maxf(3.6, _movement_speed(false))
    _nav.avoidance_priority = 0.4 + float(slot_id) * 0.04
    _nav.velocity_computed.connect(_move_safe)
    add_child(_nav)
    _build_visual()
    SoundBus.heard.connect(_on_heard)
    EventBus.explosion.connect(_on_explosion)
    # 战术道具按风格配给（每次出生重建实例，天然按命重置）。
    if match_controller.config.get("style", CombatStyle.DEFAULT) == CombatStyle.MOBILE:
        _flash_count = 1
        _frag_count = 1
    _choose_goal()


## 军备竞赛热换枪：进阶后立即换枪（弹药重置满匣、手里的视图拔旧挂新）。
func apply_gun(id: String) -> void:
    if is_dead:
        return
    _gun_id = id
    _weapon = WeaponData.make(id)
    _ammo = _weapon.mag_size
    _reload_clock = 0.0
    _nav.max_speed = maxf(3.6, _movement_speed(false))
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


## 个人战（FFA）：没有队伍，按 slot 给十个可分辨的独立配色（玩家不在 bot 表里）。
const FFA_COLORS: Array[Color] = [
    Color(0.08, 0.35, 0.65), Color(0.78, 0.22, 0.08), Color(0.18, 0.55, 0.25),
    Color(0.62, 0.48, 0.12), Color(0.45, 0.20, 0.60), Color(0.15, 0.55, 0.60),
    Color(0.70, 0.30, 0.45), Color(0.40, 0.45, 0.50), Color(0.55, 0.60, 0.20),
    Color(0.30, 0.30, 0.75),
]


func _ffa_mode() -> bool:
    return match_controller.rules != null and match_controller.rules.mode == "ffa"


func _build_visual() -> void:
    _visual = TeamRig.new()
    _visual.name = "Rig"
    add_child(_visual)
    var color := FFA_COLORS[slot_id % FFA_COLORS.size()] if _ffa_mode() \
        else (Color(0.08, 0.35, 0.65) if team_id == 0 else Color(0.78, 0.22, 0.08))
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
    # 团队玩法只给蓝队（友军）挂名牌；FFA 全员挂——十个独立对手要能认出谁是谁。
    if team_id == 0 or _ffa_mode():
        var tag := Label3D.new()
        tag.text = str(match_controller.roster[slot_id].name)
        tag.font_size = 32
        tag.pixel_size = 0.006
        tag.position.y = 2.12
        tag.modulate = Color(0.35, 0.76, 1.0) if team_id == 0 else color.lightened(0.35)
        tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        tag.no_depth_test = false
        add_child(tag)


func _physics_process(delta: float) -> void:
    if is_dead or not match_controller.controls_active():
        velocity = Vector3.ZERO
        return
    spawn_protection = maxf(0.0, spawn_protection - delta)
    _scan_clock -= delta
    _fire_clock -= delta
    _reaction -= delta
    _memory = maxf(0.0, _memory - delta)
    _goal_clock -= delta
    _tick_reload(delta)
    _blind_t = maxf(0.0, _blind_t - delta)
    _throw_cd = maxf(0.0, _throw_cd - delta)
    if _scan_clock <= 0.0:
        _scan_clock = 0.18 + _rng.randf_range(0.0, 0.06)
        _scan()
    var engaging: bool = is_instance_valid(target) and not target.is_dead
    # 滑铲触发：机动风格、刚进入交战、跑动速度足、在地面、冷却已好。
    _slide_cd = maxf(0.0, _slide_cd - delta)
    if _slide_t <= 0.0 and _slide_cd <= 0.0 and engaging and not _was_engaging \
            and is_on_floor() and Vector2(velocity.x, velocity.z).length() > 3.0 \
            and match_controller.config.get("style", CombatStyle.DEFAULT) == CombatStyle.MOBILE:
        _slide_t = 0.7
        _slide_speed0 = 6.2
        _slide_cd = 5.0 + _rng.randf_range(0.0, 3.0)
        AudioManager.play_3d("step_metal", global_position, -20.0, 0.75, 18.0)
    _was_engaging = engaging
    if engaging:
        var aim_point := _aim_at(target)
        var offset := aim_point - eye_position()
        rotation.y = lerp_angle(rotation.y, atan2(-offset.x, -offset.z), minf(delta * 10.0, 1.0))
        _visual.aim_pitch = atan2(offset.y, Vector2(offset.x, offset.z).length())
        _visual.set_gaze_target(aim_point)
        if _reaction <= 0.0 and _fire_clock <= 0.0 and _reload_clock <= 0.0:
            _try_fire()
        if _reaction <= 0.0 and _blind_t <= 0.0:
            _tick_bot_throw(aim_point, delta)
    else:
        _visual.set_gaze_target(Vector3.ZERO, false)
        _visual.aim_pitch = 0.0
    _tick_bot_objective()
    var objective_interaction: bool = match_controller.rules != null \
        and match_controller.rules.mode == "demolition" and match_controller.rules.interactor == slot_id
    if not objective_interaction and (_goal_clock <= 0.0 or global_position.distance_to(_goal) < 0.9):
        _choose_goal()
    var next := _nav.get_next_path_position()
    var direction := next - global_position
    direction.y = 0.0
    var speed := _movement_speed(engaging)
    if _slide_t > 0.0:
        # 滑铲爆发：沿当前导航方向短促加速衰减到交战速度；滑完回正常步速。
        _slide_t = maxf(0.0, _slide_t - delta)
        speed = maxf(_movement_speed(engaging), _slide_speed0 * (_slide_t / 0.7))
    var wanted := direction.normalized() * speed if direction.length() > 0.15 else Vector3.ZERO
    if objective_interaction:
        wanted = Vector3.ZERO
        _nav.target_position = global_position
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
    _visual.crouch = 1.0 if _slide_t > 0.0 else 0.0   # 滑铲=真蹲姿权重，rig 自己平滑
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


## 档位把「实时直读坐标的自瞄」降级成人类级的滞后估计：
##   1) 瞄点按目标当前速度往回退 _aim_lag 秒 —— 横向变速/急停从此真有回报；
##   2) 整轮点射带一个系统性偏差 _aim_bias（±_aim_error_deg）—— 新兵是"打不散"，
##      不是"随机飘"，所以你会看到一串弹着整体偏一侧。
## 不消耗随机源：偏差在索敌/断点时投一次，这里只做确定性的几何变换。
func _aim_at(actor: Node3D) -> Vector3:
    var point := _aim_point(actor)
    if _aim_lag > 0.0 and actor is CharacterBody3D:
        point -= (actor as CharacterBody3D).velocity * _aim_lag
    if _aim_error_deg > 0.0:
        var dist := global_position.distance_to(actor.global_position)
        if dist > 0.5:
            var fwd := (point - eye_position()).normalized()
            var side := Vector3(-fwd.z, 0.0, fwd.x).normalized()
            var metres := tan(deg_to_rad(_aim_error_deg)) * dist
            point += side * _aim_bias.x * metres + Vector3.UP * _aim_bias.y * metres
    return point


func _reroll_aim_bias() -> void:
    _aim_bias = Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))


func _scan() -> void:
    if _blind_t > 0.0:
        return   # 致盲：不进新目标，等自然恢复（已锁目标在触发时已脱锁）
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
        _reroll_aim_bias()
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
        if mode == "demolition":
            candidate = match_controller.rules.objective_for(slot_id)
            if not candidate.is_finite():
                candidate = _route[_route_index]
            if global_position.distance_to(candidate) < 1.2:
                _hold_long = true
        elif mode == "hardpoint" and _rng.randf() < 0.5:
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


func _tick_bot_objective() -> void:
    if match_controller.rules == null or match_controller.rules.mode != "demolition":
        return
    if is_dead or not match_controller.rules.active_actor(slot_id):
        return
    if match_controller.try_bomb_interact(slot_id):
        _goal_clock = 0.0


func _movement_speed(engaging: bool) -> float:
    if match_controller.config.get("style", CombatStyle.DEFAULT) == CombatStyle.CLASSIC:
        return CombatStyle.movement_speed(String(_weapon.model_kind), false)
    return (3.2 if _reload_clock > 0.0 else 1.7) if engaging else 3.4


func _tick_reload(delta: float) -> void:
    if _reload_clock <= 0.0:
        return
    _reload_clock = maxf(0.0, _reload_clock - delta)
    if _reload_clock == 0.0:
        _ammo = _weapon.mag_size


func _shot_spread() -> float:
    var speed := Vector2(velocity.x, velocity.z).length()
    # 下限是加性的：乘性缩放在「经典风格 + 站定」时基数只剩 0.18°，三档乘完都是激光。
    if match_controller.config.get("style", CombatStyle.DEFAULT) == CombatStyle.CLASSIC:
        return CombatStyle.classic_spread(_weapon, speed, not is_on_floor()) * _spread_scale + _spread_floor
    # 保留机动 AK 的瞄准误差；霰弹等枪不能比自己的举枪散布还准。
    return maxf(1.8 + speed * 0.3, _weapon.spread_ads_deg) * _spread_scale + _spread_floor


## 与 Ballistics.cone_dir 同分布，但不消耗全局随机源（bot 由对局种子驱动）。
func _pellet_direction(base: Vector3, spread: float) -> Vector3:
    if spread <= 0.01:
        return base
    var rad := deg_to_rad(_rng.randf_range(0.0, spread))
    var angle := _rng.randf() * TAU
    var up := Vector3.UP if absf(base.y) < 0.9 else Vector3.RIGHT
    var right := base.cross(up).normalized()
    var true_up := right.cross(base).normalized()
    return (base + right * cos(angle) * tan(rad) + true_up * sin(angle) * tan(rad)).normalized()


## 战术道具（机动风格）：交战且反应已过、未致盲时按距离窗+种子随机出手。
## 出手走真实 Throwable（引信/物理/唯一结算 ExplosionDamage），不做 bot 专属假雷。
func _tick_bot_throw(aim_point: Vector3, _delta: float) -> void:
    if _throw_cd > 0.0 or _flash_count + _frag_count <= 0:
        return
    var dist := global_position.distance_to(aim_point)
    var kind := ""
    if _flash_count > 0 and dist > 6.0 and dist < 20.0 and _rng.randf() < 0.35:
        kind = "flash"
    elif _frag_count > 0 and dist > 4.5 and dist < 16.0 and _rng.randf() < 0.3:
        kind = "frag"
    if kind.is_empty():
        return
    if kind == "flash":
        _flash_count -= 1
    else:
        _frag_count -= 1
    _throw_cd = 6.0
    _spawn_throwable(kind, aim_point)


func _spawn_throwable(kind: String, aim_point: Vector3) -> void:
    var from := eye_position()
    var dir := (aim_point + Vector3.UP * 0.8 - from).normalized()
    var t := Throwable.new()
    t.kind = kind
    t.instigator = self
    var ts := ThrowableData.spec(kind)
    # 与玩家同一套出手约定：launch_dir 是冲量，真实初速 = launch_dir / MASS。
    t.launch_dir = dir * float(ts["throw_speed"]) + Vector3.UP * float(ts["throw_up"])
    Effects.root().add_child(t)
    t.global_position = from + dir * 0.4
    AudioManager.play_3d("throw_pin", global_position, -16.0, 1.0, 14.0)


func _on_explosion(pos: Vector3, is_flash: bool) -> void:
    # 闪光致盲：口径与 Enemy 一致（半径+面向+遮蔽采样），时长读同一张 flash 表。
    if is_dead or not is_flash or match_controller.phase != "running":
        return
    var fs := ThrowableData.spec("flash")
    var d := global_position.distance_to(pos)
    if d >= float(fs["blind_radius"]):
        return
    var facing := -global_transform.basis.z
    var dir := (pos - global_position).normalized()
    if d >= float(fs["blind_close"]) and facing.dot(dir) <= float(fs["blind_dot"]):
        return
    var cover := EffectCover.sample(get_world_3d().direct_space_state, pos,
        PackedVector3Array([eye_position()]), [], EffectCover.SOLID_MASK, true)
    if not cover.ok or float(cover.exposure) <= 0.0:
        return
    _blind_t = maxf(_blind_t, _rng.randf_range(float(fs["blind_min"]), float(fs["blind_max"])))
    target = null   # 致盲即脱锁：不能隔着眼罩继续跟枪


func _try_fire() -> void:
    if is_dead or match_controller.phase != "running" or _reload_clock > 0.0 or _fire_clock > 0.0:
        return
    if not is_instance_valid(target) or target.is_dead:
        return
    var desired := (_aim_at(target) - eye_position()).normalized()
    if (-global_basis.z).dot(Vector3(desired.x, 0.0, desired.z).normalized()) < 0.92:
        return
    if _ammo <= 0:
        _reload_clock = _weapon.reload_time
        AudioManager.play_3d("reload_click", global_position, -18.0, 1.0, 16.0)
        return
    var clear_query := PhysicsRayQueryParameters3D.create(eye_position(), _muzzle.global_position, 1)
    if not get_world_3d().direct_space_state.intersect_ray(clear_query).is_empty():
        _goal_clock = 0.0
        _fire_clock = 0.15
        return
    var origin := eye_position()
    # 选敌仍须 _scan 的视线；已锁定目标的遮挡交给真弹道，不能在此先拒绝木板穿透。
    # 友军停火只看基准瞄准线，不能拿随机丸否决/退款已经发出的整轮齐射。
    var baseline := _shoot_ray(origin, desired)
    if not baseline.is_empty():
        var person: Node = baseline.collider.get_meta("target", baseline.collider)
        if person.is_in_group("tdm_combatants") and person.team_id == team_id:
            _goal_clock = 0.0
            _fire_clock = 0.18
            return
    # damage_actor 可同步触发军备热换枪：这一轮的枪、枪口与随机方向必须先固定。
    var data := _weapon
    var muzzle := _muzzle.global_position
    var spread := _shot_spread()
    var directions: Array[Vector3] = []
    for pellet in data.pellets:
        if data.pellets > 1:
            directions.append(_pellet_direction(desired, spread))
        else:
            # 单丸保留原 AK 的随机调用次序与瞄准偏移。
            var rad := deg_to_rad(spread)
            var direction := desired.rotated(Vector3.UP, _rng.randf_range(-rad, rad))
            directions.append(direction.rotated(global_basis.x, _rng.randf_range(-rad, rad)))
    spawn_protection = 0.0
    _ammo -= 1
    shots_fired += 1
    _burst_left -= 1
    _fire_clock = 60.0 / data.rpm
    if _burst_left <= 0:
        _burst_left = _rng.randi_range(_burst_min, _burst_max)
        _fire_clock += _rng.randf_range(0.25, 0.55)
        _reroll_aim_bias()
    _visual.recoil = 1.0
    for direction in directions:
        _fire_pellet(origin, direction, muzzle, data)
    Effects.muzzle_flash(muzzle)
    AudioManager.play_3d(data.sound_key, muzzle, -12.0, _rng.randf_range(0.97, 1.03), 65.0)
    SoundBus.ping(global_position, SoundBus.GUNSHOT, 1.0, self)


func _shoot_ray(origin: Vector3, direction: Vector3) -> Dictionary:
    var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 60.0,
        1 | 2 | Hitboxes.LAYER | 128, _exclude)
    query.collide_with_areas = true
    return get_world_3d().direct_space_state.intersect_ray(query)


func _fire_pellet(origin: Vector3, direction: Vector3, muzzle: Vector3, data: WeaponData) -> void:
    var pos := origin
    var end := origin + direction * 60.0
    var damage := data.damage
    var penetrated := false
    # 与 Weapon 一样最多两段：可穿一层立面，每次穿透伤害减半；人体/散件一律截停。
    for segment in 2:
        var hit := _shoot_ray(pos, direction)
        if hit.is_empty():
            break
        end = hit.position
        var person: Node = hit.collider.get_meta("target", hit.collider)
        if person.is_in_group("tdm_combatants") and person.team_id == team_id:
            break
        if person.has_method("receive_weapon_hit"):
            var part := str(hit.collider.get_meta("body_part", "torso"))
            part = _torso_behind_limb(hit, part, direction, person)
            var multiplier := data.headshot_mult if part == "head" else data.limb_mult if part.begins_with("limb") else 1.0
            person.receive_weapon_hit(damage * multiplier, part == "head", origin, self, part,
                {"position": hit.position, "direction": direction, "penetrated": penetrated,
                    "anchor": (hit.collider as Node).get_parent()})
            break
        var prop := hit.collider as RigidBody3D
        if prop != null and prop.has_meta("pickup_grip"):
            prop.sleeping = false
            var kick := clampf(data.damage * 0.16, 2.2, 6.5) * (0.55 if data.pellets > 1 else 1.0)
            prop.apply_impulse(direction.normalized() * kick, hit.position - prop.global_position)
            Effects.prop_impact(hit.position, hit.normal)
            break
        if prop is BreakableProp and prop.has_meta("breakable"):
            prop.hit_by_bullet(damage, direction, hit.position)
            Effects.prop_impact(hit.position, hit.normal)
            break
        if hit.collider != null and hit.collider.has_meta("glass_fx"):
            # 玻璃（2026-12-08 制作人第 5 条）：打碎 + 继续往前，判据与玩家那条同源
            # （pen_mat="glass" 的阈值 5，穿透力不够就停在这块玻璃上）。
            var fx: Object = hit.collider.get_meta("glass_fx")
            if fx != null and fx.has_method("shatter"):
                fx.shatter(hit.position, direction)
            if absf(hit.normal.y) > 0.4 \
                    or not Weapon.can_penetrate(data.penetration, String(hit.collider.get_meta("pen_mat", ""))):
                break
            penetrated = true
            damage *= 0.5
            pos = hit.position + direction * 0.08
            continue
        Effects.impact(hit.position, hit.normal, Effects.surf_of(hit))
        var material := String(hit.collider.get_meta("pen_mat", ""))
        if material.is_empty() and bool(hit.collider.get_meta("thin_wall", false)):
            material = "drywall"
        if absf(hit.normal.y) > 0.4 or not Weapon.can_penetrate(data.penetration, material):
            break
        penetrated = true
        damage *= 0.5
        pos = hit.position + direction * 0.08
    Effects.tracer(muzzle, end, true)


## 同玩家：仅同一人的躯干在手臂后 0.45m 内时，举枪臂不抢躯干伤害。
func _torso_behind_limb(hit: Dictionary, part: String, direction: Vector3, person: Node) -> String:
    if not part.begins_with("limb"):
        return part
    var pos: Vector3 = hit.position + direction * 0.02
    var query := PhysicsRayQueryParameters3D.create(pos, pos + direction * 0.45, Hitboxes.LAYER, _exclude)
    query.collide_with_areas = true
    var second := get_world_3d().direct_space_state.intersect_ray(query)
    if not second.is_empty() and second.collider.get_meta("target", second.collider) == person \
            and String(second.collider.get_meta("body_part", "")) == Hitboxes.TORSO:
        return Hitboxes.TORSO
    return part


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
    _drop_gun_prop()
    var direction := (global_position + Vector3.UP - from_pos).normalized()
    # 生产布娃娃（与主线 enemy 同管线）：present_death 成功＝SkinnedCharacter 尸套件
    # （身体/骨架/ragdoll/presenter）已被死亡注册表 adopt（8 具 / 7s，短时口径）。
    # 尸套件留在本 bot 子树里展示——不能 reparent 摘出去：出树会触发
    # character_ragdoll._exit_tree 的 simulator 拆除，骨骼当场释放、控制器变僵尸
    # （death_aftermath/死亡音频随即刷"previously freed"）。bot 不即刻释放，
    # 注册表 retire 时清套件、我们补刀释放 bot 壳（_on_corpse_retired）；
    # match._spawn 换人也不再从尸体底下抽树（tdm_ragdoll 标记）。
    var blast_part := "torso" if part == "grenade" else part
    var blast_origin: Variant = from_pos if part == "grenade" else null
    if _visual.present_death(global_position + Vector3.UP, direction, blast_part, head, _rng.randi(), blast_origin) \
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


## 阵亡掉枪（2026-12-08 制作人第 3 条）：手里那把的皮复制成一件落地道具，
## 走主线 enemy 掉枪的同一条管线 —— Effects.drop_prop（按网格算碰撞盒、9 秒寿命、
## 场上最多 10 件）+ 层 128 + dropped_weapons 组。玩家走过顺手摸一个弹匣
## （Player._tick_ammo_loot；TdmPlayer 原来把它短路成空函数，现已放开）。
## 挂点上的那把同时藏掉，否则尸体手上还留着一把一模一样的。
func _drop_gun_prop() -> void:
    var hand := _visual.joint("Hand_R") if _visual != null else null
    var mount := hand.get_node_or_null("WeaponMount") if hand != null else null
    if mount == null:
        return
    for child in mount.get_children():
        var gun := child as Node3D
        if gun == null or gun == _muzzle:
            continue
        var prop := Effects.drop_prop(gun)
        if prop != null:
            prop.collision_layer = 128
            prop.add_to_group("dropped_weapons")
        gun.visible = false
        return
