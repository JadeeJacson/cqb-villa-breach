extends Node3D

var checks := 0
var failed := 0
var game: Node3D
var hits := 0


func check(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("[FAIL] " + label)


func _ready() -> void:
    run.call_deferred()


func wait_frames(count: int) -> void:
    for frame in count:
        await get_tree().physics_frame


func run() -> void:
    var settings := [GameState.mission, GameState.op, GameState.difficulty, GameState.with_buddy]
    game = load("res://scenes/tdm/match.tscn").instantiate()
    get_tree().root.add_child(game)
    get_tree().current_scene = game
    var start := Time.get_ticks_msec()
    while game.phase == "loading" and Time.get_ticks_msec() - start < 45000:
        await get_tree().process_frame
    check(game.phase == "running", "real map initializes and starts")
    if game.phase != "running":
        complete()
        return
    # 冻结 AI 走「树暂停 + PAUSABLE」，不能用 PROCESS_MODE_DISABLED：
    # DISABLED 会把 body/area 整个踢出物理空间（实测射线全空、
    # move_and_slide 刷 body->get_space() is null），子弹永远打不到人。
    # 树暂停 + PAUSABLE 时碰撞体留在空间里（探针 _scratch/probe_tdm 实证）。
    # 比赛时钟同理只认手动驱动：关掉自动 _physics_process，重生计时才确定。
    game.combatants.process_mode = Node.PROCESS_MODE_PAUSABLE
    get_tree().paused = true
    game.set_physics_process(false)
    check(game.roster.size() == 10, "ten participants")
    check(game.opponents(0).size() == 5 and game.opponents(1).size() == 5, "five per team")
    check(game.get_snapshot().roster.size() == 10, "scoreboard ten participants")
    check(game.roster[0].actor is Player, "slot zero uses production player")
    check(game.deaths.max_corpses == 8 and game.deaths.lifetime_seconds < 10.0, "bounded corpse retention")
    check(settings == [GameState.mission, GameState.op, GameState.difficulty, GameState.with_buddy], "CQB configuration unchanged")
    # 战术道具按风格配给（S2c，2026-11-18）：机动 2 闪光 + 2 破片；经典零投掷。
    var tdm_throw_style := String(game.config.get("style", "mobile"))
    check(game.player.weapon_mgr.flash_count == (2 if tdm_throw_style == "mobile" else 0) \
        and game.player.weapon_mgr.frag_count == (2 if tdm_throw_style == "mobile" else 0),
        "throwables issued per style (mobile 2+2, classic none)")
    var nav_rid: RID = game.map.nav.get_navigation_map()
    for team in 2:
        var points: Array = game.map.spawn_points(team)
        check(points.size() >= 8, "spawn candidate pool team " + str(team))
        for point: Vector3 in points:
            var snapped := NavigationServer3D.map_get_closest_point(nav_rid, point)
            check(snapped.distance_to(point) < 0.3, "spawn on navigable deck " + str(point))
        for lane in 3:
            var route: Array = game.map.route_points(team, lane)
            check(route.size() >= 2, "team lane has route " + str(team) + "/" + str(lane))
            var origin: Vector3 = points[0]
            for point: Vector3 in route:
                var path := NavigationServer3D.map_get_path(nav_rid, origin, point, true)
                check(not path.is_empty() and path[-1].distance_to(point) < 0.45, "lane route reachable " + str(point))
                origin = point
    for a in game.roster.size():
        for b in range(a + 1, game.roster.size()):
            check(game.roster[a].actor.global_position.distance_to(game.roster[b].actor.global_position) >= 1.0, "spawn actors do not overlap")
    var attacker: Node3D = game.player
    var victim: Node3D = game.roster[5].actor
    var ally: Node3D = game.roster[1].actor
    attacker.spawn_protection = 0.0
    ally.spawn_protection = 0.0
    var receipt: Dictionary = game.damage_actor(ally, 200.0, attacker, false, attacker.global_position)
    check(not receipt.accepted and ally.hp == 100.0, "friendly fire blocked")
    receipt = game.damage_actor(victim, 200.0, attacker, false, attacker.global_position)
    check(not receipt.accepted and victim.hp == 100.0, "spawn protection blocks damage")
    victim.spawn_protection = 0.0
    for amount in [0.0, -20.0, INF, NAN]:
        receipt = game.damage_actor(victim, amount, attacker, false, attacker.global_position)
        check(not receipt.accepted and victim.hp == 100.0, "invalid damage rejected " + str(amount))
    var before_time: float = game.remaining
    game.pause_match()
    receipt = game.damage_actor(victim, 40.0, attacker, false, attacker.global_position)
    await wait_frames(3)
    check(not receipt.accepted and game.remaining == before_time, "pause freezes timer and damage")
    game.resume_match()
    check(game.phase == "running" and not get_tree().paused, "resume restores match")
    # resume_match 会把树放出来；后续手术段要的是「冻结但碰撞体在场」，重新上锁。
    get_tree().paused = true
    EventBus.hit_confirmed.connect(func(_kill: bool) -> void: hits += 1)
    attacker.position = Vector3(-2, 20, 0)
    victim.position = Vector3(-2, 20, -5)
    victim.rotation = Vector3.ZERO
    victim._visual.update(1.0 / 60.0, 0.0)
    await wait_frames(3)
    var gun: Weapon = attacker.weapon_mgr.current()
    var aim: Vector3 = Hitboxes.point_at(victim, Hitboxes.TORSO)
    var from: Vector3 = attacker.eye_position()
    var hp_before: float = victim.hp
    var hit: bool = gun._fire_bullet(from, (aim - from).normalized(), from)
    check(hit and victim.hp < hp_before and hits == 1, "production bullet hits new team character")
    victim.spawn_protection = 2.0
    hp_before = victim.hp
    var hits_before := hits
    hit = gun._fire_bullet(from, (aim - from).normalized(), from)
    check(not hit and victim.hp == hp_before and hits == hits_before, "protected bullet has no hit feedback")
    victim.spawn_protection = 0.0
    attacker.spawn_protection = 2.0
    gun._fire_cd = 0.0
    gun.ammo_in_mag = gun.data.mag_size
    check(gun.try_fire(0.0) and attacker.spawn_protection == 0.0, "firing removes own protection before damage")
    var old_id := victim.get_instance_id()
    var score_before: int = game.scores[0]
    receipt = game.damage_actor(victim, 1000.0, attacker, true, from, "head")
    check(receipt.killed and game.scores[0] == score_before + 1, "kill credits opposing team once")
    check(game.roster[0].kills == 1 and game.roster[5].deaths == 1, "individual kill and death accounting")
    receipt = game.damage_actor(victim, 1000.0, attacker, true, from, "head")
    check(not receipt.accepted and game.scores[0] == score_before + 1, "duplicate lethal hit cannot score twice")
    check(game.feed[-1].head and game.feed[-1].victim == game.roster[5].name, "feed retains kill identity")
    await wait_frames(2)
    game._physics_process(2.5)
    # 布娃娃尸体留树（tdm_ragdoll）：旧 bot 仍有效但已死透＝没被提前换人。
    check(not is_instance_valid(game.roster[5].actor) or bool(game.roster[5].actor.is_dead),
        "bot does not respawn early")
    game._physics_process(0.6)
    check(is_instance_valid(game.roster[5].actor) and game.roster[5].actor.get_instance_id() != old_id, "bot respawns as new life")
    check(game.roster[5].actor.hp == 100.0 and game.roster[5].actor.spawn_protection == 2.0, "fresh bot health and protection")
    attacker.position = game.map.spawn_points(0)[0]
    var opponent: Node3D = game.roster[6].actor
    var player_id := attacker.get_instance_id()
    attacker.spawn_protection = 0.0
    receipt = game.damage_actor(attacker, 1000.0, opponent, false, opponent.global_position)
    check(receipt.killed and game.phase == "running", "player death does not finish match")
    check(game.scores[1] == 1 and game.roster[6].kills == 1, "bot kill of player credited")
    game._physics_process(3.1)
    check(game.player.get_instance_id() != player_id and not game.player.is_dead, "player respawns without scene reload")
    check(game.player.weapon_mgr.current().ammo_in_mag == game.player.weapon_mgr.current().data.mag_size, "respawn restores ammunition")
    check(game.roster.size() == 10 and game.roster[0].deaths == 1, "respawn retains roster and stats")
    for round_index in 4:
        var current: Node3D = game.roster[7].actor
        current.spawn_protection = 0.0
        game.damage_actor(current, 1000.0, game.player, false, game.player.global_position)
        await wait_frames(2)
        game._physics_process(3.1)
        check(is_instance_valid(game.roster[7].actor), "repeated respawn " + str(round_index))
    check(game.deaths.entries.size() <= 8, "repeated deaths respect corpse budget")
    var unoccupied: Vector3 = game.choose_spawn(1)
    check(unoccupied.is_finite() and game.spawn_clear(unoccupied), "respawn chooses unoccupied candidate")

    # === P0：连杀播报 / ping / 死亡镜头 ===
    # 受害者必须是橙队（友伤拦截）；冻结树里出生保护永不过期，逐个显式清。
    game._multikill = 0
    game._multikill_left = 0.0
    var m1: Node3D = game.roster[5].actor
    var m2: Node3D = game.roster[7].actor
    m1.spawn_protection = 0.0
    m2.spawn_protection = 0.0
    game.damage_actor(m1, 1000.0, game.player, false, Vector3.ZERO)
    game.damage_actor(m2, 1000.0, game.player, false, Vector3.ZERO)
    check(game.announcements.size() > 0 and game.announcements[-1] == "双杀",
        "back-to-back kills announce the double")
    var pings_before: int = game._pings.size()
    var pinger: Node3D = game.roster[2].actor
    game.request_ping(game.player.eye_position(),
        (pinger.global_position - game.player.eye_position()).normalized())
    check(game._pings.size() == pings_before + 1, "ping drops a marker")
    check(float(pinger._memory) > 0.0, "ping informs teammates")
    check(game.camera_mode == "player", "camera returns to player after respawn")
    game.player.spawn_protection = 0.0
    game.damage_actor(game.player, 1000.0, game.roster[6].actor, false, Vector3.ZERO)
    check(game.camera_mode == "death" and game.spectate != null, "player death arms the death cam")
    game._toggle_free_cam()
    check(game.camera_mode == "free", "free spectate toggles from the death cam")
    game._toggle_free_cam()
    check(game.camera_mode == "death", "toggle returns to the death orbit")
    game._physics_process(3.1)
    check(game.camera_mode == "player" and game.spectate == null, "respawn hands the camera back")
    var stale_score: Array = game.scores.duplicate()
    # scores 是 Array[int] 属性：无类型字面量赋值会被拒（Invalid assignment），
    # 走逐元素写入。
    game.scores[0] = 2
    game.scores[1] = 2
    game.remaining = 0.01
    game._physics_process(0.02)
    check(game.phase == "finished" and game.winner == -1, "time limit tie")
    var frozen: Dictionary = game.get_snapshot()
    game._physics_process(100.0)
    receipt = game.damage_actor(game.player, 1000.0, game.roster[6].actor, false, Vector3.ZERO)
    check(not receipt.accepted and game.scores == frozen.scores, "finished match rejects scores and respawns")
    game.phase = "running"
    game.scores[0] = 1
    game.scores[1] = 0
    game.remaining = 0.01
    game._physics_process(0.02)
    check(game.winner == 0, "time limit awards higher score")
    game.phase = "running"
    game.remaining = 30.0
    game.score_limit = 3
    game.scores[0] = 2
    game.scores[1] = 1
    var last: Node3D = game.roster[8].actor
    last.spawn_protection = 0.0
    game.damage_actor(last, 1000.0, game.player, false, game.player.global_position)
    check(game.phase == "finished" and game.winner == 0 and game.scores[0] == 3, "score limit finishes immediately")
    game.hud.set_scoreboard(true)
    check(game.get_snapshot().roster[0].player, "scoreboard identifies human")
    check(settings == [GameState.mission, GameState.op, GameState.difficulty, GameState.with_buddy], "match leaves original configuration intact")

    # === P2 起步件：连杀奖励三档（每条命每档一次，死亡清账）===
    game.phase = "running"
    game._streak_awards.clear()
    game._player_streak = 3
    game._award_streak()
    check(game._streak_awards.has(3) and game._uav_left > 0.0, "3-streak arms the recon sweep")
    var marked := 0
    for row in game.roster:
        var actor = row.actor
        if is_instance_valid(actor) and not actor is Player and int(row.team) == 1:
            for c in actor.get_children():
                if c.name == "UavMark":
                    marked += 1
    check(marked >= 3, "recon marks the enemy team")
    game.player.weapon_mgr.current().ammo_in_mag = 0
    game._player_streak = 5
    game._award_streak()
    check(game._streak_awards.has(5) and game.player.weapon_mgr.current().ammo_in_mag > 0,
        "resupply refills the player")
    game._player_streak = 7
    game._award_streak()
    check(game._streak_awards.has(7) and game._artillery_left > 0.0,
        "artillery warns for 3s before it hits")
    game._award_streak()
    check(game._streak_awards.size() == 3, "each tier fires once per life")
    game.player.spawn_protection = 0.0
    game.damage_actor(game.player, 1000.0, game.roster[6].actor, false, Vector3.ZERO)
    check(game._streak_awards.is_empty(), "death clears the streak ledger")

    # === P2-2 技能特长：默认中性 + 实战生效（不改 bot / 主游戏）===
    # 前一段把玩家打死触发了分数上限结算：复位到 running 才能验伤害/连杀。
    game.phase = "running"
    check(game.perks.size() == 3 and game.get_snapshot().perks.size() == 3,
        "perk slots exposed in match and snapshot")
    check(is_instance_valid(game.player) and is_instance_valid(game.player.weapon_mgr)
        and absf(game.player.weapon_mgr.swap_time_scale - 1.0) < 0.001
        and absf(game.player.weapon_mgr.ads_speed_scale - 1.0) < 0.001
        and absf(game.player.tdm_speed_scale - 1.0) < 0.001
        and absf(game.player.tdm_step_gain_scale - 1.0) < 0.001
        and absf(game.player.weapon_mgr.current().reload_time_scale - 1.0) < 0.001
        and absf(game.player.weapon_mgr.current().spread_scale - 1.0) < 0.001,
        "default perks leave all multipliers neutral")
    # perks 是 Array[String] 属性：无类型字面量整体赋值会被拒，逐元素写。
    game.perks.clear()
    for id: String in ["prolonged", "extra_ammo", "tough"]:
        game.perks.append(id)
    game._spawn(0)   # 只重建一次：出生类特权一次验证完，避免多轮玩家重建扰动后续状态。
    check(absf(game.player.spawn_protection - 3.0) < 0.001, "prolonged extends spawn protection")
    check(game.player.weapon_mgr.current().mags.size() >= 3,
        "extra ammo grants two extra magazines")
    # 乘数类特权：直接调 apply_player_perks 重挂，不重建玩家。
    game.perks.clear()
    for id: String in ["quick_reload", "lightweight", "low_profile", "quick_swap", "fast_ads", "steady_aim"]:
        game.perks.append(id)
    game.apply_player_perks()
    check(absf(game.player.weapon_mgr.current().reload_time_scale - 0.65) < 0.001
        and absf(game.player.tdm_speed_scale - 1.12) < 0.001
        and absf(game.player.tdm_step_gain_scale - 0.35) < 0.001
        and absf(game.player.weapon_mgr.swap_time_scale - 0.6) < 0.001
        and absf(game.player.weapon_mgr.ads_speed_scale - 1.35) < 0.001
        and absf(game.player.weapon_mgr.current().spread_scale - 0.75) < 0.001,
        "all numeric perks apply through a single rebind")
    game.perks.clear()
    game.perks.append("tough")
    game.apply_player_perks()
    game.player.spawn_protection = 0.0
    var tough_hp: float = game.player.hp
    var tough_receipt: Dictionary = game.damage_actor(game.player, 40.0, game.roster[6].actor, false, Vector3.ZERO)
    check(tough_receipt.get("accepted", false)
        and absf(game.player.hp - (tough_hp - 34.0)) < 0.001, "tough reduces incoming damage by 15 percent")
    game.perks.clear()
    game.perks.append("hardline")
    game.apply_player_perks()
    game._streak_awards.clear()
    game._uav_left = 0.0
    game._artillery_left = 0.0
    game._player_streak = 2
    game._award_streak()
    check(game._streak_awards.has(2) and game._uav_left > 0.0,
        "hardline recon executes at two kills, not just ledger")
    game.player.weapon_mgr.current().ammo_in_mag = 0
    game._player_streak = 4
    game._award_streak()
    check(game._streak_awards.has(4) and game.player.weapon_mgr.current().ammo_in_mag > 0,
        "hardline resupply executes at four kills")
    game._player_streak = 6
    game._award_streak()
    check(game._streak_awards.has(6) and game._artillery_left > 0.0,
        "hardline artillery executes at six kills")
    game._award_streak()
    check(game._streak_awards.size() == 3, "hardline still awards each tier once")
    # 快速重生：注入配置后重开一局的延迟计算（本局内直接改 perks 不影响已算好的 delay，
    # 由独立断言在 match 初始化路径覆盖；这里验证同帧注入不再改变现有 delay）。
    check(game.respawn_delay >= 1.0, "respawn delay stays bounded with perks")

    # === 2026-12-08 制作人三条：呼吸回血 / 手榴弹按主曲线 / 走过掉枪补弹 ===
    # 先把这三条要用的局内环境清干净：前面几段把分数上限打到 3、还留着一发炮击在倒计时，
    # 不清掉的话推帧时会炸到人、或者直接结算（结算后 damage_actor 一律拒收）。
    game.phase = "running"
    game.remaining = 120.0
    game.score_limit = 100
    game.scores[0] = 0
    game.scores[1] = 0
    game._artillery_left = 0.0
    game._uav_left = 0.0
    game._streak_awards.clear()
    game._multikill_left = 0.0
    # 前面的结算把 combatants 设成了 PROCESS_MODE_DISABLED（body 被踢出物理空间），
    # 推帧时导航回调再走到 move_and_slide 就刷 body->get_space() is null。
    # 回到与本套件其余部分一致的「冻结但在空间里」口径。
    game.combatants.process_mode = Node.PROCESS_MODE_PAUSABLE
    # 呼吸回血：挨打后 5 秒才开始，每秒 12，回满为止。时间戳走对局时钟，
    # 所以这里手动推帧就能验（冻结树里墙上时间几乎不走）。
    var regen_actor: Node3D = game.roster[9].actor
    regen_actor.spawn_protection = 0.0
    game.damage_actor(regen_actor, 40.0, game.player, false, game.player.global_position)
    var hp_after_hit: float = regen_actor.hp
    check(hp_after_hit < 100.0, "regen: victim actually lost health")
    game._physics_process(4.9)
    check(regen_actor.hp == hp_after_hit, "regen waits out the five second delay")
    game._physics_process(0.5)
    check(regen_actor.hp > hp_after_hit, "regen restores health after the delay")
    game._physics_process(8.0)
    check(is_equal_approx(regen_actor.hp, 100.0), "regen tops out at full health")

    # 手榴弹：5v5 里按主曲线（95 峰值 / 12 底 / 6.5m）结算，不再用玩家曲线
    # （原来 3 米外只掉 20 点血）。找一个 2m 内无遮挡的方向放爆点，量到的伤害必须逐字等于主曲线。
    # 全员先垫到 1000 血：这一发只量伤害、不量生死 —— 真把人炸死的话，尸体注册表满了会让
    # bot 当场释放，导航回调随后打到已经释放的身体上（body->get_space() is null）。
    for row in game.roster:
        var alive: Node3D = row.actor
        if is_instance_valid(alive) and not alive.is_dead:
            alive.hp = 1000.0
    var boom_victim: Node3D = game.roster[6].actor
    boom_victim.spawn_protection = 0.0
    var chest: Vector3 = boom_victim.global_position + Vector3.UP * 1.1
    var boom_at := Vector3.INF
    for side: Vector3 in [Vector3(0, 0, 2), Vector3(0, 0, -2), Vector3(2, 0, 0), Vector3(-2, 0, 0)]:
        var candidate := boom_victim.global_position + side + Vector3.UP * 0.9
        var probe := PhysicsRayQueryParameters3D.create(chest, candidate, 1 | 4)
        if game.get_world_3d().direct_space_state.intersect_ray(probe).is_empty():
            boom_at = candidate
            break
    check(boom_at.is_finite(), "grenade fixture found an unobstructed side")
    if boom_at.is_finite():
        var boom_d: float = boom_victim.global_position.distance_to(boom_at)
        var exposure := ExplosionDamage._exposure(game.get_world_3d().direct_space_state, boom_at, boom_victim)
        var hp_before_boom: float = boom_victim.hp
        ExplosionDamage.apply(game, boom_at, ThrowableData.spec("frag"), null)
        var expected_boom: float = (95.0 * (1.0 - boom_d / 6.5) + 12.0) * exposure
        check(exposure > 0.0 and is_equal_approx(hp_before_boom - boom_victim.hp, expected_boom),
            "frag damage on a TDM combatant follows the lethal curve (got %.1f, want %.1f, exposure %.2f)"
            % [hp_before_boom - boom_victim.hp, expected_boom, exposure])

    # 走过掉枪补弹：bot 阵亡时把手里那把丢成道具（层 128 + dropped_weapons 组），
    # 玩家走到旁边摸一个弹匣，且同一件只给一次。
    var loot_victim: Node3D = game.roster[4].actor
    loot_victim.spawn_protection = 0.0
    loot_victim.hp = 100.0
    game.damage_actor(loot_victim, 1000.0, null, false, loot_victim.global_position)
    await wait_frames(2)
    var dropped: Array = get_tree().get_nodes_in_group("dropped_weapons")
    check(dropped.size() > 0, "eliminated bot drops its gun")
    if dropped.size() > 0:
        var prop := dropped[0] as RigidBody3D
        check(prop != null and prop.collision_layer == 128, "dropped gun sits on layer 128")
        if prop != null:
            var active: Weapon = game.player.weapon_mgr.current()
            var mags_before: int = active.mags.size()
            game.player.global_position = prop.global_position
            game.player._tick_ammo_loot()
            check(active.mags.size() == mags_before + 1, "walking over the gun grants one magazine")
            check(prop.has_meta("ammo_looted"), "looted gun is marked so it only pays once")

    print("TDM_SCORE_BEFORE_END_TEST ", stale_score)
    game.free()
    await wait_frames(2)
    await _check_door_interaction()
    complete()


## 门交互契约（5v5 按 F 直接开关）：真建 depot（有门），冻结树后把玩家摆到
## 一扇能瞄准的门前的走廊侧，走真实 F 回调验「关→开→关」与 HUD 提示。
## 反证：原版 _on_interact_pressed 只处理爆破，门分支被吞 → 本段在修复前必红。
func _check_door_interaction() -> void:
    var door_game: Node3D = load("res://scenes/tdm/match.tscn").instantiate()
    door_game.config = {"map": "depot", "mode": "tdm", "kill_limit": 100, "time_limit": 600}
    get_tree().root.add_child(door_game)
    get_tree().current_scene = door_game
    var began := Time.get_ticks_msec()
    while door_game.phase == "loading" and Time.get_ticks_msec() - began < 60000:
        await get_tree().process_frame
    check(door_game.phase == "running", "door fixture match starts on depot")
    if door_game.phase != "running":
        door_game.free()
        return
    door_game.combatants.process_mode = Node.PROCESS_MODE_PAUSABLE
    get_tree().paused = true
    door_game.set_physics_process(false)
    var doors: Array[Node] = get_tree().get_nodes_in_group("doors")
    check(doors.size() > 0, "depot arena has doors")
    var all_unlocked := true
    for n in doors:
        if n is Door and n.locked:
            all_unlocked = false
    check(all_unlocked, "arena doors are unlocked for F toggle")
    var target: Door = null
    for n in doors:
        var d := n as Door
        if d == null:
            continue
        var center := d.opening_center()
        var from := center + d.global_transform.basis.z * 1.3
        door_game.player.position = Vector3(from.x, d.global_position.y, from.z)
        door_game.player.cam.look_at(center, Vector3.UP)
        if door_game.player._door_aimed() == d:
            target = d
            break
    check(target != null, "player can aim at an arena door")
    if target == null:
        get_tree().paused = false
        door_game.free()
        return
    door_game.player._update_interact_text()
    check(door_game.player.current_interact_text.contains("F"), "door prompt teaches F")
    check(String(door_game.get_snapshot().interaction_text).contains("F"), "snapshot exposes door prompt")
    check(target.is_closed(), "door starts closed")
    door_game.player._on_interact_pressed()
    for step in 12:
        target._physics_process(0.05)
    check(target.is_open, "F opens the door fully")
    door_game.player._update_interact_text()
    check(door_game.player.current_interact_text.contains("关"), "open door prompt offers close")
    door_game.player._on_interact_pressed()
    for step in 12:
        target._physics_process(0.05)
    check(target.is_closed(), "F closes the door again")
    get_tree().paused = false
    door_game.free()
    await wait_frames(2)


func complete() -> void:
    print("[TDM] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(1 if failed else 0)
