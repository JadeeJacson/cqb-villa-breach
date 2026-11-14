extends Node3D

const TeamBot = preload("res://scripts/tdm/team_bot.gd")
const TdmPlayer = preload("res://scripts/tdm/tdm_player.gd")
const TdmHud = preload("res://scripts/tdm/tdm_hud.gd")
const TdmMaps = preload("res://scripts/tdm/tdm_maps.gd")
const TdmSettings = preload("res://scripts/tdm/tdm_settings.gd")
const TdmCareer = preload("res://scripts/tdm/tdm_career.gd")
const DeathRegistry = preload("res://scripts/characters/ragdoll/death_registry.gd")
const PROTECTION_TIME := 2.0
const NAMES := ["你", "蓝队·先锋", "蓝队·侧翼", "蓝队·掩护", "蓝队·游击", "橙队·猎鹰", "橙队·磐石", "橙队·幽灵", "橙队·尖兵", "橙队·守望"]

@export var match_seed := 20261113
@export var score_limit := 100
@export var duration := 600.0
## 对局配置：空 = 读 TdmSettings（独立存档）；测试/入口可整包注入（键缺省回落默认）。
## 覆写键：map / kill_limit / time_limit / loadout —— 语义见 tdm_settings.gd。
var config: Dictionary = {}
var map_id := "cargo"
## 模式规则（P1）：tdm/kc/hardpoint/gungame，见 mode_rules.gd。
var rules: RefCounted
var respawn_delay := 3.0
## 独立生涯（tdm_career）：结算一次性记账，HUD 结算屏读这份。
var career: Dictionary = {}
var phase := "loading"
var remaining := 600.0
var scores: Array[int] = [0, 0]
var roster: Array[Dictionary] = []
var feed: Array[Dictionary] = []
var winner := -1
var error := ""
var map: Node3D
var player: Player
var hud: CanvasLayer
var combatants: Node3D
var deaths: Node
var overview: Camera3D
var _rng := RandomNumberGenerator.new()
var _feed_clock := 0.0
var _player_streak := 0
var _best_streak := 0
## 连杀播报（P0）：多杀窗口（4s 内连杀计多杀）+ 近期播报记录（HUD/回归共读）。
var _multikill := 0
var _multikill_left := 0.0
var announcements: Array[String] = []
## 连杀奖励（P2 起步件，CoD 式三档）：3=侦察扫描(6s 敌显形) 5=补给空投(全队补弹)
## 7=区域炮击(3s 警告后轰敌群)。每条命每档只发一次，死亡清账。
var _streak_awards: Dictionary = {}
var _uav_left := 0.0
var _uav_marks: Array = []
var _artillery_left := 0.0
var _artillery_target := Vector3.ZERO
var _artillery_fx: Node3D
## 相机模式（P0 killcam + P1 观战）：player / death / free。
var camera_mode := "player"
var spectate: Node3D
var _last_tab_ms := 0
var _pings: Array = []


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
    Effects.level_root = self
    var base := TdmSettings.read()
    for key in config:
        base[key] = config[key]
    config = base
    map_id = String(config.map)
    score_limit = int(config.kill_limit)
    duration = float(config.time_limit)
    _rng.seed = match_seed
    remaining = duration
    combatants = Node3D.new()
    combatants.name = "Combatants"
    combatants.process_mode = Node.PROCESS_MODE_PAUSABLE
    add_child(combatants)
    deaths = DeathRegistry.new()
    deaths.name = "CharacterDeathRegistry"
    deaths.process_mode = Node.PROCESS_MODE_PAUSABLE
    add_child(deaths)
    deaths.configure_policy(8, 7.0, 4, 8)
    hud = TdmHud.new()
    add_child(hud)
    hud.setup(self)
    hud.restart_requested.connect(restart_match)
    hud.menu_requested.connect(back_to_menu)
    hud.resume_requested.connect(resume_match)
    overview = Camera3D.new()
    overview.far = 450.0
    add_child(overview)
    overview.make_current()
    map = TdmMaps.build(map_id)
    map.name = "TdmMap_" + map_id
    add_child(map)
    respawn_delay = clampf(float(config.get("respawn_delay", 3.0)), 1.0, 8.0)
    var ready_result: Dictionary = await map.initialize()
    if not ready_result.ready:
        phase = "error"
        error = str(ready_result.reason)
        push_error("TDM map initialization failed: " + error)
        return
    overview.transform = map.overview_transform()
    # 规则层等建图完成再建：硬点占点要在导航就绪后吸附（否则 nav 为空）。
    rules = preload("res://scripts/tdm/mode_rules.gd").new(self, String(config.get("mode", "tdm")))
    GraphicsSettings.apply_scene(self)
    for slot in 10:
        roster.append({"slot": slot, "name": NAMES[slot], "team": 0 if slot < 5 else 1,
            "kills": 0, "deaths": 0, "player": slot == 0, "actor": null, "respawn": 0.0})
    for slot in 10:
        if not _spawn(slot):
            phase = "error"
            error = "出生区没有可用的安全落点"
            return
    phase = "running"
    Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _physics_process(delta: float) -> void:
    if phase != "running":
        return
    remaining = maxf(0.0, remaining - delta)
    if remaining <= 0.0:
        finish_match()
        return
    for slot in roster.size():
        var row := roster[slot]
        if is_instance_valid(row.actor) and not row.actor.is_dead:
            continue
        row.respawn = maxf(0.0, float(row.respawn) - delta)
        if row.respawn <= 0.0:
            if not _spawn(slot):
                row.respawn = 0.25
    if _multikill_left > 0.0:
        _multikill_left = maxf(0.0, _multikill_left - delta)
        if _multikill_left <= 0.0:
            _multikill = 0
    rules.tick(delta)
    if _uav_left > 0.0:
        _uav_left = maxf(0.0, _uav_left - delta)
        if _uav_left <= 0.0:
            while not _uav_marks.is_empty():
                var mark: Node = _uav_marks.pop_back()
                if is_instance_valid(mark):
                    mark.queue_free()
    if _artillery_left > 0.0:
        _artillery_left = maxf(0.0, _artillery_left - delta)
        if _artillery_left <= 0.0:
            _artillery_blast()
    if spectate != null:
        spectate.step(delta)
    for i in range(_pings.size() - 1, -1, -1):
        _pings[i].left = float(_pings[i].left) - delta
        if float(_pings[i].left) <= 0.0:
            var node: Node = _pings[i].node
            if is_instance_valid(node):
                node.queue_free()
            _pings.remove_at(i)
    _feed_clock += delta
    if _feed_clock > 5.0 and not feed.is_empty():
        feed.pop_front()
        _feed_clock = 0.0


func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.physical_keycode == KEY_TAB:
        if event.pressed and not event.echo:
            var now := Time.get_ticks_msec()
            if now - _last_tab_ms < 320:
                _toggle_free_cam()
            _last_tab_ms = now
        hud.set_scoreboard(event.pressed)
        get_viewport().set_input_as_handled()
    elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_V:
        # 死亡窗口里 V 在死亡环绕 ↔ 自由飞行之间切（Tab 双击对活人做自由观战）。
        if player != null and player.is_dead:
            _toggle_free_cam()
        get_viewport().set_input_as_handled()
    elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
        if phase == "running":
            pause_match()
        elif phase == "paused":
            resume_match()
        get_viewport().set_input_as_handled()


func pause_match() -> void:
    if phase != "running":
        return
    phase = "paused"
    get_tree().paused = true
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func resume_match() -> void:
    if phase != "paused":
        return
    phase = "running"
    get_tree().paused = false
    Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _spawn(slot: int) -> bool:
    var row := roster[slot]
    var point := choose_spawn(int(row.team))
    if not point.is_finite():
        return false
    var old = row.actor
    # 带布娃娃尸体的旧 bot 不在这里释放：注册表 retire 时由 bot 自己补刀
    # （team_bot._on_corpse_retired），换人不能把尸体从底下抽走。
    if is_instance_valid(old) and not bool(old.get_meta("tdm_ragdoll", false)):
        old.queue_free()
    var actor: CharacterBody3D = TdmPlayer.new() if slot == 0 else TeamBot.new()
    actor.match_controller = self
    actor.team_id = int(row.team)
    actor.slot_id = slot
    actor.position = point
    actor.rotation.y = 0.0 if row.team == 0 else PI
    actor.spawn_protection = PROTECTION_TIME
    row.actor = actor
    row.respawn = 0.0
    combatants.add_child(actor)
    if slot == 0:
        player = actor
        player.cam.make_current()
        camera_mode = "player"
        if spectate != null:
            spectate.queue_free()
            spectate = null
    return true


func choose_spawn(team: int) -> Vector3:
    var best := Vector3.INF
    var best_score := -INF
    for candidate: Vector3 in map.spawn_points(team):
        if not spawn_clear(candidate):
            continue
        var score := _rng.randf_range(0.0, 2.0)
        var nearest := 100.0
        var visible_enemies := 0
        for other: Node3D in opponents(team):
            nearest = minf(nearest, candidate.distance_to(other.global_position))
            var query := PhysicsRayQueryParameters3D.create(candidate + Vector3.UP * 1.5,
                other.global_position + Vector3.UP * 1.2, 1)
            if get_world_3d().direct_space_state.intersect_ray(query).is_empty():
                visible_enemies += 1
        score += nearest - float(visible_enemies) * 60.0
        if score > best_score:
            best = candidate
            best_score = score
    return best


func spawn_clear(point: Vector3) -> bool:
    for row in roster:
        var actor = row.actor
        if is_instance_valid(actor) and not actor.is_dead and actor.global_position.distance_to(point) < 1.1:
            return false
    var shape := CapsuleShape3D.new()
    shape.radius = 0.36
    shape.height = 1.8
    var query := PhysicsShapeQueryParameters3D.new()
    query.shape = shape
    query.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * 0.92)
    query.collision_mask = 1 | 2 | 8
    if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
        return false
    var nav_point := NavigationServer3D.map_get_closest_point(map.nav.get_navigation_map(), point)
    return nav_point.distance_to(point) < 0.3


func opponents(team: int) -> Array[Node3D]:
    var result: Array[Node3D] = []
    for row in roster:
        var actor = row.actor
        if row.team != team and is_instance_valid(actor) and not actor.is_dead:
            result.append(actor)
    return result


func damage_actor(victim: Node3D, amount: float, attacker: Node3D, head: bool,
        from_pos: Vector3, part: String = "torso", impact: Dictionary = {}) -> Dictionary:
    var rejected := {"accepted": false, "killed": false}
    if phase != "running" or not is_finite(amount) or amount <= 0.0:
        return rejected
    if not _registered(victim) or victim.is_dead or victim.spawn_protection > 0.0:
        return rejected
    if is_instance_valid(attacker):
        if not _registered(attacker) or attacker.is_dead or attacker.team_id == victim.team_id:
            return rejected
    victim.hp = maxf(0.0, float(victim.hp) - amount)
    victim.on_hit(from_pos)
    if not victim is Player:
        var position: Vector3 = impact.get("position", victim.global_position + Vector3.UP * 1.2)
        var direction: Vector3 = impact.get("direction", (position - from_pos).normalized())
        Effects.blood(position, direction, victim.get_instance_id())
    var killed: bool = victim.hp <= 0.0
    if killed:
        _eliminate(victim, attacker, head, from_pos, part, impact)
    return {"accepted": true, "killed": killed}


func _registered(actor: Node3D) -> bool:
    if not is_instance_valid(actor) or not actor.is_in_group("tdm_combatants"):
        return false
    var slot: int = actor.slot_id
    return slot >= 0 and slot < roster.size() and roster[slot].actor == actor


func eliminate_environment(victim: Node3D) -> void:
    if phase == "running" and _registered(victim) and not victim.is_dead:
        _eliminate(victim, null, false, victim.global_position + Vector3.UP, "torso")


func _eliminate(victim: Node3D, attacker: Node3D, head: bool, from_pos: Vector3, part: String,
        impact: Dictionary = {}) -> void:
    var row := roster[int(victim.slot_id)]
    row.deaths += 1
    row.respawn = respawn_delay
    if int(victim.slot_id) == 0:
        _player_streak = 0
        _multikill = 0
        _streak_awards.clear()
        var killer_name := str(roster[int(attacker.slot_id)].name) if _registered(attacker) else "环境"
        hud.show_death_info(killer_name, head, bool(impact.get("penetrated", false)))
        _start_death_cam(victim.global_position, attacker if is_instance_valid(attacker) else null)
    var killer_name := "环境"
    var killer_team := -1
    if _registered(attacker) and attacker.team_id != victim.team_id:
        var killer := roster[int(attacker.slot_id)]
        killer.kills += 1
        killer_team = int(killer.team)
        killer_name = str(killer.name)
        rules.credit_kill(int(attacker.slot_id), killer_team, int(victim.slot_id), int(row.team))
        if int(attacker.slot_id) == 0:
            _player_streak += 1
            _best_streak = maxi(_best_streak, _player_streak)
            _award_streak()
            _multikill += 1
            _multikill_left = 4.0
            _announce_multikill()
            if _player_streak in [5, 8, 10]:
                _announce("无人能挡" if _player_streak == 5 else "传奇" if _player_streak == 8 else "主宰",
                    _player_streak / 5)
    feed.append({"killer": killer_name, "victim": str(row.name), "team": killer_team, "head": head,
        "pen": bool(impact.get("penetrated", false))})
    while feed.size() > 5:
        feed.pop_front()
    _feed_clock = 0.0
    victim.on_eliminated(from_pos, part, head)


func finish_match() -> void:
    if phase != "running":
        return
    phase = "finished"
    winner = -1 if scores[0] == scores[1] else 0 if scores[0] > scores[1] else 1
    # 结算屏上不再挂旧 ping：清掉标记层。
    while not _pings.is_empty():
        var ping: Dictionary = _pings.pop_back()
        if is_instance_valid(ping.node):
            ping.node.queue_free()
    # 独立生涯一次性记账（kill 连杀只记玩家）：结算屏从 career 读总数。
    var player_row: Dictionary = roster[0]
    career = TdmCareer.record_match({
        "winner": winner, "player_team": 0, "map_id": map_id,
        "kills": int(player_row.kills), "deaths": int(player_row.deaths),
        "streak": _best_streak,
    })
    combatants.process_mode = Node.PROCESS_MODE_DISABLED
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func restart_match() -> void:
    get_tree().paused = false
    get_tree().reload_current_scene()


func back_to_menu() -> void:
    get_tree().paused = false
    GameState.auto_start = false
    LoadingGate.transition("res://scenes/main.tscn", "返回行动菜单")


## 连杀发奖：每条命每档一次。3=侦察 5=补给 7=炮击。
func _award_streak() -> void:
    var tier := 7 if _player_streak >= 7 else 5 if _player_streak >= 5 else 3 if _player_streak >= 3 else 0
    if tier == 0 or _streak_awards.has(tier):
        return
    _streak_awards[tier] = true
    match tier:
        3:
            _streak_uav()
        5:
            _streak_airdrop()
        7:
            _streak_artillery()


## 侦察扫描：6s 内全部敌方头上顶标记（no_depth_test 穿墙可见）。
func _streak_uav() -> void:
    _uav_left = 6.0
    for row in roster:
        var actor = row.actor
        if not is_instance_valid(actor) or actor is Player or actor.is_dead:
            continue
        if int(row.team) == 0:
            continue
        var mark := Label3D.new()
        mark.name = "UavMark"
        mark.text = "敌"
        mark.font_size = 40
        mark.pixel_size = 0.008
        mark.position.y = 2.3
        mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        mark.no_depth_test = true
        mark.modulate = Color("ff5a4a")
        actor.add_child(mark)
        _uav_marks.append(mark)
    _announce("侦察扫描开启", 3)
    AudioManager.play_2d("buddy_ack", -4.0, 1.25)


## 补给空投：玩家与蓝队 bot 全部弹药补齐。
func _streak_airdrop() -> void:
    if is_instance_valid(player) and player.weapon_mgr != null:
        for w in player.weapon_mgr.weapons:
            if w != null and w.data != null:
                w.ammo_in_mag = w.data.mag_size
                w.mags.clear()
                for i in 3:
                    w.mags.append(w.data.mag_size)
    for row in roster:
        var actor = row.actor
        if is_instance_valid(actor) and not actor is Player and int(row.team) == 0                 and not actor.is_dead and actor._weapon != null:
            actor._ammo = actor._weapon.mag_size
    _announce("补给空投", 5)
    AudioManager.play_2d("buddy_ack", -4.0, 1.4)


## 区域炮击：锁定敌群质心，3s 红圈警告后轰 7m 半径（80 伤，计玩家击杀）。
func _streak_artillery() -> void:
    var center := Vector3.ZERO
    var count := 0
    for row in roster:
        var actor = row.actor
        if is_instance_valid(actor) and not actor is Player and not actor.is_dead                 and int(row.team) != 0:
            center += actor.global_position
            count += 1
    if count == 0:
        return
    _artillery_target = center / float(count)
    _artillery_left = 3.0
    _artillery_fx = Node3D.new()
    _artillery_fx.name = "炮击警报"
    add_child(_artillery_fx)
    _artillery_fx.position = _artillery_target
    var disc := MeshInstance3D.new()
    var cyl := CylinderMesh.new()
    cyl.top_radius = 7.0
    cyl.bottom_radius = 7.0
    cyl.height = 0.05
    disc.mesh = cyl
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color("e0402a")
    mat.emission_enabled = true
    mat.emission = Color("e0402a")
    mat.emission_energy_multiplier = 1.2
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.albedo_color.a = 0.4
    disc.material_override = mat
    _artillery_fx.add_child(disc)
    var tag := Label3D.new()
    tag.text = "炮击警报"
    tag.font_size = 56
    tag.pixel_size = 0.01
    tag.position.y = 2.4
    tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    tag.no_depth_test = true
    tag.modulate = Color("ffb0a0")
    _artillery_fx.add_child(tag)
    _announce("区域炮击", 7)
    AudioManager.play_2d("buddy_engage", -4.0, 0.9)


func _artillery_blast() -> void:
    if is_instance_valid(_artillery_fx):
        _artillery_fx.queue_free()
        _artillery_fx = null
    if phase != "running":
        return
    AudioManager.play_3d("explosion", _artillery_target, -6.0, 1.0, 120.0)
    for row in roster:
        var actor = row.actor
        if is_instance_valid(actor) and not actor is Player and not actor.is_dead                 and int(row.team) != 0 and actor.global_position.distance_to(_artillery_target) <= 7.0:
            damage_actor(actor, 80.0, player, false, _artillery_target, "torso",
                {"position": actor.global_position + Vector3.UP, "direction": Vector3.DOWN})


## 多杀播报文案：2=双杀 3=三杀 4=四杀 5+=暴走。
func _announce_multikill() -> void:
    if _multikill < 2:
        return
    _announce("双杀" if _multikill == 2 else "三杀" if _multikill == 3
        else "四杀" if _multikill == 4 else "暴走", _multikill - 1)


func _announce(text: String, tier: int) -> void:
    announcements.append(text)
    while announcements.size() > 8:
        announcements.pop_front()
    if hud != null:
        hud.announce(text, tier)


func _start_death_cam(pos: Vector3, attacker: Node3D) -> void:
    camera_mode = "death"
    if spectate == null:
        spectate = preload("res://scripts/tdm/spectate_cam.gd").new()
        spectate.process_mode = Node.PROCESS_MODE_PAUSABLE
        add_child(spectate)
    var look := attacker.global_position + Vector3.UP * 1.2 if is_instance_valid(attacker) else pos
    spectate.setup_death(pos + Vector3.UP * 0.8, look)
    spectate.make_current()


## Tab 双击 / 死亡中按 V：自由观战开合。活人进自由观战＝身体原地站立（输入被门）。
func _toggle_free_cam() -> void:
    if camera_mode == "free":
        if player != null and player.is_dead:
            camera_mode = "death"
            if spectate != null:
                spectate.make_current()
        else:
            camera_mode = "player"
            if spectate != null:
                spectate.queue_free()
                spectate = null
            if player != null:
                player.cam.make_current()
        return
    if player == null:
        return
    camera_mode = "free"
    if spectate == null:
        spectate = preload("res://scripts/tdm/spectate_cam.gd").new()
        spectate.process_mode = Node.PROCESS_MODE_PAUSABLE
        add_child(spectate)
    spectate.setup_free(player.cam.global_transform)
    spectate.make_current()


## Ping（P0，Apex 式）：中键标记。点到敌方＝敌人标（全队压上），否则位置标。
func request_ping(from: Vector3, dir: Vector3) -> void:
    if phase != "running" or player == null or player.is_dead:
        return
    var query := PhysicsRayQueryParameters3D.create(from, from + dir * 90.0, 1 | 8 | Hitboxes.LAYER)
    query.collide_with_areas = true
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    var kind := "point"
    var at: Vector3 = from + dir * 24.0
    var pinged: Node3D = null
    if not hit.is_empty():
        at = hit.position
        var collider: Object = hit.collider
        if collider != null and collider.has_meta("target"):
            var person := collider.get_meta("target") as Node3D
            if person != null and person.is_in_group("tdm_combatants")                     and person.team_id != player.team_id and not person.is_dead:
                kind = "enemy"
                pinged = person
                at = person.global_position
    _place_ping(kind, at)
    for row in roster:
        var actor = row.actor
        if is_instance_valid(actor) and not actor is Player                 and actor.team_id == player.team_id and not actor.is_dead:
            actor.notify_ping(kind, at, pinged)
    AudioManager.play_2d("buddy_ack", -6.0, 1.12 if kind == "enemy" else 0.95)


func _place_ping(kind: String, at: Vector3) -> void:
    var holder := Node3D.new()
    holder.name = "Ping_" + kind
    add_child(holder)
    holder.position = at
    var disc := MeshInstance3D.new()
    var cyl := CylinderMesh.new()
    cyl.top_radius = 0.45
    cyl.bottom_radius = 0.45
    cyl.height = 0.03
    disc.mesh = cyl
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color("e04a3a") if kind == "enemy" else Color("4a8fe0")
    mat.emission_enabled = true
    mat.emission = mat.albedo_color
    mat.emission_energy_multiplier = 1.6
    disc.material_override = mat
    holder.add_child(disc)
    var tag := Label3D.new()
    tag.text = "敌人" if kind == "enemy" else "标记"
    tag.font_size = 48
    tag.pixel_size = 0.008
    tag.position.y = 1.6
    tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    tag.modulate = mat.albedo_color.lightened(0.25)
    holder.add_child(tag)
    _pings.append({"node": holder, "left": 8.0})


func get_snapshot() -> Dictionary:
    var rows: Array[Dictionary] = []
    for row in roster:
        var actor = row.actor
        rows.append({"slot": row.slot, "name": row.name, "team": row.team, "kills": row.kills,
            "deaths": row.deaths, "player": row.player, "alive": is_instance_valid(actor) and not actor.is_dead,
            "respawn": row.respawn})
    var hp_value := 0.0
    var ammo := 0
    var reserve := 0
    var weapon_name := ""
    var protection := 0.0
    if is_instance_valid(player):
        hp_value = player.hp
        protection = player.spawn_protection if not player.is_dead else 0.0
        var weapon: Weapon = player.weapon_mgr.current()
        ammo = weapon.ammo_in_mag
        reserve = weapon.reserve_rounds()
        weapon_name = weapon.data.display_name
    return {"phase": phase, "remaining": remaining, "scores": scores.duplicate(), "limit": score_limit,
        "roster": rows, "hp": hp_value, "ammo": ammo, "reserve": reserve, "weapon": weapon_name,
        "protection": protection, "feed": feed.duplicate(), "winner": winner, "error": error,
        "map_id": map_id, "map_name": TdmMaps.display_name(map_id), "career": career,
        "announcements": announcements.duplicate(),
        "mode": String(config.get("mode", "tdm")),
        "mode_name": preload("res://scripts/tdm/mode_rules.gd").display_name(String(config.get("mode", "tdm"))),
        "limit_text": rules.score_label(score_limit) if rules != null else "",
        "zone": rules.zone_status() if rules != null and rules.mode == "hardpoint" else {},
        "zone_hold_0": rules.zone_holder() == 0 if rules != null and rules.mode == "hardpoint" else false,
        "zone_hold_1": rules.zone_holder() == 1 if rules != null and rules.mode == "hardpoint" else false}


func _exit_tree() -> void:
    get_tree().paused = false
    if Effects.level_root == self:
        Effects.level_root = null
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
