extends Node3D

@export var combat_style := "mobile"
@export var match_map := "cargo"
## 场地半宽边界（x, z）：cargo 甲板 28×56 → 半宽 (14, 28)，容量外还有舷墙缓冲；
## freight 堆场 40×44 → 半宽 (20, 22)。别的小图各自在场景里覆写。
@export var match_bounds := Vector2(14.0, 28.0)
var checks := 0
var failed := 0
var frame_ms: Array[float] = []
var game: Node3D
var shots := [0, 0]
var travelled := {}
var previous_shots := {}
var previous_distance := {}
var bot_shooters := {}
var capture_dir := ""


func check(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("[FAIL] " + label)


func _ready() -> void:
    run.call_deferred()


func _process(delta: float) -> void:
    if is_instance_valid(game) and game.phase == "running" and DisplayServer.get_name() != "headless":
        frame_ms.append(delta * 1000.0)


func frame_metrics() -> Dictionary:
    if frame_ms.is_empty():
        return {"rendered": false}
    frame_ms.sort()
    var total := 0.0
    for value in frame_ms:
        total += value
    var p99 := frame_ms[mini(frame_ms.size() - 1, int(ceil(frame_ms.size() * 0.99)) - 1)]
    return {"rendered": true, "frames": frame_ms.size(), "mean_fps": 1000.0 * frame_ms.size() / maxf(total, 0.001),
        "p99_frame_ms": p99, "worst_frame_ms": frame_ms[-1]}


func capture(label: String) -> void:
    if capture_dir.is_empty() or DisplayServer.get_name() == "headless":
        return
    await RenderingServer.frame_post_draw
    get_viewport().get_texture().get_image().save_png(capture_dir.path_join(label + ".png"))


func sample() -> void:
    for row: Dictionary in game.roster:
        var actor = row.actor
        if not is_instance_valid(actor) or actor is Player or actor.is_dead:
            continue
        var id: int = actor.get_instance_id()
        var count: int = actor.shots_fired
        shots[int(row.team)] += count - int(previous_shots.get(id, 0))
        previous_shots[id] = count
        if count > 0:
            bot_shooters[row.slot] = true
        var distance: float = actor.distance_travelled
        travelled[row.slot] = float(travelled.get(row.slot, 0.0)) + distance - float(previous_distance.get(id, 0.0))
        previous_distance[id] = distance
        if not actor.global_position.is_finite() or absf(actor.global_position.x) > match_bounds.x or absf(actor.global_position.z) > match_bounds.y:
            check(false, "actor remained inside arena: " + str(row.slot))


func run() -> void:
    capture_dir = OS.get_environment("TDM_CAPTURE_DIR")
    game = load("res://scenes/tdm/match.tscn").instantiate()
    # 对局配置走注入（45s 测试局）：match 先从 TdmSettings 落默认，注入键再覆盖。
    game.config = {"time_limit": 45, "kill_limit": 100, "map": match_map, "style": combat_style}
    get_tree().root.add_child(game)
    get_tree().current_scene = game
    var began := Time.get_ticks_msec()
    while game.phase == "loading" and Time.get_ticks_msec() - began < 45000:
        await get_tree().process_frame
    check(game.phase == "running", "live match starts")
    if game.phase != "running":
        complete()
        return
    await capture("01-player-spawn")
    game.hud.set_scoreboard(true)
    await capture("02-scoreboard")
    game.hud.set_scoreboard(false)
    game.eliminate_environment(game.player)
    game.roster[0].respawn = 12.0
    var saw_absence := false
    var absent_shots := 0
    var capture_combat := false
    var movement_started := false
    var movement_checked := false
    var movement_origin := Vector3.ZERO
    var movement_actor: Player
    var started := Time.get_ticks_msec()
    while game.phase == "running" and Time.get_ticks_msec() - started < 150000:
        await get_tree().physics_frame
        sample()
        if game.remaining < 42.0 and game.remaining > 34.0:
            saw_absence = saw_absence or game.player.is_dead
            absent_shots = shots[0] + shots[1]
        if game.remaining < 29.0 and not movement_started and not game.player.is_dead:
            movement_started = true
            movement_actor = game.player
            movement_origin = game.player.global_position
            Input.action_press("move_forward")
        if game.remaining < 27.5 and movement_started and not movement_checked:
            movement_checked = true
            Input.action_release("move_forward")
            check(is_instance_valid(movement_actor) and movement_actor.global_position.distance_to(movement_origin) > 0.3, "real player movement responds to input")
        if game.remaining < 22.0 and not capture_combat:
            capture_combat = true
            game.overview.make_current()
            await capture("03-ship-combat")
            game.player.cam.make_current()
    Input.action_release("move_forward")
    check(movement_checked, "human control path exercised")
    check(game.phase == "finished", "live timer reaches completion")
    check(saw_absence, "player absent while bots operate")
    check(absent_shots > 0, "AI fires while human is dead")
    check(game.roster[0].deaths >= 1 and is_instance_valid(game.player), "player returns from respawn")
    check(shots[0] > 0, "blue AI engages")
    check(shots[1] > 0, "orange AI engages")
    check(game.scores[0] > 0, "blue team earns real kills")
    check(game.scores[1] > 0, "orange team earns real kills")
    check(bot_shooters.size() >= 5, "multiple bots take part rather than one duel")
    for slot in range(1, 10):
        check(float(travelled.get(slot, 0.0)) > 3.0, "bot leaves spawn " + str(slot))
    check(game.roster.size() == 10, "roster remains bounded through respawns")
    check(game.deaths.entries.size() <= 8, "live corpse count remains bounded")
    check(game.feed.size() <= 5, "kill feed bounded")
    check(game.get_snapshot().phase == "finished", "result state reaches HUD")
    await capture("04-results")
    print("TDM_LIVE_METRICS ", JSON.stringify({"scores": game.scores, "shots": shots,
        "shooters": bot_shooters.keys(), "distance": travelled, "corpses": game.deaths.entries.size(),
        "elapsed_wall_ms": Time.get_ticks_msec() - started, "style": combat_style, "frame_metrics": frame_metrics()}))
    complete()


func complete() -> void:
    print("[TDM-LIVE] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(1 if failed else 0)
