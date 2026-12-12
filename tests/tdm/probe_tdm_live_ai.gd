extends Node3D
## 诊断件（不进回归门禁）：真图真对局里，三档 AI 的实弹散布与对玩家的杀伤速率。
## 玩家不做任何闪避（站桩 / 匀速横移两种），所以这是「bot 打不躲的人」的上界。
## 跑法（一次一组，靠环境变量点菜）：
##   PROBE_STYLE=mobile PROBE_TIER=rookie PROBE_MOTION=strafe PROBE_WINDOW=15 \
##     Godot --headless --path . res://tests/tdm/probe_tdm_live_ai.tscn

const WINDOW_S := 15.0

var rows: Array[Dictionary] = []


func _ready() -> void:
    _run.call_deferred()


func _run() -> void:
    var style := OS.get_environment("PROBE_STYLE")
    var tier := OS.get_environment("PROBE_TIER")
    var motion := OS.get_environment("PROBE_MOTION")
    var map_id := OS.get_environment("PROBE_MAP")
    var window := float(OS.get_environment("PROBE_WINDOW"))
    if style not in ["mobile", "classic"]:
        style = "mobile"
    if tier not in ["rookie", "veteran", "elite"]:
        tier = "veteran"
    if motion not in ["stand", "strafe"]:
        motion = "stand"
    if map_id not in ["cargo", "depot", "motel", "freight"]:
        map_id = "cargo"
    if window <= 0.0:
        window = WINDOW_S
    await _measure(style, tier, motion, map_id, window)
    for r in rows:
        print("[LIVE-AI] ", JSON.stringify(r))
    print("[LIVE-AI-DONE] rows=%d" % rows.size())
    get_tree().quit(0)


func _measure(style: String, tier: String, motion: String, map_id: String, window: float) -> void:
    var game: Node3D = load("res://scenes/tdm/match.tscn").instantiate()
    game.config = {"time_limit": 600, "kill_limit": 99999, "map": map_id,
        "style": style, "ai_level": tier}
    get_tree().root.add_child(game)
    get_tree().current_scene = game
    var began := Time.get_ticks_msec()
    while game.phase == "loading" and Time.get_ticks_msec() - began < 45000:
        await get_tree().process_frame
    if game.phase != "running":
        rows.append({"kind": "error", "style": style, "tier": tier, "phase": game.phase})
        if is_instance_valid(game):
            game.free()
        return
    var player: Node3D = game.player
    # 把玩家放到红队出生点：站桩不动也一定会被找上（否则 15 秒零接触，量不到东西）
    var pool: Array = []
    if game.map.has_method("opening_spawn_points"):
        pool = game.map.opening_spawn_points(1)
    if pool.is_empty() and game.map.has_method("spawn_points"):
        pool = game.map.spawn_points(1)
    var moved := false
    if not pool.is_empty():
        player.global_position = (pool[0] as Vector3) + Vector3.UP * 0.3
        player.velocity = Vector3.ZERO
        moved = true
    rows.append({"kind": "setup", "style": style, "tier": tier, "pool": pool.size(),
        "at": [player.global_position.x, player.global_position.y, player.global_position.z],
        "moved": moved, "phase": game.phase, "player_valid": is_instance_valid(player)})
    _last_hp = float(player.hp)
    var was_dead := false
    var spreads: Array[float] = []
    var speeds: Array[float] = []
    var engaged_frames := 0
    var red_shots := 0
    var last_shots := {}
    var hp_drops := 0
    var dmg_total := 0.0
    var deaths := 0
    var alive_span := 0.0
    var ttks: Array[float] = []
    var max_engagers := 0
    var on_player_shots := 0
    var on_player_frames := 0
    var any_target_frames := 0
    var min_dist := 1000.0
    var hits_close := 0
    var hits_mid := 0
    var hits_far := 0
    var move_speed: Array[float] = []
    var reload_frames := 0
    var t := 0.0
    var flip := 0.0
    var frames := int(window * 60.0)
    for frame in frames:
        if motion == "strafe":
            flip += 1.0 / 60.0
            if flip > 0.9:
                flip = 0.0
                Input.action_release("move_left")
                Input.action_release("move_right")
                Input.action_press("move_left" if _dir_flag else "move_right")
                _dir_flag = not _dir_flag
        await get_tree().physics_frame
        # 玩家死后 _spawn 会释放旧节点：本地引用每帧重新取，否则踩「previously freed」
        player = game.player
        if not is_instance_valid(player):
            continue
        if int(player.get_instance_id()) != _last_player_id:
            _last_player_id = int(player.get_instance_id())
            _last_hp = float(player.hp)
            alive_span = 0.0
            if not pool.is_empty():
                player.global_position = (pool[0] as Vector3) + Vector3.UP * 0.3
                player.velocity = Vector3.ZERO
        t += 1.0 / 60.0
        var engagers := 0
        var hunting := 0
        for row: Dictionary in game.roster:
            if int(row.team) == 0:
                continue
            var actor = row.actor
            if not is_instance_valid(actor) or actor.is_dead:
                continue
            var id: int = actor.get_instance_id()
            var count: int = actor.shots_fired
            var delta_shots: int = count - int(last_shots.get(id, 0))
            last_shots[id] = count
            red_shots += delta_shots
            min_dist = minf(min_dist, actor.global_position.distance_to(player.global_position))
            if is_instance_valid(actor.target) and not actor.target.is_dead:
                any_target_frames += 1
                if actor.target == player:
                    on_player_frames += 1
            if actor.target != player or player.is_dead:
                continue
            hunting += 1
            on_player_shots += delta_shots
            if is_instance_valid(actor.target) and not actor.target.is_dead:
                engaged_frames += 1
                spreads.append(actor._shot_spread())
                speeds.append(Vector2(actor.velocity.x, actor.velocity.z).length())
                if actor._reload_clock > 0.0:
                    reload_frames += 1
        max_engagers = maxi(max_engagers, hunting)
        var hp := float(player.hp)
        if hp < _last_hp - 0.001:
            hp_drops += 1
            dmg_total += _last_hp - hp
            # 把这一下伤害归到「此刻正在瞄我的最近那个 bot」的距离档上：
            # 5v5 的杀伤到底发生在贴脸还是中远距离，只有分开才看得出来档位管不管用
            var nearest := 1000.0
            for row: Dictionary in game.roster:
                if int(row.team) == 0:
                    continue
                var hunter = row.actor
                if is_instance_valid(hunter) and not hunter.is_dead and hunter.target == player:
                    nearest = minf(nearest, hunter.global_position.distance_to(player.global_position))
            if nearest < 4.0:
                hits_close += 1
            elif nearest < 10.0:
                hits_mid += 1
            else:
                hits_far += 1
        _last_hp = hp
        if not player.is_dead:
            move_speed.append(Vector2(player.velocity.x, player.velocity.z).length())
        if player.is_dead:
            if not was_dead and alive_span > 0.5:
                ttks.append(alive_span)
                deaths += 1
            alive_span = 0.0
            was_dead = true
        else:
            was_dead = false
            alive_span += 1.0 / 60.0
    Input.action_release("move_left")
    Input.action_release("move_right")
    spreads.sort()
    # _pct 是按序数取位的，speeds/move_speed 之前没排序就取 p50 = 读了个随机下标
    speeds.sort()
    move_speed.sort()
    var slow := 0
    var tiny := 0
    for i in spreads.size():
        if speeds[i] < 0.5:
            slow += 1
        if spreads[i] < 0.5:
            tiny += 1
    var ttd_sum := 0.0
    for v in ttks:
        ttd_sum += v
    rows.append({"kind": "live_ai", "style": style, "tier": tier, "motion": motion, "map": map_id,
        "window": t, "engaged_frames": engaged_frames, "red_shots": red_shots,
        "on_player_shots": on_player_shots, "on_player_frames": on_player_frames,
        "any_target_frames": any_target_frames, "min_dist": min_dist,
        "spread_p10": _pct(spreads, 0.10), "spread_p50": _pct(spreads, 0.50),
        "spread_p90": _pct(spreads, 0.90),
        "speed_p50": _pct(speeds, 0.50), "frac_still": float(slow) / maxf(1.0, float(spreads.size())),
        "frac_tiny_spread": float(tiny) / maxf(1.0, float(spreads.size())),
        "frac_reloading": float(reload_frames) / maxf(1.0, float(engaged_frames)),
        "max_engagers_on_player": max_engagers,
        "player_hp_drops": hp_drops, "player_dmg": dmg_total, "player_deaths": deaths,
        "hits_close": hits_close, "hits_mid": hits_mid, "hits_far": hits_far,
        "player_speed_p50": _pct(move_speed, 0.5),
        "ttd_mean": ttd_sum / maxf(0.001, float(ttks.size())),
        "dmg_per_sec": dmg_total / maxf(0.001, t), "hp_now": float(player.hp)})
    if is_instance_valid(game):
        game.free()
    await get_tree().process_frame


var _last_hp := 100.0
var _last_player_id := -1
var _dir_flag := true


func _pct(sorted_values: Array[float], q: float) -> float:
    if sorted_values.is_empty():
        return -1.0
    var idx := clampi(int(ceil(sorted_values.size() * q)) - 1, 0, sorted_values.size() - 1)
    return sorted_values[idx]
