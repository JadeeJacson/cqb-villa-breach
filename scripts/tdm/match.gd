extends Node3D

const TeamBot = preload("res://scripts/tdm/team_bot.gd")
const TdmPlayer = preload("res://scripts/tdm/tdm_player.gd")
const TdmHud = preload("res://scripts/tdm/tdm_hud.gd")
const TdmMaps = preload("res://scripts/tdm/tdm_maps.gd")
const TdmSettings = preload("res://scripts/tdm/tdm_settings.gd")
const TdmCareer = preload("res://scripts/tdm/tdm_career.gd")
const DeathRegistry = preload("res://scripts/characters/ragdoll/death_registry.gd")
const TdmPerks = preload("res://scripts/tdm/tdm_perks.gd")
const CombatStyle = preload("res://scripts/tdm/combat_style.gd")
const BombRules = preload("res://scripts/tdm/bomb_rules.gd")
const ModeRules = preload("res://scripts/tdm/mode_rules.gd")
const PROTECTION_TIME := 2.0
## 呼吸回血（2026-12-08 制作人第 1 条）：几秒没挨打就把血慢慢补回满。
## 玩家与 bot 走同一套（对称），所以这是一条模式规则而不是玩家特权；
## 爆破模式不做 —— 回合制，残血留到下一回合是它的玩法。
const REGEN_DELAY := 5.0      # 距上次挨打多久之后才开始回
const REGEN_RATE := 12.0      # 每秒回多少点
const REGEN_MAX := 100.0      # 回到多少为止（满血；测试里把血设成 1000 的不会被往下压）
const NAMES := ["你", "蓝队·先锋", "蓝队·侧翼", "蓝队·掩护", "蓝队·游击", "橙队·猎鹰", "橙队·磐石", "橙队·幽灵", "橙队·尖兵", "橙队·守望"]
## 个人战（FFA）呼号：没有队伍，十个独立参战者（slot0 仍是玩家）。
const FFA_NAMES := ["你", "猎鹰", "磐石", "幽灵", "尖兵", "守望", "先锋", "侧翼", "掩护", "游击"]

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
## 对局时钟（秒）：只认 _physics_process 的 delta，与重生计时同一口径。
var _clock := 0.0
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
var _spectate_slot := -1
var _bomb_visual: Node3D
var _bomb_light: OmniLight3D
var _pings: Array = []
## 技能特长（P2-2）：三槽 id，来自独立存档；只作用于玩家，不改 bot 或主游戏。
var perks: Array[String] = ["", "", ""]
var training := false
var _round_spawn_pending := false
var _player_plants := 0
var _player_defuses := 0


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
    Effects.level_root = self
    var base := TdmSettings.read()
    for key in config:
        base[key] = config[key]
    training = TdmSettings.consume_training_request()
    if training:
        base.mode = "demolition"
        base.map = "freight"
    config = base
    config.style = CombatStyle.validated(config.get("style", CombatStyle.DEFAULT))
    if config.style == CombatStyle.CLASSIC:
        config.perks = ["", "", ""]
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
    perks = TdmPerks.validated(config.get("perks", []))
    if TdmPerks.has(perks, "quick_respawn"):
        respawn_delay = maxf(1.0, respawn_delay - 1.0)
    var ready_result: Dictionary = await map.initialize()
    if not ready_result.ready:
        phase = "error"
        error = str(ready_result.reason)
        push_error("TDM map initialization failed: " + error)
        return
    overview.transform = map.overview_transform()
    GraphicsSettings.apply_scene(self)
    _unlock_arena_doors()
    var mode_id := String(config.get("mode", "tdm"))
    # 个人战（FFA，2026-12-04 试水）：每人一队（team=slot）——opponents/免伤/索敌
    # 全部按 team_id 比较，零改动即全员互敌；scores 扩为按人，HUD 个人榜同源。
    var ffa := mode_id == "ffa"
    if ffa:
        scores.resize(10)
    for slot in 10:
        roster.append({"slot": slot, "name": (FFA_NAMES if ffa else NAMES)[slot],
            "team": slot if ffa else (0 if slot < 5 else 1),
            "kills": 0, "deaths": 0, "player": slot == 0, "actor": null, "respawn": 0.0})
    if mode_id == "demolition":
        rules = BombRules.new(self)
        rules.phase_changed.connect(_on_bomb_phase)
        rules.match_finished.connect(_on_bomb_match_finished)
        rules.bomb_detonated.connect(_detonate_bomb)
        rules.objective_completed.connect(_on_bomb_objective)
        if training:
            rules.rounds_to_win = 2
            rules.switch_after = 1
        rules.start_round()
        _build_bomb_visual()
    else:
        rules = ModeRules.new(self, mode_id)
    for slot in 10:
        if not _spawn(slot, true):
            phase = "error"
            error = "出生区没有可用的安全落点"
            return
    phase = "running"
    Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _physics_process(delta: float) -> void:
    if phase != "running":
        return
    _clock += delta
    if rules.mode == "demolition":
        if _round_spawn_pending:
            if not _respawn_round():
                return
            _round_spawn_pending = false
        rules.tick(delta)
        _sync_bomb_visual(delta)
        if phase != "running":
            return
    else:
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
        rules.tick(delta)
        _tick_regen(delta)
    if _multikill_left > 0.0:
        _multikill_left = maxf(0.0, _multikill_left - delta)
        if _multikill_left <= 0.0:
            _multikill = 0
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
    _sync_spectate_target()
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
        if rules.mode == "demolition":
            if player != null and player.is_dead:
                _cycle_spectate()
        elif player != null and player.is_dead:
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
    if rules.mode == "demolition":
        rules.cancel_interaction()
    phase = "paused"
    get_tree().paused = true
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func resume_match() -> void:
    if phase != "paused":
        return
    phase = "running"
    get_tree().paused = false
    Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _spawn(slot: int, opening := false) -> bool:
    var row := roster[slot]
    # FFA：team=slot 全员互敌；核心区散布与间距由 choose_spawn 的 FFA 池口径处理。
    var point := choose_spawn(int(row.team), opening)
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
    if slot == 0 and TdmPerks.has(perks, "prolonged"):
        actor.spawn_protection += 1.0
    row.actor = actor
    row.respawn = 0.0
    combatants.add_child(actor)
    if slot == 0:
        player = actor
        apply_player_perks()
        player.cam.make_current()
        camera_mode = "player"
        if spectate != null:
            spectate.queue_free()
            spectate = null
    return true


## 5v5 门交互（2026-12-04）：竞技场按 F 直接开关门，锁门没有破门玩法承接，
## 建图后统一解锁（TDM 独立建图实例，不影响主线/经典地图的锁门与破门课）。
func _unlock_arena_doors() -> void:
    for n in get_tree().get_nodes_in_group("doors"):
        if n is Door:
            n.locked = false


func locked_gun(lock: String) -> String:
    return String(ModeRules.LOCK_GUNS.get(lock, "ak"))


func admit_locked_gun(id: String, lock: String) -> String:
    if lock == "all" or not ModeRules.LOCK_IDS.has(lock):
        return id
    var list: Array = ModeRules.LOCK_IDS[lock]
    return id if id in list else String(list[0])


func controls_active() -> bool:
    if phase != "running":
        return false
    return rules.mode != "demolition" or rules.phase in [BombRules.PREPARE, BombRules.LIVE, BombRules.PLANTED]


func bomb_prompt(slot: int) -> String:
    if rules.mode != "demolition" or not rules.active_actor(slot):
        return ""
    if rules.interactor == slot:
        var duration: float = rules.plant_seconds if rules.interaction == "plant" else rules.defuse_seconds
        var verb := "安放炸弹" if rules.interaction == "plant" else "拆除炸弹"
        return "%s %.0f%% · 按住别松手" % [verb, clampf(rules.interaction_elapsed / duration, 0.0, 1.0) * 100.0]
    if rules.phase == BombRules.PREPARE or rules.phase == BombRules.ROUND_END:
        return ""
    if rules.team_of(slot) == rules.attacking_team:
        if rules.carrier == slot:
            var site: String = rules.nearest_site(slot)
            if rules.sites.has(site) and rules.in_range_of(slot, rules.sites[site]["center"], float(rules.sites[site]["radius"]) + 0.35):
                return "按住 F 安放炸弹 · %s 包点" % site
            return "携带炸弹 · 前往 A / B 包点"
        if rules.bomb_state == "dropped" and rules.in_range_of(slot, rules.bomb_position, BombRules.INTERACT_RANGE):
            return "按 F 拾取炸弹"
        return ""
    if rules.phase == BombRules.PLANTED and rules.in_range_of(slot, rules.bomb_position, BombRules.INTERACT_RANGE):
        return "按住 F 拆除炸弹 · %s 包点" % rules.planted_site
    return ""


func try_bomb_interact(slot: int) -> bool:
    if rules.mode != "demolition" or not rules.active_actor(slot):
        return false
    if rules.team_of(slot) == rules.attacking_team:
        if rules.carrier == slot and rules.phase == BombRules.LIVE:
            var site: String = rules.nearest_site(slot)
            return rules.begin_plant(slot, site) if rules.sites.has(site) else false
        if rules.bomb_state == "dropped" and rules.phase == BombRules.LIVE:
            return rules.pickup_bomb(slot)
        return false
    return rules.begin_defuse(slot) if rules.phase == BombRules.PLANTED else false


func cancel_bomb_interaction(slot: int) -> void:
    if rules.mode == "demolition" and rules.interactor == slot:
        rules.cancel_interaction()


func _on_bomb_phase(next_phase: String) -> void:
    if next_phase != BombRules.PREPARE or rules.round_number <= 1:
        return
    if map.has_method("reset_destruction"):
        var destruction: Dictionary = map.destruction_status() if map.has_method("destruction_status") else {}
        if float(destruction.get("missing_area", 0.0)) > 0.0:
            map.reset_destruction()
    _round_spawn_pending = not _respawn_round()


func _respawn_round() -> bool:
    _player_streak = 0
    _multikill = 0
    _multikill_left = 0.0
    _streak_awards.clear()
    announcements.clear()
    while not _uav_marks.is_empty():
        var mark: Node = _uav_marks.pop_back()
        if is_instance_valid(mark):
            mark.queue_free()
    _uav_left = 0.0
    _artillery_left = 0.0
    if is_instance_valid(_artillery_fx):
        _artillery_fx.queue_free()
        _artillery_fx = null
    for slot in roster.size():
        if not _spawn(slot):
            return false
    return true


func _on_bomb_objective(slot: int, kind: String) -> void:
    if slot != 0:
        return
    if kind == "plant":
        _player_plants += 1
    elif kind == "defuse":
        _player_defuses += 1


func _on_bomb_match_finished(team: int) -> void:
    winner = team
    finish_match()


func _detonate_bomb(at: Vector3, attacker_slot: int) -> void:
    var pos := at + Vector3.UP * 0.18
    var attacker: Node3D = null
    if attacker_slot >= 0 and attacker_slot < roster.size():
        var candidate: Variant = roster[attacker_slot].actor
        if candidate is Node3D and rules.active_actor(attacker_slot) and not candidate.is_dead:
            attacker = candidate
    EventBus.explosion.emit(pos, false)
    AudioManager.play_3d("explosion", pos, 3.0, 1.0, 100.0)
    Effects.explosion(pos, false)
    SoundBus.ping(pos, SoundBus.EXPLOSION, 1.0, attacker)
    ExplosionDamage.apply(self, pos, {
        "dmg_peak": 180.0, "dmg_floor": 20.0, "lethal_radius": 8.0,
        "player_peak": 180.0, "player_floor": 20.0, "player_radius": 8.0,
        "suppress_radius": 0.0, "suppress_amount": 0.0,
        "bomb_credit": true, "credit_slot": attacker_slot}, null)


func _build_bomb_visual() -> void:
    _bomb_visual = Node3D.new()
    _bomb_visual.name = "DemolitionBomb"
    add_child(_bomb_visual)
    var body := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = Vector3(0.42, 0.16, 0.28)
    body.mesh = box
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.12, 0.14, 0.12)
    mat.metallic = 0.45
    mat.roughness = 0.5
    body.material_override = mat
    _bomb_visual.add_child(body)
    var tag := Label3D.new()
    tag.text = "C4"
    tag.font_size = 28
    tag.pixel_size = 0.004
    tag.position.y = 0.22
    tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    tag.modulate = Color("ffb066")
    _bomb_visual.add_child(tag)
    _bomb_light = OmniLight3D.new()
    _bomb_light.light_color = Color("ff3b20")
    _bomb_light.light_energy = 0.7
    _bomb_light.omni_range = 2.2
    _bomb_light.position.y = 0.2
    _bomb_visual.add_child(_bomb_light)
    _bomb_visual.visible = false


func _sync_bomb_visual(delta: float) -> void:
    if not is_instance_valid(_bomb_visual):
        return
    _bomb_visual.visible = false
    if rules.bomb_state == "carried" and rules.carrier >= 0:
        var actor: Variant = roster[rules.carrier].actor
        if actor is Node3D and is_instance_valid(actor):
            _bomb_visual.global_position = actor.global_position + Vector3.UP * 0.82
            _bomb_visual.visible = int(roster[rules.carrier].team) == int(roster[0].team)
    elif rules.bomb_state in ["dropped", "planted"]:
        _bomb_visual.global_position = rules.bomb_position + Vector3.UP * 0.12
        _bomb_visual.visible = true
    if is_instance_valid(_bomb_light):
        _bomb_light.visible = rules.bomb_state == "planted" \
            and sin(float(Time.get_ticks_msec()) * 0.012) > -0.2


func _cycle_spectate() -> void:
    if rules.mode != "demolition" or player == null:
        return
    var team := int(roster[0].team)
    var candidates: Array[int] = []
    for row: Dictionary in roster:
        var slot := int(row.slot)
        var actor: Variant = row.actor
        if slot != 0 and int(row.team) == team and actor is Node3D \
                and is_instance_valid(actor) and not actor.is_dead and rules.active_actor(slot):
            candidates.append(slot)
    if candidates.is_empty():
        camera_mode = "death"
        _spectate_slot = -1
        if spectate == null:
            spectate = preload("res://scripts/tdm/spectate_cam.gd").new()
            spectate.process_mode = Node.PROCESS_MODE_PAUSABLE
            add_child(spectate)
        var focus := player.global_position + Vector3.UP * 0.8
        spectate.setup_death(focus, focus)
        spectate.make_current()
        return
    var index := candidates.find(_spectate_slot)
    _spectate_slot = candidates[(index + 1) % candidates.size()]
    var target: Node3D = roster[_spectate_slot].actor
    if spectate == null:
        spectate = preload("res://scripts/tdm/spectate_cam.gd").new()
        spectate.process_mode = Node.PROCESS_MODE_PAUSABLE
        add_child(spectate)
    spectate.setup_follow(target)
    spectate.make_current()
    camera_mode = "spectate"


func _sync_spectate_target() -> void:
    if camera_mode != "spectate" or _spectate_slot < 0:
        return
    var actor: Variant = roster[_spectate_slot].actor
    if actor is Node3D and is_instance_valid(actor) and not actor.is_dead and rules.active_actor(_spectate_slot):
        if spectate != null and spectate.has_method("setup_follow"):
            spectate.setup_follow(actor)
    else:
        _cycle_spectate()


## 技能特长接线：乘数默认 1.0，只有玩家、只有 TDM 会写这些字段。
## 每次出生与 gun game 热换枪后都重挂（武器实例会被重建）。
func apply_player_perks() -> void:
    if not is_instance_valid(player) or player.weapon_mgr == null:
        return
    if config.get("style", CombatStyle.DEFAULT) == CombatStyle.CLASSIC:
        perks.assign(["", "", ""])
    player.tdm_speed_scale = 1.12 if TdmPerks.has(perks, "lightweight") else 1.0
    player.tdm_step_gain_scale = 0.35 if TdmPerks.has(perks, "low_profile") else 1.0
    player.weapon_mgr.swap_time_scale = 0.6 if TdmPerks.has(perks, "quick_swap") else 1.0
    player.weapon_mgr.ads_speed_scale = 1.35 if TdmPerks.has(perks, "fast_ads") else 1.0
    var extra := 2 if TdmPerks.has(perks, "extra_ammo") else 0
    for w: Weapon in player.weapon_mgr.weapons:
        if w == null or w.data == null:
            continue
        w.reload_time_scale = 0.65 if TdmPerks.has(perks, "quick_reload") else 1.0
        w.spread_scale = 0.75 if TdmPerks.has(perks, "steady_aim") else 1.0
        for i in extra:
            w.mags.append(w.data.mag_size)


## 个人战（2026-12-05 制作人口径）：出生点离任何敌人至少这么远才「合格」；
## 核心区挤不下时退而求其次，取全员中离敌最远的候选。
const FFA_MIN_ENEMY_DIST := 6.0


func choose_spawn(team: int, opening := false) -> Vector3:
    # FFA 池由地图适配器提供（双环旅馆核心区）；没有专属池的图回退团队带。
    var ffa: bool = rules != null and rules.mode == "ffa"
    var pool: Array
    if ffa and map.has_method("ffa_spawn_points"):
        pool = map.ffa_spawn_points()
    elif opening and map.has_method("opening_spawn_points"):
        # 开局只走一楼带（2026-12-08）：二楼点是给**复活**用的。开局两边都从二楼下，
        # 十几秒才接上火 —— 实测 45 秒测试局里前 11 秒一枪不开。
        pool = map.opening_spawn_points(team)
    else:
        pool = map.spawn_points(team)
    var best := Vector3.INF
    var best_score := -INF
    for candidate: Vector3 in pool:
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
        if ffa:
            # 混战开局要「散」：间距达标者绝对优先，其次离敌群远、被看到少。
            score += nearest - float(visible_enemies) * 12.0 \
                + (1000.0 if nearest >= FFA_MIN_ENEMY_DIST else 0.0)
        else:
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


func _attack_credit(victim: Node3D, attacker: Node3D, impact: Dictionary) -> int:
    if rules.mode == "demolition" and bool(impact.get("bomb_credit", false)):
        var slot := int(impact.get("credit_slot", -1))
        if slot >= 0 and slot < roster.size() and slot == int(rules.planted_by) \
                and int(roster[slot].team) != int(victim.team_id):
            return slot
        return -1
    if not is_instance_valid(attacker) or not _registered(attacker) or attacker.is_dead \
            or attacker.team_id == victim.team_id:
        return -1
    return int(attacker.slot_id)


func damage_actor(victim: Node3D, amount: float, attacker: Node3D, head: bool,
        from_pos: Vector3, part: String = "torso", impact: Dictionary = {}) -> Dictionary:
    var rejected := {"accepted": false, "killed": false}
    if phase != "running" or not is_finite(amount) or amount <= 0.0:
        return rejected
    if rules.mode == "demolition":
        if rules.phase not in [BombRules.LIVE, BombRules.PLANTED] \
                or not rules.active_actor(int(victim.slot_id)):
            return rejected
        if is_instance_valid(attacker) and not bool(impact.get("bomb_credit", false)) \
                and not rules.active_actor(int(attacker.slot_id)):
            return rejected
    if not _registered(victim) or victim.is_dead or victim.spawn_protection > 0.0:
        return rejected
    if bool(impact.get("bomb_credit", false)) and _attack_credit(victim, attacker, impact) < 0:
        return rejected
    if is_instance_valid(attacker) and not bool(impact.get("bomb_credit", false)) \
            and _attack_credit(victim, attacker, impact) < 0:
        return rejected
    if victim is Player and TdmPerks.has(perks, "tough"):
        amount *= 0.85   # 坚韧：仅玩家、仅 TDM，出生保护/无效伤害判定在前不受影响
    victim.hp = maxf(0.0, float(victim.hp) - amount)
    victim.set_meta("tdm_hurt_at", _clock)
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


## 呼吸回血：距上次挨打超过 REGEN_DELAY 才开始，每秒 REGEN_RATE，回满为止。
## 掉过血才有「上次挨打」这个时间戳；没挨过打的人本来就是满血，不进这条。
## 时间戳用对局时钟 `_clock`（只认 _physics_process 的 delta），不用墙上时间：
## 冻结的回归夹具靠手动推帧验这条，墙上时间在那种夹具里几乎不走。
func _tick_regen(delta: float) -> void:
    for row in roster:
        var actor: Node3D = row.actor
        if not is_instance_valid(actor) or actor.is_dead:
            continue
        var hp := float(actor.hp)
        if hp >= REGEN_MAX:
            continue
        var hurt_at := float(actor.get_meta("tdm_hurt_at", -1.0))
        if hurt_at < 0.0 or _clock - hurt_at < REGEN_DELAY:
            continue
        actor.hp = minf(REGEN_MAX, hp + REGEN_RATE * delta)




func eliminate_environment(victim: Node3D) -> void:
    if phase == "running" and _registered(victim) and not victim.is_dead:
        _eliminate(victim, null, false, victim.global_position + Vector3.UP, "torso")


func _eliminate(victim: Node3D, attacker: Node3D, head: bool, from_pos: Vector3, part: String,
        impact: Dictionary = {}) -> void:
    var row := roster[int(victim.slot_id)]
    var credit_slot := _attack_credit(victim, attacker, impact)
    row.deaths += 1
    row.respawn = respawn_delay
    if int(victim.slot_id) == 0:
        _player_streak = 0
        _multikill = 0
        _streak_awards.clear()
        var killer_name := str(roster[credit_slot].name) if credit_slot >= 0 else "环境"
        hud.show_death_info(killer_name, head, bool(impact.get("penetrated", false)))
        _start_death_cam(victim.global_position, attacker if is_instance_valid(attacker) else null)
    var killer_name := "环境"
    var killer_team := -1
    if credit_slot >= 0:
        var killer := roster[credit_slot]
        killer.kills += 1
        killer_team = int(killer.team)
        killer_name = str(killer.name)
        rules.credit_kill(credit_slot, killer_team, int(victim.slot_id), int(row.team))
        if credit_slot == 0:
            _player_streak += 1
            _best_streak = maxi(_best_streak, _player_streak)
            if TdmPerks.has(perks, "scavenger") and is_instance_valid(player) and not player.is_dead and player.weapon_mgr != null:
                # 拾弹：补满当前弹匣 + 返还 2 个满备弹匣（上限 6，防无限囤积）。
                var active: Weapon = player.weapon_mgr.current()
                if active != null and active.data != null:
                    active.ammo_in_mag = active.data.mag_size
                    for i in 2:
                        if active.mags.size() < 6:
                            active.mags.append(active.data.mag_size)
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
    var death_position := victim.global_position
    victim.on_eliminated(from_pos, part, head)
    if rules.mode == "demolition":
        rules.eliminate(int(victim.slot_id), death_position)


func finish_match() -> void:
    if phase != "running":
        return
    phase = "finished"
    if rules.mode == "demolition":
        winner = int(rules.winner)
    elif rules.mode == "ffa":
        winner = _ffa_winner()
    else:
        winner = -1 if scores[0] == scores[1] else 0 if scores[0] > scores[1] else 1
    # 结算屏上不再挂旧 ping：清掉标记层。
    while not _pings.is_empty():
        var ping: Dictionary = _pings.pop_back()
        if is_instance_valid(ping.node):
            ping.node.queue_free()
    # 独立生涯一次性记账（kill 连杀只记玩家）：结算屏从 career 读总数。
    var player_row: Dictionary = roster[0]
    if training:
        career = {}
    else:
        career = TdmCareer.record_match({
            "winner": winner, "player_team": 0, "map_id": map_id,
            "kills": int(player_row.kills), "deaths": int(player_row.deaths),
            "streak": _best_streak, "mode": String(config.get("mode", "tdm")),
            "bomb_plants": _player_plants, "bomb_defuses": _player_defuses,
        })
    combatants.process_mode = Node.PROCESS_MODE_DISABLED
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


## 个人战胜者：最高个人分的 slot；并列最高＝平局（-1）。生涯 winner==player_team(0)
## 语义不变：玩家夺魁记胜，他人夺魁记负，平局记平。
func _ffa_winner() -> int:
    var best := -1
    var best_score := -1
    var tie := false
    for s in scores.size():
        if scores[s] > best_score:
            best_score = scores[s]
            best = s
            tie = false
        elif scores[s] == best_score:
            tie = true
    return -1 if tie else best


func restart_match() -> void:
    get_tree().paused = false
    get_tree().reload_current_scene()


func back_to_menu() -> void:
    get_tree().paused = false
    GameState.auto_start = false
    LoadingGate.transition("res://scenes/main.tscn", "返回行动菜单")


## 连杀发奖：每条命每档一次。3=侦察 5=补给 7=炮击。
func _award_streak() -> void:
    if config.get("style", CombatStyle.DEFAULT) == CombatStyle.CLASSIC:
        return
    var offset := 1 if TdmPerks.has(perks, "hardline") else 0
    var tier := 7 - offset if _player_streak >= 7 - offset \
        else 5 - offset if _player_streak >= 5 - offset \
        else 3 - offset if _player_streak >= 3 - offset else 0
    if tier == 0 or _streak_awards.has(tier):
        return
    _streak_awards[tier] = true
    match tier + offset:
        3:
            _streak_uav()
        5:
            _streak_airdrop()
        7:
            _streak_artillery()


## 侦察扫描：6s 内全部敌方头上顶标记（no_depth_test 穿墙可见）。
## FFA：没有友军，除玩家外全员是敌。
func _streak_uav() -> void:
    _uav_left = 6.0
    var ffa: bool = rules.mode == "ffa"
    for row in roster:
        var actor = row.actor
        if not is_instance_valid(actor) or actor is Player or actor.is_dead:
            continue
        if not ffa and int(row.team) == 0:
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


## 补给空投：玩家与蓝队 bot 全部弹药补齐。FFA 没有队友：只补玩家自己。
func _streak_airdrop() -> void:
    if is_instance_valid(player) and player.weapon_mgr != null:
        for w in player.weapon_mgr.weapons:
            if w != null and w.data != null:
                w.ammo_in_mag = w.data.mag_size
                w.mags.clear()
                for i in 3:
                    w.mags.append(w.data.mag_size)
    if rules.mode == "ffa":
        _announce("补给空投", 5)
        AudioManager.play_2d("buddy_ack", -4.0, 1.4)
        return
    for row in roster:
        var actor = row.actor
        if is_instance_valid(actor) and not actor is Player and int(row.team) == 0                 and not actor.is_dead and actor._weapon != null:
            actor._ammo = actor._weapon.mag_size
    _announce("补给空投", 5)
    AudioManager.play_2d("buddy_ack", -4.0, 1.4)


## 区域炮击：锁定敌群质心，3s 红圈警告后轰 7m 半径（80 伤，计玩家击杀）。
## FFA：除玩家外全员是敌。
func _streak_artillery() -> void:
    var center := Vector3.ZERO
    var count := 0
    var ffa: bool = rules.mode == "ffa"
    for row in roster:
        var actor = row.actor
        if is_instance_valid(actor) and not actor is Player and not actor.is_dead                 and (ffa or int(row.team) != 0):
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
    var ffa: bool = rules.mode == "ffa"
    for row in roster:
        var actor = row.actor
        if is_instance_valid(actor) and not actor is Player and not actor.is_dead                 and (ffa or int(row.team) != 0) and actor.global_position.distance_to(_artillery_target) <= 7.0:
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
    if rules.mode == "demolition":
        _cycle_spectate()
        return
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
    if rules.mode == "demolition":
        if player != null and player.is_dead:
            _cycle_spectate()
        return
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
    var demolition: bool = rules != null and rules.mode == "demolition"
    var score_values: Array[int] = rules.scores if demolition else scores
    var time_value := float(rules.remaining) if demolition else remaining
    var limit_value := int(rules.rounds_to_win) if demolition else score_limit
    var bomb: Dictionary = rules.snapshot() if demolition else {}
    var role: String = rules.role_label(int(roster[0].team)) if demolition else ""
    # 非爆破模式透出玩家自己的交互提示（门开关）；爆破仍走 bomb_prompt 的进度文案。
    var interaction_text := bomb_prompt(0) if demolition \
        else (player.current_interact_text if is_instance_valid(player) else "")
    var spectate_name := ""
    if camera_mode == "spectate" and _spectate_slot >= 0:
        spectate_name = String(roster[_spectate_slot].name)
    return {"phase": phase, "remaining": time_value, "scores": score_values.duplicate(), "limit": limit_value,
        "roster": rows, "hp": hp_value, "ammo": ammo, "reserve": reserve, "weapon": weapon_name,
        "protection": protection, "feed": feed.duplicate(), "winner": winner, "error": error,
        "map_id": map_id, "map_name": TdmMaps.display_name(map_id), "career": career,
        "announcements": announcements.duplicate(),
        "mode": String(config.get("mode", "tdm")),
        "style": String(config.get("style", CombatStyle.DEFAULT)),
        "perks": perks.duplicate(),
        "mode_name": preload("res://scripts/tdm/mode_rules.gd").display_name(String(config.get("mode", "tdm"))),
        "limit_text": rules.score_label(limit_value) if rules != null else "",
        "zone": rules.zone_status() if rules != null and rules.mode == "hardpoint" else {},
        "zone_hold_0": rules.zone_holder() == 0 if rules != null and rules.mode == "hardpoint" else false,
        "zone_hold_1": rules.zone_holder() == 1 if rules != null and rules.mode == "hardpoint" else false,
        "bomb": bomb, "role": role, "interaction_text": interaction_text,
        "camera_mode": camera_mode, "spectate_name": spectate_name,
        "training": training, "bomb_plants": _player_plants, "bomb_defuses": _player_defuses}


func _exit_tree() -> void:
    get_tree().paused = false
    if Effects.level_root == self:
        Effects.level_root = null
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
