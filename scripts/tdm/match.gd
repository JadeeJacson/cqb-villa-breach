extends Node3D

const TeamBot = preload("res://scripts/tdm/team_bot.gd")
const TdmPlayer = preload("res://scripts/tdm/tdm_player.gd")
const TdmHud = preload("res://scripts/tdm/tdm_hud.gd")
const TdmMaps = preload("res://scripts/tdm/tdm_maps.gd")
const TdmSettings = preload("res://scripts/tdm/tdm_settings.gd")
const TdmCareer = preload("res://scripts/tdm/tdm_career.gd")
const DeathRegistry = preload("res://scripts/characters/ragdoll/death_registry.gd")
const RESPAWN_DELAY := 3.0
const PROTECTION_TIME := 2.0
const NAMES := ["你", "蓝队·先锋", "蓝队·侧翼", "蓝队·掩护", "蓝队·游击", "橙队·猎鹰", "橙队·磐石", "橙队·幽灵", "橙队·尖兵", "橙队·守望"]

@export var match_seed := 20261113
@export var score_limit := 100
@export var duration := 600.0
## 对局配置：空 = 读 TdmSettings（独立存档）；测试/入口可整包注入（键缺省回落默认）。
## 覆写键：map / kill_limit / time_limit / loadout —— 语义见 tdm_settings.gd。
var config: Dictionary = {}
var map_id := "cargo"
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
    var ready_result: Dictionary = await map.initialize()
    if not ready_result.ready:
        phase = "error"
        error = str(ready_result.reason)
        push_error("TDM map initialization failed: " + error)
        return
    overview.transform = map.overview_transform()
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
    _feed_clock += delta
    if _feed_clock > 5.0 and not feed.is_empty():
        feed.pop_front()
        _feed_clock = 0.0


func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.physical_keycode == KEY_TAB:
        hud.set_scoreboard(event.pressed)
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
        _eliminate(victim, attacker, head, from_pos, part)
    return {"accepted": true, "killed": killed}


func _registered(actor: Node3D) -> bool:
    if not is_instance_valid(actor) or not actor.is_in_group("tdm_combatants"):
        return false
    var slot: int = actor.slot_id
    return slot >= 0 and slot < roster.size() and roster[slot].actor == actor


func eliminate_environment(victim: Node3D) -> void:
    if phase == "running" and _registered(victim) and not victim.is_dead:
        _eliminate(victim, null, false, victim.global_position + Vector3.UP, "torso")


func _eliminate(victim: Node3D, attacker: Node3D, head: bool, from_pos: Vector3, part: String) -> void:
    var row := roster[int(victim.slot_id)]
    row.deaths += 1
    row.respawn = RESPAWN_DELAY
    if int(victim.slot_id) == 0:
        _player_streak = 0
    var killer_name := "环境"
    var killer_team := -1
    if _registered(attacker) and attacker.team_id != victim.team_id:
        var killer := roster[int(attacker.slot_id)]
        killer.kills += 1
        killer_team = int(killer.team)
        killer_name = str(killer.name)
        scores[killer_team] += 1
        if int(attacker.slot_id) == 0:
            _player_streak += 1
            _best_streak = maxi(_best_streak, _player_streak)
    feed.append({"killer": killer_name, "victim": str(row.name), "team": killer_team, "head": head})
    while feed.size() > 5:
        feed.pop_front()
    _feed_clock = 0.0
    victim.on_eliminated(from_pos, part, head)
    if scores[0] >= score_limit or scores[1] >= score_limit:
        finish_match()


func finish_match() -> void:
    if phase != "running":
        return
    phase = "finished"
    winner = -1 if scores[0] == scores[1] else 0 if scores[0] > scores[1] else 1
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
        "map_id": map_id, "map_name": TdmMaps.display_name(map_id), "career": career}


func _exit_tree() -> void:
    get_tree().paused = false
    if Effects.level_root == self:
        Effects.level_root = null
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
