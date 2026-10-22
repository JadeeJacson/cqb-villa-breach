extends Node3D
## Real production hitscan/areas/damage/ROE/physics, not direct take_damage.
## 500 HP fixture permits eight nonlethal pistol hits; weapon damage is unmodified.
## Input, ammunition and recoil are outside this deterministic ray-level test.
var checks := 0
var failures := 0
var roe_count := 0
func expect(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        push_error("FAIL " + label)
func _ready() -> void:
    EventBus.roe_violated.connect(func(_enemy): roe_count += 1)
    call_deferred("run")
func frames(n: int) -> void:
    for i in n: await get_tree().physics_frame
func run() -> void:
    var world := Node3D.new(); add_child(world); Effects.level_root = world
    var player := Player.new(); world.add_child(player)
    player.position = Vector3(-20, 0, 0)
    player.process_mode = Node.PROCESS_MODE_DISABLED
    var weapon := Weapon.new(); weapon._player = player; weapon.data = WeaponData.make_pistol()
    world.add_child(weapon)
    for scenario in 3:
        var height := 3.6 if scenario == 1 else 0.0
        var origin := Vector3(scenario * 7.0, height, 0)
        var floor_body := StaticBody3D.new(); floor_body.collision_layer = 1
        var collision := CollisionShape3D.new(); var box := BoxShape3D.new()
        box.size = Vector3(6, .2, 6); collision.shape = box
        floor_body.position = origin - Vector3(0, .1, 0); floor_body.add_child(collision); world.add_child(floor_body)
        var enemy := Enemy.new(); world.add_child(enemy); enemy.hp = 500.0; enemy._hp_max = 500.0
        enemy.position = origin; enemy._grace = 1000; enemy._rebel_cd = 1000
        enemy._player = player; enemy._surrender()
        await frames(90)
        if scenario == 2:
            enemy.arrest(); await frames(60)
        var base_y := enemy.position.y
        var expected_state := Enemy.State.ARRESTED if scenario == 2 else Enemy.State.SURRENDER
        var before_roe := roe_count
        for shot in 8:
            var areas: Array = enemy.get_meta("hitboxes", [])
            var chest: Area3D = null
            for area in areas:
                if area.get_meta("body_part", "") == Hitboxes.TORSO:
                    chest = area; break
            expect(chest != null, "scenario %d torso hitbox exists" % scenario)
            if chest == null: break
            var from := chest.global_position + Vector3(0, 0, 2)
            var old_hp := enemy.hp
            expect(weapon._fire_bullet(from, Vector3.FORWARD, from), "actual ray hits scenario %d shot %d" % [scenario, shot])
            expect(enemy.hp < old_hp, "production damage applies")
            expect(enemy._stun_timer > 0.0, "real damage starts hit stun")
            await frames(16)
            expect(absf(enemy.position.y - base_y) < .002, "no per-shot sinking at height %.1f scenario %d shot %d" % [height, scenario, shot])
            expect(enemy.state == expected_state, "protected state survives nonlethal hit")
            expect(enemy.velocity.is_zero_approx(), "no accumulated gravity velocity")
        expect(roe_count == before_roe + 8, "each protected hit retains ROE event")
        # Normal pistol rays continue through the same live hitboxes to lethal.
        for shot in 20:
            if enemy.is_dead: break
            var center := enemy._rig.point_of("Chest") + Vector3(0, .12, 0)
            var from := center + Vector3(0, 0, 2)
            weapon._fire_bullet(from, Vector3.FORWARD, from)
            await frames(2)
        expect(enemy.is_dead, "real pistol rays can still kill protected enemy")
        expect(is_instance_valid(enemy._rig.death_presenter) and enemy._rig.death_presenter.started, "lethal ray enters production ragdoll")
        expect(absf(enemy.position.y - base_y) < .002, "lethal handoff does not sink actor root")
        print("SURRENDER_HITSCAN_CASE scenario=%d height=%.1f root_y=%.6f hp=%.2f" % [scenario, height, enemy.position.y, enemy.hp])
        enemy.queue_free(); floor_body.queue_free(); await frames(2)
    print("SURRENDER_HITSCAN_DONE checks=%d failures=%d" % [checks, failures])
    world.free(); AudioManager.request_quit(failures)
