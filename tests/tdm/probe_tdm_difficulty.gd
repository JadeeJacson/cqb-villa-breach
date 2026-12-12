extends Node3D
## 诊断件（不进回归门禁）：5v5 TDM 三档 AI 的真实散布、命中率与击杀速度。
## 只夹具化「场地/走路」，散布、弹道、伤害结算全部走生产代码。
## 跑法：
##   Godot --headless --path . res://tests/tdm/probe_tdm_difficulty.tscn

const Rules = preload("res://scripts/tdm/mode_rules.gd")
const Style = preload("res://scripts/tdm/combat_style.gd")

const TIERS := ["rookie", "veteran", "elite"]
const GUNS := ["ak", "vk9", "m870", "p17"]
const SPEEDS := [0.0, 1.7, 3.4, 4.7]
const DISTS := [6.0, 12.0, 20.0, 30.0]
const OFFSETS := [0.0, 4.0]
const SHOTS := 100
const LIVE_FRAMES := 300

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


## 只会站着/直着走、不会自己思考的开火壳：用于逐发散布采样（is_on_floor 真实）
class FiringBot:
    extends "res://scripts/tdm/team_bot.gd"
    var probe_speed := 0.0
    func _physics_process(_delta: float) -> void:
        velocity.x = probe_speed
        velocity.y = -0.5 if is_on_floor() else velocity.y - ActorKit.GRAVITY * get_physics_process_delta_time()
        velocity.z = 0.0
        move_and_slide()


## 完整 AI（索敌/反应/点射/换弹都跑），只是没有导航可走 → 原地据守
class LiveBot:
    extends "res://scripts/tdm/team_bot.gd"
    func _physics_process(delta: float) -> void:
        super(delta)
        move_and_slide()


class Dummy:
    extends Node3D
    var match_controller: Node
    var team_id := 1
    var slot_id := 2
    var hp := 100.0
    var is_dead := false
    var spawn_protection := 0.0
    var lethal := true
    var hits := 0
    var head := 0
    var limbs := 0
    var damage_taken := 0.0
    var died_at := -1.0
    var clock := 0.0
    func receive_weapon_hit(amount: float, is_head: bool, from_pos: Vector3,
            attacker: Node3D, part: String = "", impact: Dictionary = {}) -> Dictionary:
        if not lethal:
            hp = 100.0
        var receipt: Dictionary = match_controller.damage_actor(self, amount, attacker, is_head,
            from_pos, part, impact)
        if bool(receipt.get("accepted", false)):
            hits += 1
            damage_taken += amount
            if is_head:
                head += 1
            elif part.begins_with("limb"):
                limbs += 1
        return receipt
    func on_hit(_from: Vector3) -> void:
        pass
    func on_eliminated(_from: Vector3, _part: String, _head: bool) -> void:
        is_dead = true
        died_at = clock


var game: Node3D
var bot: Node3D
var dummy: Dummy
var fx: Node3D
var rows: Array[Dictionary] = []


func _ready() -> void:
    _run.call_deferred()


func _sync(frames := 4) -> void:
    for _i in frames:
        await get_tree().physics_frame


func _new_fx() -> void:
    var old := fx
    fx = Node3D.new()
    fx.name = "ProbeFx"
    add_child(fx)
    Effects.level_root = fx
    if old != null and is_instance_valid(old):
        old.free()


func _make_game(tier: String, style: String, seed_value := 20261208) -> Node3D:
    var g := MatchFixture.new()
    g.config = {"style": style, "ai_level": tier, "weapon_lock": "all"}
    g.match_seed = seed_value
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


func _make_bot(g: Node3D, script: GDScript, slot: int, team: int) -> Node3D:
    var b: Node3D = script.new()
    b.match_controller = g
    b.slot_id = slot
    b.team_id = team
    g.roster[slot].actor = b
    g.add_child(b)
    b._nav.avoidance_enabled = false
    b.spawn_protection = 0.0
    return b


func _make_dummy(g: Node3D, lethal: bool) -> Dummy:
    var d := Dummy.new()
    d.match_controller = g
    d.lethal = lethal
    g.add_child(d)
    d.add_to_group("tdm_combatants")
    g.roster[d.slot_id].actor = d
    # opponents() 读的是 roster 行的 team，不是 actor 自己的 team_id：两边必须对齐，
    # 否则靶子在索敌里是「队友」，bot 一枪都不会开（夹具第一版就是这么假绿的）。
    g.roster[d.slot_id].team = d.team_id
    Hitboxes.attach(d, null)
    return d


func _face(target: Node3D) -> void:
    var aim: Vector3 = Hitboxes.point_at(target, Hitboxes.TORSO) - bot.eye_position()
    bot.rotation.y = atan2(-aim.x, -aim.z)


func _run() -> void:
    await _sync(2)
    await _probe_tiers()
    await _probe_spread_table()
    await _self_test()
    await _probe_hit_rate()
    await _probe_live()
    await _probe_squad()
    _report()
    get_tree().quit(0)


## 1) 档位是否真的落到 bot 身上
func _probe_tiers() -> void:
    for tier in TIERS:
        game = _make_game(tier, Style.MOBILE)
        bot = _make_bot(game, FiringBot, 1, 0)
        await _sync(2)
        rows.append({"kind": "tier", "tier": tier, "reaction_scale": bot._reaction_scale,
            "spread_scale": bot._spread_scale,
            "dbg_cfg": str(game.config), "dbg_tree": bot.is_inside_tree(),
            "dbg_ready": bot.is_node_ready(), "dbg_valid": is_instance_valid(bot),
            "dbg_gun": str(bot._gun_id), "dbg_nav": str(bot._nav != null)})
        game.free()
        await _sync(1)


## 2) 生产函数直接吐的散布角度（风格 × 档位 × 速度 × 枪）
func _probe_spread_table() -> void:
    for style in [Style.MOBILE, Style.CLASSIC]:
        for tier in TIERS:
            game = _make_game(tier, style)
            bot = _make_bot(game, FiringBot, 1, 0)
            await _sync(4)
            for gun in GUNS:
                bot.apply_gun(gun)
                for speed in SPEEDS:
                    bot.probe_speed = speed
                    await _sync(1)
                    rows.append({"kind": "spread", "style": style, "tier": tier, "gun": gun,
                        "speed": speed, "on_floor": bot.is_on_floor(),
                        "scale": bot._spread_scale, "deg": bot._shot_spread(),
                        "ads": bot._weapon.spread_ads_deg, "hip": bot._weapon.spread_hip_deg})
            game.free()
            await _sync(1)


## 3) 零散布自检：证明物理射线认得出被挪走的判定框（否则命中率表全是假数据）
func _self_test() -> void:
    game = _make_game("elite", Style.MOBILE)
    bot = _make_bot(game, FiringBot, 1, 0)
    dummy = _make_dummy(game, false)
    await _sync(4)
    bot._spread_scale = 0.0
    bot.apply_gun("ak")
    await _sync(1)
    for dist in DISTS:
        for off in OFFSETS:
            dummy.global_position = Vector3(off, 0.0, -dist)
            _face(dummy)
            await _sync(1)
            var before := dummy.hits
            for _s in 20:
                bot._fire_clock = 0.0
                bot._reload_clock = 0.0
                bot._ammo = bot._weapon.mag_size
                bot.target = dummy
                bot._try_fire()
            rows.append({"kind": "selftest", "dist": dist, "off": off, "shots": 20,
                "hits": dummy.hits - before})
    game.free()
    await _sync(1)


## 4) 逐发命中率（真实弹道 + 真实判定框）
func _probe_hit_rate() -> void:
    for style in [Style.MOBILE, Style.CLASSIC]:
        for tier in TIERS:
            game = _make_game(tier, style)
            bot = _make_bot(game, FiringBot, 1, 0)
            dummy = _make_dummy(game, false)
            await _sync(4)
            for gun in ["ak"]:
                bot.apply_gun(gun)
                await _sync(1)
                for speed in [0.0, 1.7, 4.7]:
                    bot.probe_speed = speed
                    for dist in DISTS:
                        for off in OFFSETS:
                            dummy.global_position = Vector3(off, 0.0, -dist)
                            _face(dummy)
                            await _sync(1)
                            var before := dummy.hits
                            var before_head := dummy.head
                            var before_limb := dummy.limbs
                            for s in SHOTS:
                                bot._fire_clock = 0.0
                                bot._reload_clock = 0.0
                                bot._ammo = bot._weapon.mag_size
                                bot.target = dummy
                                bot._try_fire()
                                if s % 25 == 24:
                                    _new_fx()
                            var fired := dummy.hits + 0
                            rows.append({"kind": "rate", "style": style, "tier": tier, "gun": gun,
                                "speed": speed, "dist": dist, "off": off, "deg": bot._shot_spread(),
                                "shots": SHOTS, "hit_events": dummy.hits - before,
                                "head": dummy.head - before_head, "limb": dummy.limbs - before_limb,
                                "dmg": dummy.damage_taken, "blocked": 0})
            game.free()
            await _sync(1)


## 5) 完整 AI 的击杀速度（索敌→反应→点射→换弹）：单个 bot 对静止/横移靶
func _probe_live() -> void:
    for style in [Style.MOBILE, Style.CLASSIC]:
        for tier in TIERS:
            for motion in ["stand", "strafe"]:
                for trial in 5:
                    game = _make_game(tier, style, 20261208 + trial * 977)
                    bot = _make_bot(game, LiveBot, 1, 0)
                    dummy = _make_dummy(game, true)
                    dummy.global_position = Vector3(0.0, 0.0, -12.0)
                    await _sync(4)
                    var t := 0.0
                    var kill_t := -1.0
                    var first_shot_t := -1.0
                    var shots0 := 0
                    for frame in LIVE_FRAMES:
                        if motion == "strafe":
                            dummy.position.x = 3.0 * sin(t * 1.67)
                        await get_tree().physics_frame
                        t += 1.0 / 60.0
                        if first_shot_t < 0.0 and bot.shots_fired > shots0:
                            first_shot_t = t
                        if dummy.is_dead:
                            kill_t = t
                            break
                    rows.append({"kind": "live", "style": style, "tier": tier, "motion": motion,
                        "trial": trial, "window": t, "kill_t": kill_t, "first_shot_t": first_shot_t,
                        "shots": bot.shots_fired, "hits": dummy.hits, "dmg": dummy.damage_taken,
                        "rate": float(dummy.hits) / maxf(1.0, float(bot.shots_fired))})
                    game.free()
                    await _sync(1)


## 6) 三人包夹（贴近 5v5 的真实烈度）：三个 bot 同一靶，量总击杀时间
func _probe_squad() -> void:
    for tier in TIERS:
        for trial in 5:
            game = _make_game(tier, Style.MOBILE, 77000 + trial * 131)
            var bots: Array[Node3D] = []
            for i in [1, 3, 4]:
                var b := _make_bot(game, LiveBot, i, 0)
                b.global_position = Vector3(cos(PI * 0.4 * i - 0.6) * 12.0, 0.0,
                    sin(PI * 0.4 * i - 0.6) * 12.0 - 2.0)
                b.look_at(Vector3(0.0, b.global_position.y, 0.0), Vector3.UP)
                b._last_position = b.global_position
                b._stuck_clock = 0.0
                bots.append(b)
            dummy = _make_dummy(game, true)
            await _sync(4)
            var t := 0.0
            var kill_t := -1.0
            for frame in LIVE_FRAMES:
                await get_tree().physics_frame
                t += 1.0 / 60.0
                if dummy.is_dead:
                    kill_t = t
                    break
            var shots := 0
            var hits := 0
            for b in bots:
                shots += b.shots_fired
            hits = dummy.hits
            rows.append({"kind": "squad", "tier": tier, "trial": trial, "window": t,
                "kill_t": kill_t, "shots": shots, "hits": hits, "dmg": dummy.damage_taken,
                "rate": float(hits) / maxf(1.0, float(shots))})
            game.free()
            await _sync(1)


func _report() -> void:
    for r in rows:
        print("[BOT-ACC] ", JSON.stringify(r))
    print("[BOT-ACC-DONE] rows=%d rate_rows=%d live_rows=%d squad_rows=%d" % [rows.size(),
        rows.filter(func(r: Dictionary) -> bool: return r.kind == "rate").size(),
        rows.filter(func(r: Dictionary) -> bool: return r.kind == "live").size(),
        rows.filter(func(r: Dictionary) -> bool: return r.kind == "squad").size()])
