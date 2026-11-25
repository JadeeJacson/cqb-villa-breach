extends Node3D
## 真实 freight 爆破对局：玩家交互、攻守 Bot、回合重置与受限观战。

var checks := 0
var failed := 0
var game: Node3D
var bot_planted := false
var bot_defused := false
var saw_plant_prompt := false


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
    game = load("res://scenes/tdm/match.tscn").instantiate()
    game.config = {"map": "freight", "mode": "demolition", "style": "classic",
        "kill_limit": 100, "time_limit": 600}
    get_tree().root.add_child(game)
    get_tree().current_scene = game
    var began := Time.get_ticks_msec()
    while game.phase == "loading" and Time.get_ticks_msec() - began < 45000:
        await get_tree().process_frame
    check(game.phase == "running", "demolition match starts: " + game.error)
    if game.phase != "running":
        _complete()
        return
    check(game.roster.size() == 10 and game.rules.mode == "demolition", "ten actors use demolition rules")
    check(game.rules.sites.size() == 2 and game.rules.sites.has("A") and game.rules.sites.has("B"),
        "freight supplies two real bomb sites")
    check(game.rules.phase == game.rules.PREPARE and game.rules.carrier == 0,
        "first round starts in preparation with player carrying")
    check(game.get_snapshot().mode_name == "爆破", "HUD snapshot names demolition mode")

    for row: Dictionary in game.roster:
        if int(row.slot) != 0 and is_instance_valid(row.actor):
            row.actor.set_physics_process(false)
    game.player.spawn_protection = 9999.0
    game.rules.tick(game.rules.prepare_seconds)
    check(game.rules.phase == game.rules.LIVE, "preparation enters live combat")
    check(not game.try_bomb_interact(0), "carrier cannot plant away from a declared site")

    var site_a: Vector3 = game.rules.sites["A"]["center"]
    game.player.global_position = site_a
    await wait_frames(2)
    Input.action_press("interact")
    game.player._on_interact_pressed()
    await wait_frames(2)
    check(game.rules.interaction == "plant", "player hold starts a real plant")
    game.pause_match()
    Input.action_release("interact")
    game.resume_match()
    await wait_frames(5)
    check(game.rules.interactor == -1 and game.rules.phase == game.rules.LIVE,
        "pause cancels a held objective interaction")
    Input.action_press("interact")
    game.player._on_interact_pressed()
    await wait_frames(2)
    saw_plant_prompt = game.get_snapshot().interaction_text.contains("安放炸弹")
    check(saw_plant_prompt and game.rules.interaction == "plant", "player hold starts a real plant")
    for frame in 360:
        await get_tree().physics_frame
        if game.rules.phase == game.rules.PLANTED:
            break
    Input.action_release("interact")
    game.player._on_interact_released()
    check(game.rules.phase == game.rules.PLANTED and game.rules.planted_site == "A",
        "player plants at site A through the production interaction path")
    check(game.rules.bomb_state == "planted" and game.rules.carrier == -1,
        "planted bomb leaves the carrier and starts its fuse")

    game.player.global_position = Vector3(16, 0, 16)
    game.roster[6].actor.spawn_protection = 0.0
    game.eliminate_environment(game.roster[6].actor)
    await wait_frames(3)
    check(game.roster[6].actor.is_dead and game.rules.alive[6] == false,
        "death removes a defender from the round")
    check(game.roster[6].respawn > 0.0, "death records a respawn delay without using it mid-round")
    await wait_frames(30)
    check(game.roster[6].actor.is_dead, "demolition does not respawn during the same round")

    var defuser: Node3D = game.roster[5].actor
    defuser.global_position = game.rules.bomb_position + Vector3(0, 0, 1.0)
    defuser.set_physics_process(true)
    await wait_frames(2)
    for frame in 600:
        await get_tree().physics_frame
        if game.rules.phase == game.rules.ROUND_END:
            break
    bot_defused = game.rules.phase == game.rules.ROUND_END and game.rules.result_reason == "defused"
    check(bot_defused and game.rules.round_winner == 1 and game.rules.scores == [0, 1],
        "defender bot reaches the bomb and completes defuse")
    if is_instance_valid(defuser):
        defuser.set_physics_process(false)

    game.rules.tick(game.rules.intermission_seconds)
    check(game.rules.phase == game.rules.PREPARE and game.rules.round_number == 2,
        "intermission starts the next round")
    var living := 0
    for row: Dictionary in game.roster:
        if is_instance_valid(row.actor) and not row.actor.is_dead:
            living += 1
        if int(row.slot) != 0 and is_instance_valid(row.actor):
            row.actor.set_physics_process(false)
    check(living == 10 and game.rules.alive.count(true) == 10, "round reset restores all ten actors")

    game.rules.tick(game.rules.prepare_seconds)
    var carrier_slot: int = int(game.rules.carrier)
    check(game.rules.drop_bomb(carrier_slot, site_a), "round carrier drops the bomb at site A")
    var attacker: Node3D = game.roster[carrier_slot].actor
    attacker.global_position = site_a + Vector3(0, 0, 1.0)
    attacker.set_physics_process(true)
    game.player.global_position = Vector3(16, 0, 16)
    await wait_frames(2)
    for frame in 600:
        await get_tree().physics_frame
        if game.rules.phase == game.rules.PLANTED:
            break
    bot_planted = game.rules.phase == game.rules.PLANTED and game.rules.planted_site == "A"
    check(bot_planted and game.rules.carrier == -1, "attacker bot recovers and plants the dropped bomb")
    attacker.set_physics_process(false)

    game.player.spawn_protection = 0.0
    game.eliminate_environment(game.player)
    await wait_frames(2)
    check(game.player.is_dead and game.camera_mode == "spectate", "dead player enters teammate spectate")
    check(game.spectate != null and game.spectate.mode == "follow", "spectate camera follows a living teammate")
    var target_slot: int = game._spectate_slot
    game._toggle_free_cam()
    check(game.camera_mode == "spectate" and game._spectate_slot != target_slot,
        "demolition spectate cycles teammates and never enables free flight")

    game.rules.planted_by = 0
    var victim: Node3D = game.roster[5].actor
    victim.hp = 1.0
    victim.spawn_protection = 0.0
    victim.global_position = game.rules.bomb_position + Vector3(0, 0, 1.0)
    var kills_before := int(game.roster[0].kills)
    game._detonate_bomb(game.rules.bomb_position, 0)
    check(int(game.roster[0].kills) == kills_before + 1 and String(game.feed[-1].killer) == "你",
        "posthumous bomb kill still credits the actual planter")

    game.rules.alive[0] = true
    game._spawn(0)
    game.player.spawn_protection = 0.0
    game.player.hp = 1000.0
    game.player.global_position = game.rules.bomb_position + Vector3(0, 0, 2.0)
    await wait_frames(2)
    game.rules.planted_by = 5
    game._detonate_bomb(game.rules.bomb_position, 5)
    var explosion_damage: float = 1000.0 - game.player.hp
    check(explosion_damage > 0.0 and explosion_damage < 220.0,
        "TDM player receives exactly one explosion damage curve")
    game.player.global_position = Vector3(16, 0, 16)

    game.rules.remaining = 0.01
    game.rules.tick(0.02)
    check(game.rules.phase == game.rules.ROUND_END and game.rules.result_reason == "detonated",
        "fuse expiry detonates and scores the attacking team")
    var snapshot: Dictionary = game.get_snapshot()
    check(snapshot.bomb.phase_label == "回合结束" and snapshot.role == "进攻方",
        "HUD receives round result and current role")
    check(snapshot.bomb_plants == 1 and snapshot.bomb_defuses == 0,
        "player objective statistics count only the player's completed actions")
    check(game.hud._round_label.visible and game.hud._objective_label.visible,
        "demolition HUD shows round and objective readouts")
    game.queue_free()
    await wait_frames(2)
    _complete()


func _complete() -> void:
    Input.action_release("interact")
    Input.action_release("move_forward")
    print("[DEMOLITION-LIVE] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(1 if failed else 0)
