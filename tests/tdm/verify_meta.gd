extends Node3D
## TDM 设置/生涯/菜单链契约：
## ① TdmSettings 明文存档回环（写→读→坏档回落）；② TdmCareer 记账与摘要；
## ③ 主菜单按钮 → 设置面板 → 开始死斗 → 真进 match（P0 菜单 bug 的回归哨兵）。

const TdmSettings = preload("res://scripts/tdm/tdm_settings.gd")
const TdmCareer = preload("res://scripts/tdm/tdm_career.gd")
const TdmRank = preload("res://scripts/tdm/tdm_rank.gd")
const TdmPerks = preload("res://scripts/tdm/tdm_perks.gd")

var checks := 0
var failed := 0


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
    _check_settings()
    _check_career()
    await _check_menu_chain()
    print("[TDM-META] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(1 if failed else 0)


func _check_settings() -> void:
    # 写→读回环
    TdmSettings.write({"map": "depot", "mode": "kc", "kill_limit": 50, "time_limit": 300,
        "respawn_delay": 5, "ai_level": "elite", "weapon_lock": "shotgun",
        "loadout": ["qbz", "m490", "ir40"]})
    var back: Dictionary = TdmSettings.read()
    check(back.map == "depot" and int(back.kill_limit) == 50 and int(back.time_limit) == 300,
        "settings roundtrip map/limits")
    check(String(back.mode) == "kc" and int(back.respawn_delay) == 5
        and String(back.ai_level) == "elite" and String(back.weapon_lock) == "shotgun",
        "settings roundtrip mode/respawn/ai/lock")
    check(String(back.loadout[0]) == "qbz" and String(back.loadout[1]) == "m490"
        and String(back.loadout[2]) == "ir40", "settings roundtrip loadout")
    # 坏档（明文可改）全部回落默认，槽位错配的枪不收
    var dirty: Dictionary = TdmSettings.validated({"map": "atlantis", "mode": "battle_royale",
        "kill_limit": 7, "time_limit": 13, "respawn_delay": 99, "ai_level": "cheater",
        "weapon_lock": "railgun", "loadout": ["p17", "ak", "m870"]})
    check(dirty.map == TdmSettings.DEFAULT_MAP and int(dirty.kill_limit) == TdmSettings.DEFAULT_KILL
        and int(dirty.time_limit) == TdmSettings.DEFAULT_TIME, "dirty settings fall back")
    check(String(dirty.mode) == "tdm" and int(dirty.respawn_delay) == 3
        and String(dirty.ai_level) == "veteran" and String(dirty.weapon_lock) == "all",
        "dirty mode/respawn/ai/lock fall back")
    check(String(dirty.loadout[0]) == "ak", "wrong-slot gun rejected to slot default")
    # 越界杀数/局时只收表内值
    var partial: Dictionary = TdmSettings.validated({"kill_limit": 100, "time_limit": 600})
    check(int(partial.kill_limit) == 100 and int(partial.time_limit) == 600,
        "listed limits accepted")
    var demolition: Dictionary = TdmSettings.validated({"map": "cargo", "mode": "demolition"})
    check(String(demolition.mode) == "demolition" and String(demolition.map) == "freight",
        "demolition always validates onto the dual-site map")
    var ffa: Dictionary = TdmSettings.validated({"map": "cargo", "mode": "ffa"})
    check(String(ffa.mode) == "ffa" and String(ffa.map) == "motel",
        "ffa always validates onto the motel ring arena")
    check(String(TdmSettings.MODES[-1]) == "ffa" and TdmSettings.MODES.size() == 6,
        "mode catalog exposes six modes including ffa")
    TdmSettings.request_training()
    check(TdmSettings.training_requested and TdmSettings.consume_training_request() \
        and not TdmSettings.training_requested, "training request is consumed once")
    TdmSettings.request_training()
    TdmSettings.cancel_training_request()
    check(not TdmSettings.training_requested, "failed transition can roll back training request")


func _check_career() -> void:
    var before: Dictionary = TdmCareer.read()
    var updated: Dictionary = TdmCareer.record_match({"winner": 0, "player_team": 0,
        "map_id": "cargo", "kills": 12, "deaths": 4, "streak": 5})
    check(int(updated.matches) == int(before.matches) + 1, "career match counted")
    check(int(updated.wins) == int(before.wins) + 1 and int(updated.kills) == int(before.kills) + 12,
        "career win and kills counted")
    check(int(updated.best_streak) == maxi(int(before.best_streak), 5), "career best streak")
    check(int(updated.map_matches.get("cargo", 0)) == int(before.map_matches.get("cargo", 0)) + 1,
        "career per-map match counted")
    var drawn: Dictionary = TdmCareer.record_match({"winner": -1, "player_team": 0,
        "map_id": "motel", "kills": 0, "deaths": 0, "streak": 0})
    check(int(drawn.draws) == int(updated.draws) + 1, "career draw counted")
    check(String(TdmCareer.summary_line({})).is_empty(), "empty career has no summary")
    check(String(TdmCareer.summary_line(drawn)).contains("死斗生涯"), "career summary line")
    var bomb: Dictionary = TdmCareer.record_match({"winner": 0, "player_team": 0,
        "map_id": "freight", "mode": "demolition", "kills": 3, "deaths": 2, "streak": 0,
        "bomb_plants": 2, "bomb_defuses": 1})
    check(int(bomb.mode_matches.get("demolition", 0)) == int(drawn.mode_matches.get("demolition", 0)) + 1,
        "career counts demolition matches")
    check(int(bomb.mode_wins.get("demolition", 0)) == int(drawn.mode_wins.get("demolition", 0)) + 1,
        "career counts demolition wins")
    check(int(bomb.bomb_plants) == int(drawn.bomb_plants) + 2 and int(bomb.bomb_defuses) == int(drawn.bomb_defuses) + 1,
        "career counts player plants and defuses")
    check(String(TdmCareer.summary_line(bomb)).contains("安放"), "career summary exposes bomb objectives")

    # 段位（P2-3）：8 段纯本地评级，分数推导段位、单局净分钳制、坏档回落。
    check(TdmRank.TIERS.size() == 8 and String(TdmRank.TIERS[0].name) == "青铜"
        and String(TdmRank.TIERS[7].name) == "传奇", "eight tiers bronze to legend")
    check(String(TdmRank.name_for(0)) == "青铜" and String(TdmRank.name_for(120)) == "黑铁"
        and String(TdmRank.name_for(2200)) == "传奇", "tier thresholds map correctly")
    var win: int = TdmRank.points_for({"winner": 0, "player_team": 0, "kills": 10, "deaths": 2, "streak": 5})
    var loss: int = TdmRank.points_for({"winner": 1, "player_team": 0, "kills": 2, "deaths": 10, "streak": 0})
    var draw: int = TdmRank.points_for({"winner": -1, "player_team": 0, "kills": 5, "deaths": 5, "streak": 0})
    check(win > 0 and win > draw and draw > loss and loss >= -18, "win/draw/loss point ordering")
    check(TdmRank.points_for({"winner": 0, "player_team": 0, "kills": 999, "deaths": 0, "streak": 99}) <= 80,
        "single match points capped")
    var dirty_rank: Dictionary = TdmCareer.validated({"rank_points": -50})
    check(int(dirty_rank.rank_points) == 0, "negative rank points fall back to zero")
    var before_rank: Dictionary = TdmCareer.read()
    var ranked: Dictionary = TdmCareer.record_match({"winner": 0, "player_team": 0,
        "map_id": "cargo", "kills": 8, "deaths": 2, "streak": 6})
    check(int(ranked.rank_points) == int(before_rank.rank_points)
        + TdmRank.points_for({"winner": 0, "player_team": 0, "kills": 8, "deaths": 2, "streak": 6}),
        "rank points accumulate on settlement")
    var fake: Dictionary = {"matches": 3, "rank_points": 350}
    check(String(TdmRank.name_for(int(fake.rank_points))) == "白银"
        and String(TdmRank.summary_line(fake)).contains("白银"), "rank summary reads derived tier")
    check(not String(TdmRank.summary_line(fake)).is_empty()
        and String(TdmRank.summary_line({})).is_empty(), "rank summary stays empty for blank career")

    # 技能特长（P2-2）：12 选表、三槽校验、重复/非法回落、存档回环。
    check(TdmPerks.DEFS.size() == 13 and TdmPerks.ids().size() == 13,
        "twelve perks plus the empty slot")
    var legal_perks: Array[String] = TdmPerks.validated(["quick_reload", "tough", "scavenger"])
    check(legal_perks[0] == "quick_reload" and legal_perks[1] == "tough"
        and legal_perks[2] == "scavenger", "perk slots accept legal ids")
    var dirty_perks: Array[String] = TdmPerks.validated(["cheater", "tough", "tough"])
    check(dirty_perks[0].is_empty() and dirty_perks[1] == "tough" and dirty_perks[2].is_empty(),
        "illegal and duplicate perks fall back to empty")
    TdmSettings.write({"perks": ["hardline", "", "steady_aim"]})
    var perk_back: Dictionary = TdmSettings.read()
    check(String(perk_back.perks[0]) == "hardline" and String(perk_back.perks[2]) == "steady_aim",
        "perk settings roundtrip")
    check(String(TdmPerks.display_name("lightweight")) == "轻装上阵"
        and not String(TdmPerks.desc("quick_swap")).is_empty(), "perk labels and descriptions resolve")


func _check_menu_chain() -> void:
    var main: Node = load("res://scenes/main.tscn").instantiate()
    get_tree().root.add_child(main)
    get_tree().current_scene = main
    for frame in 30:
        await get_tree().process_frame
    var tdm_button: Button
    for b: Button in _all_buttons(main):
        # 精确匹配菜单入口：面板里玩法按钮也叫「团队死斗」，contains 会误按。
        if b.text == "团队死斗 · 5v5":
            tdm_button = b
    check(tdm_button != null, "menu exposes team deathmatch entry")
    if tdm_button == null:
        return
    tdm_button.pressed.emit()
    await wait_frames(2)
    var panel: CanvasLayer = _find_canvas(main, "团队死斗设置")
    check(panel != null and panel.visible, "setup panel opens from menu")
    if panel == null or not panel.visible:
        return
    var start: Button
    for b: Button in _all_buttons(panel):
        if b.text.replace(" ", "").contains("开始死斗"):
            start = b
    check(start != null, "setup panel exposes start button")
    if start == null:
        return
    start.pressed.emit()
    await wait_frames(2)
    # 转场会把主菜单整棵树释放（panel 随之消失）——只判「关了或没了」，别摸已释放对象。
    check(not is_instance_valid(panel) or not panel.visible, "panel closes on start")
    var began := Time.get_ticks_msec()
    var game: Node3D = null
    while Time.get_ticks_msec() - began < 60000:
        await get_tree().process_frame
        var cur := get_tree().current_scene
        if cur != null and cur.scene_file_path.ends_with("match.tscn"):
            game = cur
            break
    check(game != null, "menu chain lands in match scene")
    if game == null:
        return
    while game.phase == "loading" and Time.get_ticks_msec() - began < 60000:
        await get_tree().process_frame
    check(game.phase == "running", "match running after menu chain: " + String(game.error))
    check(game.roster.size() == 10, "roster formed after menu chain")
    # 收尾释放主场景与对局，别把泄漏带进退出统计。
    if is_instance_valid(game):
        game.free()
    await wait_frames(1)
    if is_instance_valid(main):
        main.free()


func _all_buttons(node: Node) -> Array[Button]:
    var out: Array[Button] = []
    _collect(node, out)
    return out


func _collect(node: Node, out: Array[Button]) -> void:
    for child in node.get_children():
        if child is Button:
            out.append(child)
        _collect(child, out)


func _find_canvas(node: Node, canvas_name: String) -> CanvasLayer:
    for child in node.get_children():
        if child is CanvasLayer and child.name == canvas_name:
            return child
        var found := _find_canvas(child, canvas_name)
        if found != null:
            return found
    return null
