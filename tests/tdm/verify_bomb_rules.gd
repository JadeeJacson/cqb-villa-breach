extends SceneTree

const Rules = preload("res://scripts/tdm/bomb_rules.gd")
var checks := 0
var failed := 0


func _initialize() -> void:
    run.call_deferred()


func check(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("[FAIL] " + label)


func live():
    var game := Rules.new()
    game.configure_sites([
        {"id": "A", "center": Vector3.ZERO, "radius": 3.0},
        {"id": "B", "center": Vector3(10, 0, 10), "radius": 3.0},
    ])
    game.start_round()
    game.tick(game.prepare_seconds)
    return game


func planted():
    var game = live()
    game.begin_plant(game.carrier, "A")
    game.tick(game.plant_seconds)
    return game


func run() -> void:
    var game := Rules.new()
    game.configure_sites([
        {"id": "A", "center": Vector3.ZERO, "radius": 3.0},
        {"id": "B", "center": Vector3(10, 0, 10), "radius": 3.0},
    ])
    game.start_round()
    check(game.phase == Rules.PREPARE and game.alive.size() == 10, "round starts with preparation and ten lives")
    check(game.carrier == 0 and game.attacking_team == 0, "first attacking team owns bomb")
    check(not game.begin_plant(0, "A"), "preparation cannot plant")
    game.eliminate(0, Vector3.ZERO)
    check(game.alive[0], "preparation rejects death")
    game.tick(12.0)
    check(game.phase == Rules.LIVE and game.remaining == 120.0, "preparation deadline enters live round")
    check(not game.begin_plant(5, "A") and not game.begin_defuse(5), "defender cannot plant absent bomb")
    check(not game.begin_plant(0, "C"), "only declared A/B sites accepted")
    check(game.drop_bomb(0, Vector3(2, 0, 3)), "carrier can drop bomb")
    check(game.bomb_position == Vector3(2, 0, 3) and game.carrier == -1, "dropped bomb retains location")
    check(not game.pickup_bomb(5), "defender cannot pick attacker bomb")
    check(game.pickup_bomb(1) and game.carrier == 1, "living attacker can recover bomb")
    check(game.begin_plant(1, "B"), "carrier begins plant")
    game.tick(2.0)
    check(game.phase == Rules.LIVE and game.interaction_elapsed == 2.0, "plant not committed early")
    game.cancel_interaction()
    check(game.interactor == -1 and game.interaction_elapsed == 0.0, "cancelled plant resets progress")
    game.begin_plant(1, "B")
    game.tick(4.1)
    check(game.phase == Rules.PLANTED and game.bomb_state == "planted" and game.planted_site == "B", "plant commits exactly once")
    check(absf(game.remaining - 39.9) < 0.001, "post-plant timer consumes leftover frame time")
    check(game.carrier == -1 and not game.pickup_bomb(0), "planted bomb cannot be picked up")
    check(not game.begin_defuse(0), "attacker cannot defuse")
    for slot in 5:
        game.eliminate(slot, Vector3.ZERO)
    check(game.phase == Rules.PLANTED, "all attackers dead does not end planted round")
    check(game.begin_defuse(5), "defender starts defuse")
    game.tick(6.9)
    check(game.phase == Rules.PLANTED and game.scores == [0, 0], "defuse requires full duration")
    game.tick(0.2)
    check(game.phase == Rules.ROUND_END and game.round_winner == 1 and game.result_reason == "defused", "defuse awards defenders")
    check(game.scores == [0, 1], "round scored once")
    game.eliminate(6, Vector3.ZERO)
    check(game.scores == [0, 1], "post-round deaths cannot score")
    game.tick(5.0)
    check(game.round_number == 2 and game.phase == Rules.PREPARE, "intermission begins next round")
    check(game.alive.count(true) == 10 and game.bomb_state == "carried" and game.planted_site == "", "round reset restores all lives and objective")

    game = live()
    game.begin_plant(game.carrier, "A")
    game.tick(2.0)
    game.eliminate(game.carrier, Vector3(3, 1, 2))
    check(game.interactor == -1 and game.bomb_state == "dropped", "carrier death cancels plant and drops bomb")
    check(game.pickup_bomb(1), "teammate recovers dead carrier bomb")
    game.begin_plant(1, "A")
    game.tick(4.0)
    game.begin_defuse(5)
    game.tick(3.0)
    game.eliminate(5, Vector3.ZERO)
    check(game.interactor == -1 and game.phase == Rules.PLANTED, "defuser death cancels defuse without resetting fuse")
    check(game.begin_defuse(6) and game.interaction_elapsed == 0.0, "replacement defuser begins from zero")

    game = live()
    game.remaining = 4.0
    game.begin_plant(game.carrier, "A")
    game.tick(4.0)
    check(game.phase == Rules.ROUND_END and game.round_winner == 1 and game.result_reason == "time_expired", "plant must finish before round deadline")
    game = planted()
    game.remaining = 7.0
    game.begin_defuse(5)
    game.tick(7.0)
    check(game.round_winner == 0 and game.result_reason == "detonated", "defuse must finish before fuse deadline")
    game = planted()
    game.tick(40.0)
    check(game.round_winner == 0 and game.result_reason == "detonated", "unattended planted bomb detonates")

    game = live()
    for slot in 5:
        game.eliminate(slot, Vector3.ZERO)
    check(game.round_winner == 1 and game.result_reason == "attack_eliminated", "attack elimination before plant loses round")
    game = live()
    for slot in range(5, 10):
        game.eliminate(slot, Vector3.ZERO)
    check(game.round_winner == 0 and game.result_reason == "defense_eliminated", "defender elimination wins for attack")
    game.switch_after = 1
    game.tick(game.intermission_seconds)
    check(game.attacking_team == 1 and game.team_of(game.carrier) == 1, "halftime swaps roles not persistent teams")
    check(game.scores == [1, 0], "halftime preserves team scores")

    game = live()
    game.rounds_to_win = 1
    game.tick(game.round_seconds)
    check(game.phase == Rules.MATCH_END and game.winner == 1, "target round score finishes match")
    var before: Dictionary = game.snapshot()
    game.tick(999.0)
    game.start_round()
    check(game.snapshot() == before, "finished match cannot silently restart")
    var whole = live()
    var sliced = live()
    whole.tick(257.3)
    for i in 2573:
        sliced.tick(0.1)
    check(whole.phase == sliced.phase and whole.scores == sliced.scores and whole.round_number == sliced.round_number,
        "large and small time steps produce same rounds")
    check(absf(whole.remaining - sliced.remaining) < 0.001, "time accounting independent of frame duration")

    var final_defuse = planted()
    final_defuse.rounds_to_win = 1
    var completed := {"count": 0}
    final_defuse.objective_completed.connect(func(_slot: int, _kind: String) -> void: completed.count += 1)
    final_defuse.begin_defuse(5)
    final_defuse.tick(final_defuse.defuse_seconds)
    check(final_defuse.phase == Rules.MATCH_END and completed.count == 1,
        "match-winning defuse records objective before settlement")

    var attributed = live()
    attributed.drop_bomb(0, Vector3.ZERO)
    attributed.pickup_bomb(1)
    attributed.begin_plant(1, "A")
    attributed.tick(attributed.plant_seconds)
    attributed.remaining = 0.01
    var detonation := {"slot": -1}
    attributed.bomb_detonated.connect(func(_pos: Vector3, slot: int) -> void: detonation.slot = slot)
    attributed.tick(0.02)
    check(detonation.slot == 1 and attributed.planted_by == 1,
        "detonation retains the actual planter for attribution")
    print("[BOMB-RULES] checks=%d failed=%d" % [checks, failed])
    quit(1 if failed else 0)
