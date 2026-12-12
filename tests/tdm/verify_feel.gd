extends Node3D
## TDM 手感契约（2026-12-08）：玩家侧「机动风格举枪归零 + 后坐靠相机」与
## bot 侧「强度档真值表」必须同时成立。
## 这两条都是可数的账：散布是数值、弹道沿不准星是行为、档位分不分得开是命中率。
## 数值口径来自 tests/tdm/probe_player_feel.gd / probe_tdm_difficulty.gd 的实测回抄。

const Style = preload("res://scripts/tdm/combat_style.gd")
const TdmAi = preload("res://scripts/tdm/tdm_ai.gd")
const TdmSettings = preload("res://scripts/tdm/tdm_settings.gd")
const Rules = preload("res://scripts/tdm/mode_rules.gd")

class MatchFixture:
    extends "res://scripts/tdm/match.gd"
    func _ready() -> void:
        pass
    func _physics_process(_delta: float) -> void:
        pass


class Arena:
    extends Node3D
    func route_points(_team: int, _lane: int) -> Array[Vector3]:
        return []


## 只开火、不想事情的 bot 壳：is_on_floor 走真实 move_and_slide
class FiringBot:
    extends "res://scripts/tdm/team_bot.gd"
    var probe_speed := 0.0
    func _physics_process(_delta: float) -> void:
        velocity.x = probe_speed
        velocity.y = -0.5 if is_on_floor() else velocity.y - ActorKit.GRAVITY * get_physics_process_delta_time()
        velocity.z = 0.0
        move_and_slide()


class TargetBody:
    extends CharacterBody3D
    var match_controller: Node
    var team_id := 1
    var slot_id := 2
    var hp := 1000.0
    var is_dead := false
    var spawn_protection := 0.0
    var hits := 0
    func receive_weapon_hit(amount: float, head: bool, from_pos: Vector3,
            attacker: Node3D, part: String = "", impact: Dictionary = {}) -> Dictionary:
        hp = 1000.0
        var receipt: Dictionary = match_controller.damage_actor(self, amount, attacker, head,
            from_pos, part, impact)
        if bool(receipt.get("accepted", false)):
            hits += 1
        return receipt
    func on_hit(_from: Vector3) -> void:
        pass
    func on_eliminated(_from: Vector3, _part: String, _head: bool) -> void:
        pass


var checks := 0
var failed := 0
var fx: Node3D


## 特效挂点要定期换掉：一次连打几百发会攒下上千个曳光/血雾节点和它们的 tween，
## 节点树变大后每次 append 都变慢（实测同一套判据跑到 10 分钟以上）。
func _new_fx() -> void:
    var old := fx
    fx = Node3D.new()
    fx.name = "FeelFx"
    add_child(fx)
    Effects.level_root = fx
    if old != null and is_instance_valid(old):
        old.free()


func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("[TDM-FEEL] FAIL ", label)


func _ready() -> void:
    _run.call_deferred()


func _sync(frames := 4) -> void:
    for _i in frames:
        await get_tree().physics_frame


func _run() -> void:
    _new_fx()
    await _sync(2)
    _style_laws()
    _ai_table_contract()
    await _bot_tiers_behave()
    print("[TDM-FEEL] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(1 if failed else 0)


# ── 玩家侧：机动风格散布法 ──────────────────────────────────────────────
func _style_laws() -> void:
    for id in ["ak", "vk9", "m870", "p17", "ar15"]:
        var d: WeaponData = WeaponData.make(id)
        var full: float = Style.mobile_spread(d, 1.0, 7.0, true, true)
        check(is_equal_approx(full, 0.0), id + " 举到位散布归零（指哪打哪）")
        var hip: float = Style.mobile_spread(d, 0.0, 0.0, false, false)
        check(hip > 0.0 and hip < d.spread_hip_deg, id + " 腰射比原值收紧（%.2f < %.2f）" % [hip, d.spread_hip_deg])
        var prev := INF
        var monotonic := true
        for ads in [0.0, 0.3, 0.5, 0.7, 0.9, 1.0]:
            var v: float = Style.mobile_spread(d, ads, 5.0, false, false)
            monotonic = monotonic and v <= prev + 0.0001
            prev = v
        check(monotonic, id + " 举枪过程单调收口，没有回头变飘的区间")
        check(Style.mobile_spread(d, 0.0, 7.0, false, false) > Style.mobile_spread(d, 0.0, 0.0, false, false),
            id + " 腰射仍惩罚移动")
        check(Style.mobile_spread(d, 0.0, 0.0, true, false) > hip, id + " 滞空比落地飘")
        check(Style.mobile_spread(d, 0.0, 0.0, false, true) > hip, id + " 滑铲比站定飘")
    # 经典风格是另一套口径，不许被这次改动带跑
    var ak: WeaponData = WeaponData.make("ak")
    check(is_equal_approx(Style.classic_spread(ak, 0.0, false), 0.18), "经典风格站立散布仍是 0.18°")
    check(Style.movement_speed("rifle", false) < Style.movement_speed("smg", false), "经典风格步枪比冲锋枪慢")
    # 后坐按枪族分档，且绝对抬量各枪不同
    check(Style.mobile_recoil_vert("rifle") > Style.mobile_recoil_vert("shotgun"),
        "机动后坐：全自动靠倍率补射速差")
    var kick_rifle: float = ak.recoil_vert * Style.mobile_recoil_vert("rifle")
    var kick_pistol: float = WeaponData.make("p17").recoil_vert * Style.mobile_recoil_vert("pistol")
    check(kick_rifle > kick_pistol, "每把枪的上抬绝对量不同（AK %.2f > P17 %.2f）" % [kick_rifle, kick_pistol])
    # 抖动要算「每枪基础值 × 风格倍率」的绝对量：霰弹 0.17×1.6 vs 冲锋 0.07×1.6
    var shake_shot: float = Player.fire_shake_for("shotgun", false, 2) * Style.mobile_shake_scale("shotgun")
    var shake_smg: float = Player.fire_shake_for("smg", false, 2) * Style.mobile_shake_scale("smg")
    check(shake_shot > shake_smg, "霰弹屏幕抖动的绝对量比冲锋枪大（%.3f > %.3f）" % [shake_shot, shake_smg])
    check(Style.mobile_recoil_horiz("rifle") <= Style.mobile_recoil_vert("rifle"),
        "横向抬量不超过垂直（随机游走没有恢复项）")
    check(is_equal_approx(Player.fire_shake_for("rifle", false, 2), 0.10), "主线开火抖动表未被动到")


# ── bot 侧：强度档真值表 ────────────────────────────────────────────────
func _ai_table_contract() -> void:
    var ids: Array[String] = []
    for key in TdmAi.LEVELS.keys():
        ids.append(String(key))
    check(ids == TdmSettings.AI_LEVELS.duplicate(),
        "档位键集与 TdmSettings.AI_LEVELS 逐字同序（防字符串键漂移）")
    var rookie: Dictionary = TdmAi.row("rookie")
    var veteran: Dictionary = TdmAi.row("veteran")
    var elite: Dictionary = TdmAi.row("elite")
    for row in [rookie, veteran, elite]:
        for key in ["reaction_scale", "spread_scale", "spread_floor", "lag_s", "error_deg"]:
            check(row.has(key) and is_equal_approx(float(row[key]), float(row[key])),
                "档位字段齐全且为有限数：" + String(key))
    check(float(rookie["spread_floor"]) > float(veteran["spread_floor"])
        and float(veteran["spread_floor"]) > float(elite["spread_floor"]),
        "散布下限按档位递减（经典风格站定也能分档）")
    check(float(rookie["lag_s"]) > float(veteran["lag_s"]) and float(veteran["lag_s"]) > float(elite["lag_s"]),
        "瞄点滞后按档位递减（走位回报的强度差）")
    check(float(rookie["error_deg"]) > float(elite["error_deg"]), "系统性瞄点偏差新兵最大")
    check(int(rookie["burst"][1]) < int(elite["burst"][1]), "新兵点射更短（靠量蒙不是靠控）")
    check(not String(TdmAi.display_name("rookie")).is_empty(), "档位有中文名")
    check(float(TdmAi.row("cheater")["reaction_scale"]) == float(veteran["reaction_scale"]),
        "非法档位回落默认，不让一局起不来")


func _make_game(tier: String, style: String) -> Node3D:
    var g := MatchFixture.new()
    g.config = {"style": style, "ai_level": tier, "weapon_lock": "all"}
    g.match_seed = 20261208
    for slot in 10:
        g.roster.append({"slot": slot, "name": "n%d" % slot, "team": 0 if slot < 5 else 1,
            "kills": 0, "deaths": 0, "player": slot == 0, "actor": null, "respawn": 0.0})
    g.map = Arena.new()
    g.add_child(g.map)
    g.rules = Rules.new(g, "tdm")
    g.phase = "running"
    add_child(g)
    var floor_body := StaticBody3D.new()
    floor_body.collision_layer = 1
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(400, 1.0, 400)
    shape.shape = box
    floor_body.add_child(shape)
    floor_body.position = Vector3(0, -0.5, 0)
    g.add_child(floor_body)
    return g


func _make_bot(g: Node3D, slot: int, team: int) -> Node3D:
    var b := FiringBot.new()
    b.match_controller = g
    b.slot_id = slot
    b.team_id = team
    g.roster[slot].actor = b
    g.add_child(b)
    b._nav.avoidance_enabled = false
    b.spawn_protection = 0.0
    return b


func _make_target(g: Node3D) -> TargetBody:
    var d := TargetBody.new()
    d.match_controller = g
    var capsule := CollisionShape3D.new()
    var shape := CapsuleShape3D.new()
    shape.radius = 0.34
    shape.height = 1.8
    capsule.shape = shape
    capsule.position.y = 0.9
    d.add_child(capsule)
    g.add_child(d)
    d.add_to_group("tdm_combatants")
    # 判定只走 Hitboxes 那六块肉（层 32）：胶囊本体退到碰撞之外，
    # 否则射线先打在胶囊上，量到的是「胶囊命中率」而不是身体的命中率
    d.collision_layer = 0
    d.collision_mask = 0
    g.roster[d.slot_id].actor = d
    g.roster[d.slot_id].team = d.team_id
    Hitboxes.attach(d, null)
    d.set_meta("hitbox_rig", null)
    return d


## 目标横向速度是「假」的：身体不动只给速度，与真跑动在几何上等价
## （bot 瞄的是 lag 秒前的你 = 现在你身侧 lag×v 米处），但不需要推进帧。
func _burst(bot: Node3D, target: CharacterBody3D, shots: int, bot_speed: float, target_speed: float) -> float:
    var before: int = target.hits
    var aim: Vector3 = Hitboxes.point_at(target, Hitboxes.TORSO) - bot.eye_position()
    bot.rotation.y = atan2(-aim.x, -aim.z)
    bot.probe_speed = bot_speed
    target.velocity = Vector3(target_speed, 0.0, 0.0)
    await get_tree().physics_frame
    bot._reroll_aim_bias()
    var s := 0
    while s < shots:
        s += 1
        if s % 25 == 1:
            _new_fx()
        bot._fire_clock = 0.0
        bot._reload_clock = 0.0
        bot._ammo = bot._weapon.mag_size
        bot.target = target
        bot._try_fire()
    return float(target.hits - before) / float(shots)


## 行为层：档位必须打得出差别，且「跑起来的人」比「站桩的人」更值
func _bot_tiers_behave() -> void:
    var rate := {}
    for style in [Style.MOBILE, Style.CLASSIC]:
        for tier in TdmSettings.AI_LEVELS:
            var g := _make_game(String(tier), style)
            var bot := _make_bot(g, 1, 0)
            var target := _make_target(g)
            await _sync(6)
            bot.apply_gun("ak")
            target.global_position = Vector3(0.0, 0.0, -12.0)
            await _sync(1)
            var level: Dictionary = TdmAi.row(String(tier))
            check(is_equal_approx(bot._spread_floor, float(level["spread_floor"]))
                and is_equal_approx(bot._aim_lag, float(level["lag_s"]))
                and is_equal_approx(bot._aim_error_deg, float(level["error_deg"])),
                "%s 档三项目录落到 bot 身上" % tier)
            var deg_still: float = bot._shot_spread()
            check(deg_still >= float(level["spread_floor"]) - 0.0001,
                "%s·%s 站定也有散布下限（%.2f°），不会塌成激光" % [style, tier, deg_still])
            # 滞后：目标速度直读进瞄点，跑起来的人从此值回票价
            target.velocity = Vector3(6.0, 0.0, 0.0)
            var shifted: Vector3 = bot._aim_at(target)
            target.velocity = Vector3.ZERO
            var centre := Hitboxes.point_at(target, Hitboxes.TORSO)
            check(shifted.distance_to(centre) >= bot._aim_lag * 6.0 - 0.05,
                "%s 瞄点按目标速度回退（%.2fm）" % [tier, shifted.distance_to(centre)])
            var still := await _burst(bot, target, 160, 1.7, 0.0)
            var running := await _burst(bot, target, 160, 1.7, 6.0)
            rate[String(style) + "/" + String(tier)] = {"still": still, "running": running}
            print("[TDM-FEEL] info %s/%s deg=%.2f 站靶=%.2f 跑靶=%.2f" % [style, tier, deg_still, still, running])
            check(running < still, "%s·%s 目标横向跑动后命中率下降（%.2f → %.2f）" % [style, tier, still, running])
            g.free()
            await _sync(1)
    for style in [Style.MOBILE, Style.CLASSIC]:
        var r_new: Dictionary = rate[style + "/rookie"]
        var r_old: Dictionary = rate[style + "/veteran"]
        var r_elite: Dictionary = rate[style + "/elite"]
        check(float(r_new["still"]) < float(r_old["still"]) + 0.0001
            and float(r_old["still"]) <= float(r_elite["still"]) + 0.0001,
            "%s 站靶命中率按档位递增（新兵 %.2f ≤ 老兵 %.2f ≤ 精英 %.2f）" % [
                style, r_new["still"], r_old["still"], r_elite["still"]])
        check(float(r_elite["still"]) - float(r_new["still"]) > 0.25,
            "%s 最冷档与最热档站靶命中率差 >25 个点（实测 %.2f）" % [style, float(r_elite["still"]) - float(r_new["still"])])
