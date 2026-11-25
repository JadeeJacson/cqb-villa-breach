extends Node3D
## 模式规则契约（P1）：杀确认（狗牌计分/友拾没收）、硬点（占控计时/争夺停表）、
## 军备竞赛（击杀进阶/下一生效/打完全表即胜）。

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


func _boot(config: Dictionary) -> Node3D:
    var game: Node3D = load("res://scenes/tdm/match.tscn").instantiate()
    game.config = config
    get_tree().root.add_child(game)
    get_tree().current_scene = game
    # 冻结走动但保住物理空间（PAUSABLE+树暂停，DISABLED 会把碰撞体踢出空间）：
    # 规则 tick 由本测试手动驱动，bot 不许随机走进占点/狗牌圈搅局。
    game.combatants.process_mode = Node.PROCESS_MODE_PAUSABLE
    get_tree().paused = true
    return game


func run() -> void:
    await _check_kc()
    await _check_hardpoint()
    await _check_gungame()
    print("[TDM-RULES] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(1 if failed else 0)


func _check_kc() -> void:
    var game := _boot({"mode": "kc", "kill_limit": 50, "time_limit": 600, "map": "cargo"})
    var began := Time.get_ticks_msec()
    while game.phase == "loading" and Time.get_ticks_msec() - began < 45000:
        await get_tree().process_frame
    check(game.phase == "running", "kc match starts")
    var enemy: Node3D = game.roster[5].actor
    enemy.spawn_protection = 0.0
    var before: Array = game.scores.duplicate()
    game.damage_actor(enemy, 1000.0, game.player, false, enemy.global_position)
    check(game.scores == before, "kc kill does not score directly")
    check(game.rules.tags.size() == 1, "kc kill drops a dog tag")
    var tag_pos: Vector3 = game.rules.tags[0].node.position
    check(game.rules.nearest_tag(tag_pos + Vector3(5, 0, 0)).distance_to(tag_pos) < 0.01,
        "nearest tag helper finds the dropped tag")
    # 敌方（tag 队=橙队死者）由蓝队拾取＝确认 +1
    game.player.position = tag_pos
    game.rules.tick(0.05)
    check(int(game.scores[0]) == int(before[0]) + 1, "enemy tag pickup confirms the kill")
    check(game.rules.tags.is_empty(), "confirmed tag is consumed")
    check(String(game.feed[-1].kind) == "确认", "confirmed pickup words the feed")
    # 友拾＝deny：橙队死者掉的牌被橙队捡走，不加分
    var enemy2: Node3D = game.roster[7].actor
    enemy2.spawn_protection = 0.0
    game.damage_actor(enemy2, 1000.0, game.player, false, enemy2.global_position)
    check(game.rules.tags.size() == 1, "second kill drops another tag")
    var deny_pos: Vector3 = game.rules.tags[0].node.position
    var ally_picker: Node3D = game.roster[6].actor   # 橙队＝死者同队
    ally_picker.position = deny_pos
    var before_deny: Array = game.scores.duplicate()
    game.rules.tick(0.05)
    check(game.scores == before_deny and game.rules.tags.is_empty(), "friendly pickup denies without score")
    check(String(game.feed[-1].kind) == "没收", "deny pickup words the feed")
    game.free()
    await wait_frames(2)


func _check_hardpoint() -> void:
    var game := _boot({"mode": "hardpoint", "kill_limit": 100, "time_limit": 600, "map": "cargo"})
    var began := Time.get_ticks_msec()
    while game.phase == "loading" and Time.get_ticks_msec() - began < 45000:
        await get_tree().process_frame
    check(game.phase == "running", "hardpoint match starts")
    check(game.rules.zone_points.size() == 3, "hardpoint exposes three zones")
    var center: Vector3 = game.rules.zone_status().center
    game.roster[1].actor.position = center
    var before: Array = game.scores.duplicate()
    game.rules.tick(1.2)
    check(int(game.scores[0]) > int(before[0]), "uncontested holder scores over time")
    game.roster[6].actor.position = center
    var contested: Array = game.scores.duplicate()
    game.rules.tick(1.0)
    check(game.scores == contested, "contested zone stops scoring")
    check(game.rules.zone_holder() == -1, "contested zone has no holder")
    game.free()
    await wait_frames(2)


func _check_gungame() -> void:
    var game := _boot({"mode": "gungame", "kill_limit": 50, "time_limit": 600, "map": "cargo"})
    var began := Time.get_ticks_msec()
    while game.phase == "loading" and Time.get_ticks_msec() - began < 45000:
        await get_tree().process_frame
    check(game.phase == "running", "gungame match starts")
    check(String(game.rules.gun_for(0)) == "ak", "gungame starts at the first gun")
    check(String(game.player.loadout_gun_id(0)) == "ak", "player loadout follows the ladder")
    check(String(game.player.loadout_gun_id(1)) == "ak", "gungame fills every slot with the ladder gun")
    var victim: Node3D = game.roster[5].actor
    victim.spawn_protection = 0.0
    game.damage_actor(victim, 1000.0, game.player, false, victim.global_position)
    check(int(game.rules.levels[0]) == 1, "kill advances the ladder")
    check(String(game.rules.gun_for(0)) == "ar15", "next gun is the second rung")
    # 热换枪：杀完手里立刻是下一把（经典军备节奏，不等重生），三槽同枪
    check(String(game.player.weapon_mgr.current().data.id) == "ar15",
        "kill hot-swaps the player to the next gun immediately")
    check(String(game.player.weapon_mgr.weapons[1].data.id) == "ar15"
        and String(game.player.weapon_mgr.weapons[2].data.id) == "ar15",
        "hot swap rebuilds every slot on the ladder gun")
    # bot 击杀同样进阶即换
    game.player.spawn_protection = 0.0
    game.damage_actor(game.player, 1000.0, game.roster[6].actor, false, Vector3.ZERO)
    check(int(game.rules.levels[6]) == 1, "bot kill advances its own ladder")
    check(String(game.roster[6].actor._weapon.id) == "ar15",
        "bot kill hot-swaps the bot's gun")
    # 重生沿用当前阶
    game._physics_process(3.1)
    check(String(game.player.weapon_mgr.current().data.id) == "ar15",
        "respawn keeps the advanced gun")
    for gun_id: String in game.rules.GUN_ORDER:
        check(WeaponData.slot_of(gun_id) >= 0, "ladder weapon registered: " + gun_id)
    game.rules.levels[0] = game.rules.GUN_ORDER.size() - 2
    game.rules.credit_kill(0, 0, 5, 1)
    check(String(game.player.weapon_mgr.current().data.id) == String(game.rules.GUN_ORDER[-1]),
        "penultimate kill equips actual final ladder weapon")
    # 打完全表即胜
    game.rules.levels[0] = game.rules.GUN_ORDER.size() - 1
    var final_victim: Node3D = game.roster[7].actor
    final_victim.spawn_protection = 0.0
    game.damage_actor(final_victim, 1000.0, game.player, false, final_victim.global_position)
    check(game.phase == "finished" and game.winner == 0, "completing the ladder wins the match")
    game.free()
    await wait_frames(2)
