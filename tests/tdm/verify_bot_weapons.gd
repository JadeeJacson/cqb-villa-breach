extends Node3D
## Real physics rays + production bot firing, match damage and mode scoring.
## Only map/actor presentation is a fixture; no mocked ray results or damage rules.
const Bot = preload("res://scripts/tdm/team_bot.gd")
const Rules = preload("res://scripts/tdm/mode_rules.gd")
const Style = preload("res://scripts/tdm/combat_style.gd")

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

class StationaryBot:
    extends "res://scripts/tdm/team_bot.gd"
    func _physics_process(_delta: float) -> void:
        pass

class Recipient:
    extends Node3D
    var match_controller: Node
    var team_id := 1
    var slot_id := 2
    var hp := 1000.0
    var is_dead := false
    var spawn_protection := 0.0
    var hits: Array[Dictionary] = []
    var deaths := 0
    func receive_weapon_hit(amount: float, head: bool, from_pos: Vector3,
            attacker: Node3D, part: String = "", impact: Dictionary = {}) -> Dictionary:
        var receipt: Dictionary = match_controller.damage_actor(self, amount, attacker, head, from_pos, part, impact)
        hits.append({"amount": amount, "head": head, "part": part, "impact": impact.duplicate(),
            "receipt": receipt})
        return receipt
    func on_hit(_from: Vector3) -> void:
        pass
    func on_eliminated(_from: Vector3, _part: String, _head: bool) -> void:
        is_dead = true
        deaths += 1
        # Keep the collider: subsequent pellets must be rejected by the real match.

var checks := 0
var failed := 0
var game: MatchFixture
var shooter: Node3D
var victim: Recipient
var friend: Recipient
var target_area: Area3D
var blockers: Node3D

func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("[BOT-WEAPONS] FAIL ", label)

func _ready() -> void:
    _run.call_deferred()

func _sync() -> void:
    for frame in 3:
        await get_tree().physics_frame
    await get_tree().process_frame

func _area(actor: Node3D, part: String, at: Vector3, size: Vector3) -> Area3D:
    var area := Area3D.new()
    area.collision_layer = Hitboxes.LAYER
    area.collision_mask = 0
    area.monitoring = false
    area.set_meta("target", actor)
    area.set_meta("body_part", part)
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = size
    shape.shape = box
    area.add_child(shape)
    actor.add_child(area)
    area.position = at
    return area

func _recipient(slot: int, team: int) -> Recipient:
    var actor := Recipient.new()
    actor.slot_id = slot
    actor.team_id = team
    actor.match_controller = game
    # Flat hitboxes: a non-rig Node selects Hitboxes.point_at's fixed offsets.
    actor.set_meta("hitbox_rig", actor)
    actor.add_to_group("tdm_combatants")
    game.add_child(actor)
    game.roster[slot].actor = actor
    return actor

func _cover(key: String, at := Vector3(0, 1.55, -5), size := Vector3(8, 8, 0.2)) -> StaticBody3D:
    var body := StaticBody3D.new()
    body.collision_layer = 1
    body.collision_mask = 0
    if not key.is_empty():
        body.set_meta("pen_mat", key)
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = size
    shape.shape = box
    body.add_child(shape)
    blockers.add_child(body)
    body.position = at
    return body

func _reset(gun := "ak", spread_scale := 0.0) -> void:
    for child in blockers.get_children():
        child.free()
    for child in victim.get_children():
        child.free()
    target_area = _area(victim, "torso", Vector3(0, 1.16, 0), Vector3(8, 8, 0.2))
    victim.position = Vector3(0, 0.39, -10)
    friend.position = Vector3(20, 0.39, -5)
    for actor in [victim, friend]:
        actor.hp = 1000.0
        actor.is_dead = false
        actor.spawn_protection = 0.0
        actor.hits.clear()
        actor.deaths = 0
    game.config.style = Style.MOBILE
    game.rules.mode = "tdm"
    game.rules.levels.clear()
    game.scores.assign([0, 0])
    game.feed.clear()
    for row in game.roster:
        row.kills = 0
        row.deaths = 0
    shooter.apply_gun(gun)
    shooter.position = Vector3.ZERO
    shooter.rotation = Vector3.ZERO
    shooter.velocity = Vector3.ZERO
    shooter.target = victim
    shooter.spawn_protection = 2.0
    shooter._fire_clock = 0.0
    shooter._reload_clock = 0.0
    shooter._burst_left = 4
    shooter._spread_scale = spread_scale
    # 本夹具只验弹道/弹药/结算，不验档位量级：把档位附加项清零，否则「scale 是否生效」
    # 的判据会被锥下限和瞄点偏差混进来（档位的账在 tdm_feel 套件里钉）。
    shooter._spread_floor = 0.0
    shooter._aim_error_deg = 0.0
    shooter._aim_lag = 0.0
    shooter._rng.seed = 20261117
    shooter.shots_fired = 0

func _shoot() -> void:
    shooter._fire_clock = 0.0
    shooter._try_fire()

func _run() -> void:
    seed(20261117)
    Effects.level_root = self
    game = MatchFixture.new()
    game.config = {"style": Style.MOBILE, "weapon_lock": "shotgun", "ai_level": "veteran"}
    for slot in 4:
        game.roster.append({"slot": slot, "team": 1 if slot == 2 else 0, "actor": null,
            "kills": 0, "deaths": 0, "name": "fixture_%d" % slot, "respawn": 0.0})
    add_child(game)
    game.map = Arena.new()
    game.add_child(game.map)
    game.rules = Rules.new(game, "tdm")
    game.phase = "running"
    shooter = StationaryBot.new()
    shooter.match_controller = game
    shooter.slot_id = 1
    game.roster[1].actor = shooter
    game.add_child(shooter)
    shooter._nav.avoidance_enabled = false
    check(shooter._weapon.id == "m870", "shotgun-only room equips the production bot")
    victim = _recipient(2, 1)
    friend = _recipient(3, 0)
    _area(friend, "torso", Vector3(0, 1.16, 0), Vector3(0.5, 2, 0.2))
    blockers = Node3D.new()
    game.add_child(blockers)
    await _pellets_and_parts()
    await _cover_and_context()
    await _friendly_fire()
    await _props()
    await _scoring_and_swap()
    await _reload_and_style()
    game.free()
    await _sync()
    print("[BOT-WEAPONS] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(1 if failed else 0)

func _pellets_and_parts() -> void:
    for gun in ["ak", "m870", "m490"]:
        _reset(gun, 1.0)
        await _sync()
        var data: WeaponData = shooter._weapon
        _shoot()
        check(victim.hits.size() == data.pellets, gun + " real hit count equals pellet count")
        check(is_equal_approx(victim.hp, 1000.0 - data.damage * data.pellets), gun + " pellet damage sums")
        check(shooter._ammo == data.mag_size - 1 and shooter.shots_fired == 1, gun + " volley spends exactly one round")
        check(shooter.spawn_protection == 0.0, gun + " attack drops shooter protection")
        if data.pellets > 1 and victim.hits.size() > 1:
            var first: Vector3 = victim.hits[0].impact.direction
            check(victim.hits.any(func(hit: Dictionary) -> bool:
                return first.distance_to(hit.impact.direction) > 0.00001), gun + " pellets have distinct directions")
            var spread := maxf(1.8, data.spread_ads_deg)
            var inside := true
            for hit in victim.hits:
                inside = inside and Vector3.FORWARD.angle_to(hit.impact.direction) <= deg_to_rad(spread) + 0.00001
            check(inside, gun + " all pellets stay inside weapon cone")
            var previous := victim.hits.duplicate(true)
            _reset(gun, 1.0)
            # Global cosmetic RNG must not affect the next bot volley.
            seed(777)
            await _sync()
            _shoot()
            check(victim.hits.size() == previous.size(), gun + " repeat keeps pellet count")
            var same := victim.hits.size() == previous.size()
            for i in mini(victim.hits.size(), previous.size()):
                same = same and victim.hits[i].impact.direction.is_equal_approx(previous[i].impact.direction)
            check(same, gun + " seeded bot spread independent of global RNG")
    for part in ["head", "limb_leg", "torso"]:
        _reset()
        target_area.set_meta("body_part", part)
        await _sync()
        _shoot()
        var data: WeaponData = shooter._weapon
        var multiplier := data.headshot_mult if part == "head" else data.limb_mult if part.begins_with("limb") else 1.0
        check(is_equal_approx(victim.hp, 1000.0 - data.damage * multiplier), part + " damage multiplier")
        check(victim.hits.size() == 1 and victim.hits[0].head == (part == "head"), part + " head context")
    _reset()
    target_area.get_child(0).shape.size = Vector3(0.46, 0.62, 0.2)
    _area(victim, "limb_arm", Vector3(0, 1.16, 0.25), Vector3(0.3, 0.3, 0.1))
    await _sync()
    _shoot()
    check(victim.hits.size() == 1 and victim.hits[0].part == "torso", "same-owner torso immediately behind raised arm wins")

func _cover_and_context() -> void:
    for spec in [["concrete", "ak", false], ["", "ak", false], ["wood", "ak", true],
            ["wood_door", "ak", true], ["drywall", "ak", true], ["wood", "vk9", false],
            ["wood", "m870", false], ["glass", "m870", true], ["glass", "m490", false]]:
        _reset(spec[1])
        _cover(spec[0])
        await _sync()
        _shoot()
        var label := "%s through %s" % [spec[1], spec[0]]
        if spec[2]:
            var data: WeaponData = shooter._weapon
            check(victim.hits.size() == data.pellets, label + " reaches target")
            check(is_equal_approx(victim.hp, 1000.0 - data.damage * data.pellets * 0.5), label + " half damage")
            check(not victim.hits.is_empty() and victim.hits.all(func(h: Dictionary) -> bool:
                return h.impact.get("penetrated", false)), label + " carries penetration context")
        else:
            check(victim.hp == 1000.0 and victim.hits.is_empty(), label + " stops before target")
    _reset()
    _cover("").set_meta("thin_wall", true)
    await _sync()
    _shoot()
    check(is_equal_approx(victim.hp, 986.5), "legacy thin_wall follows drywall threshold")
    _reset()
    _cover("wood")
    _cover("wood", Vector3(0, 1.55, -7))
    await _sync()
    _shoot()
    check(victim.hits.is_empty(), "two cover layers exhaust player-equivalent two-segment budget")
    _reset()
    victim.position = Vector3(0, -9.61, -10)
    _cover("wood", Vector3(0, -3.45, -5), Vector3(8, 0.2, 8))
    await _sync()
    _shoot()
    check(victim.hits.is_empty(), "horizontal wood floor cannot be penetrated")
    _reset()
    victim.spawn_protection = 2.0
    _cover("wood")
    await _sync()
    _shoot()
    check(victim.hp == 1000.0 and game.scores[0] == 0, "spawn protection rejects penetrated hit")
    check(victim.hits.size() == 1 and not victim.hits[0].receipt.accepted, "protection rejection comes from match damage receipt")

func _friendly_fire() -> void:
    _reset("m870", 5.0)
    friend.position = Vector3(0, 0.39, -5)
    await _sync()
    var rng_state: int = shooter._rng.state
    _shoot()
    check(shooter._ammo == 6 and shooter.shots_fired == 0, "friendly on baseline prevents whole shot before spending ammo")
    check(shooter._rng.state == rng_state, "friendly veto does not sample random pellets")
    check(friend.hp == 1000.0 and victim.hp == 1000.0, "baseline friend and enemy unharmed")
    _reset("m870", 1.0)
    await _sync()
    _shoot()
    if victim.hits.size() < 2:
        check(false, "off-axis friendly fixture requires actual multi-pellet volley")
        return
    var direction: Vector3 = victim.hits[0].impact.direction
    var crossing: Vector3 = shooter.eye_position() + direction * (-5.0 / direction.z)
    _reset("m870", 1.0)
    friend.position = crossing - Vector3(0, 1.16, 0)
    var shape: BoxShape3D = friend.get_child(0).get_child(0).shape
    shape.size = Vector3(0.005, 0.005, 0.005)
    await _sync()
    _shoot()
    check(friend.hp == 1000.0, "stray pellet cannot hurt friendly")
    check(shooter._ammo == 5 and shooter.shots_fired == 1, "stray friendly pellet never cancels or refunds volley")
    check(victim.hits.size() > 0 and victim.hits.size() < 8, "friendly stops only intercepted pellets, others hit enemy")
    shape.size = Vector3(0.5, 2, 0.2)
    _reset()
    friend.position = Vector3(0, 0.39, -7)
    _cover("wood")
    await _sync()
    _shoot()
    check(friend.hp == 1000.0 and victim.hits.is_empty(), "friendly blocks penetrated bullet without damage")

func _props() -> void:
    _reset()
    var dropped := RigidBody3D.new()
    dropped.gravity_scale = 0.0
    dropped.collision_layer = 128
    dropped.collision_mask = 0
    dropped.set_meta("pickup_grip", Transform3D.IDENTITY)
    dropped.set_meta("pen_mat", "wood")
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(4, 4, 0.2)
    shape.shape = box
    dropped.add_child(shape)
    blockers.add_child(dropped)
    dropped.position = Vector3(0, 1.55, -5)
    await _sync()
    _shoot()
    await _sync()
    check(victim.hits.is_empty(), "layer-128 dropped gun blocks even with penetrable metadata")
    check(dropped.linear_velocity.z < -0.1, "dropped gun receives real bullet impulse")
    _reset()
    var prop := BreakableProp.new()
    prop.gravity_scale = 0.0
    prop.collision_layer = 128
    prop.collision_mask = 0
    prop.set_meta("breakable", true)
    prop.set_meta("pen_mat", "glass")
    prop._shape = CollisionShape3D.new()
    prop._shape.shape = box
    prop.add_child(prop._shape)
    blockers.add_child(prop)
    prop.position = Vector3(0, 1.55, -5)
    await _sync()
    _shoot()
    check(prop.broken and prop.hp < 0.0, "real breakable consumes bullet and shatters")
    check(victim.hits.is_empty(), "shattering prop stops that bullet before enemy")
    await _sync()
    _shoot()
    check(victim.hits.size() == 1, "next bullet passes only after broken collider removed")

func _scoring_and_swap() -> void:
    _reset("m870")
    victim.hp = 5.0
    await _sync()
    _shoot()
    check(victim.deaths == 1 and game.roster[2].deaths == 1, "multi-pellet fatal volley eliminates once")
    check(game.roster[1].kills == 1 and game.scores[0] == 1 and game.feed.size() == 1, "match credits one kill/score/feed for volley")
    check(victim.hits.size() == 8 and victim.hits.slice(1).all(func(h: Dictionary) -> bool:
        return not h.receipt.accepted), "later pellets rejected by match death guard")
    _reset("m870")
    victim.hp = 5.0
    _cover("glass")
    game.rules.mode = "gungame"
    game.rules.levels[1] = 3
    await _sync()
    _shoot()
    check(victim.hits.size() == 8 and victim.hits.all(func(h: Dictionary) -> bool:
        return is_equal_approx(h.amount, 6.5) and h.impact.get("penetrated", false)),
        "gun-game hot swap does not change remaining pellets or penetration")
    check(game.rules.levels[1] == 4 and shooter._weapon.id == "qbz", "real fatal ray advances bot exactly one gun")
    check(shooter._ammo == shooter._weapon.mag_size, "new gun retains full magazine after old volley")
    check(game.feed.size() == 1 and game.feed[0].pen, "penetrated fatal ray reaches match kill feed")

func _reload_and_style() -> void:
    for gun in ["ak", "m870", "m490", "p17", "vk9"]:
        _reset(gun)
        await _sync()
        shooter._ammo = 0
        _shoot()
        var duration: float = shooter._weapon.reload_time
        check(is_equal_approx(shooter._reload_clock, duration), gun + " uses actual reload_time")
        check(shooter._ammo == 0 and shooter.shots_fired == 0, gun + " reload start does not grant ammo")
        if not shooter.has_method("_tick_reload"):
            check(false, gun + " reload completion driver unavailable")
            continue
        shooter._tick_reload(duration - 0.01)
        _shoot()
        check(shooter._ammo == 0 and victim.hits.is_empty(), gun + " cannot fire or refill before reload finishes")
        shooter._tick_reload(0.02)
        check(shooter._ammo == shooter._weapon.mag_size and shooter._reload_clock == 0.0, gun + " reload commits one full magazine")
        _shoot()
        check(shooter._ammo == shooter._weapon.mag_size - 1, gun + " fires after reload")
        shooter._tick_reload(duration)
        check(shooter._ammo == shooter._weapon.mag_size - 1, gun + " completed reload never refills again")
    _reset("m870")
    shooter._ammo = 0
    _shoot()
    shooter.apply_gun("p17")
    check(shooter._reload_clock == 0.0 and shooter._ammo == 17, "hot swap cancels old gun reload")
    if not shooter.has_method("_movement_speed") or not shooter.has_method("_shot_spread"):
        check(false, "style runtime movement/spread helpers unavailable")
        return
    _reset()
    check(is_equal_approx(shooter._movement_speed(false), 3.4) and is_equal_approx(shooter._movement_speed(true), 1.7), "mobile AK decisions keep original speeds")
    shooter._spread_scale = 1.0
    check(is_equal_approx(shooter._shot_spread(), 1.8), "mobile AK retains original aim error")
    game.config.style = Style.CLASSIC
    for gun in ["ak", "vk9", "m870"]:
        shooter.apply_gun(gun)
        var speed := Style.movement_speed(String(shooter._weapon.model_kind), false)
        check(is_equal_approx(shooter._movement_speed(false), speed) and is_equal_approx(shooter._nav.max_speed, speed), gun + " classic walk speed reaches navigation")
        check(is_equal_approx(shooter._movement_speed(true), speed), gun + " classic has no separate sprint speed")
        shooter.velocity = Vector3(speed, 0, 0)
        check(is_equal_approx(shooter._shot_spread(), Style.classic_spread(shooter._weapon, speed, not shooter.is_on_floor())), gun + " classic weapon spread uses live movement")
        var baseline: float = shooter._shot_spread()
        shooter._spread_scale = 1.55
        check(is_equal_approx(shooter._shot_spread(), baseline * 1.55), gun + " difficulty still scales classic spread")
        shooter._spread_scale = 1.0
