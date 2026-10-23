extends Node3D
const Cue = preload("res://scripts/characters/ragdoll/production_death_audio.gd")
var checks := 0
var failures := 0
func expect(ok: bool, label: String) -> void:
    checks += 1
    if not ok: failures += 1; push_error("FAIL " + label)
func _ready() -> void: run.call_deferred()
func run() -> void:
    seed(70019); var expected_rng := randf(); seed(70019)
    for part in ["pelvis", "chest", "head", "forearm_L", "forearm_R", "shin_L", "shin_R", "weapon"]:
        var low: Dictionary = Cue.choose(part, .8, Vector3(2, 3.6, -4))
        var high: Dictionary = Cue.choose(part, 100, Vector3(2, 3.6, -4))
        expect(not low.is_empty() and not high.is_empty(), "supported contact part")
        expect(high.speed <= 12 and high.volume_db <= -10 and low.volume_db >= -26, "cue energy and volume bounded")
        expect(high.position == Vector3(2, 3.6, -4), "world/floor position preserved")
        expect(AudioManager._bank.has(high.key), "existing production audio key")
    for bad in [-1.0, .79, NAN, INF]: expect(Cue.choose("pelvis", bad, Vector3.ZERO).is_empty(), "invalid/quiet speed rejected")
    expect(Cue.choose("unknown", 2, Vector3.ZERO).is_empty(), "unknown part rejected")
    expect(Cue.choose("pelvis", 2, Vector3.INF).is_empty(), "nonfinite point rejected")
    expect(is_equal_approx(randf(), expected_rng), "cue planning does not consume gameplay RNG")
    var policy := Cue.new(); add_child(policy)
    expect(policy.observe("pelvis", 2, Vector3.ZERO), "first contact emits")
    expect(not policy.observe("chest", 2, Vector3.ZERO), "same-frame different parts globally throttled")
    policy.age = .2
    expect(not policy.observe("pelvis", 2, Vector3.ZERO), "same part cooldown retained")
    for i in 20:
        policy.age += .4; policy.observe("pelvis", 2, Vector3.ZERO)
    expect(policy.events.size() == Cue.MAX_EVENTS, "per-corpse sound budget is hard bounded")
    policy.free()
    # Actual production Enemy death, world solver contacts and AudioManager.
    for height in [0.0, 3.6]:
        var world := Node3D.new(); add_child(world); Effects.level_root = world
        var floor_body := StaticBody3D.new(); floor_body.collision_layer = 1
        var cs := CollisionShape3D.new(); var shape := BoxShape3D.new(); shape.size = Vector3(10, .2, 10)
        cs.shape = shape; floor_body.add_child(cs); world.add_child(floor_body); floor_body.position.y = height - .1
        await get_tree().physics_frame
        var enemy := Enemy.new(); world.add_child(enemy); enemy.position.y = height
        enemy.set_physics_process(false); enemy.set_process(false)
        for i in 4: enemy._rig.update(1.0/60, 0)
        enemy._die(false)
        var audio: Node = enemy._rig.get("death_audio")
        expect(is_instance_valid(audio), "production presenter automatically wires contact observer")
        if is_instance_valid(audio):
            expect(audio.get_parent() == enemy._rig.death_aftermath, "observer belongs to registry-owned aftermath")
            expect(audio.weapon == enemy._rig.death_presenter.dropped_weapon, "observes same released physical rifle")
            expect(audio.bind(enemy._rig.death_ragdoll) == "already_bound", "duplicate bind rejected")
        for i in 320: await get_tree().physics_frame
        if is_instance_valid(audio):
            expect(audio.events.size() > 0 and audio.events.size() <= Cue.MAX_EVENTS, "real solver contacts produce bounded cues")
            var floor_ok := true
            for event in audio.events: floor_ok = floor_ok and absf(event.position.y - height) < .025
            expect(floor_ok, "contact audio stays on correct floor")
            var weak: WeakRef = weakref(audio)
            enemy._rig.death_registry.retire(enemy._rig.death_registry_id)
            for i in 2: await get_tree().physics_frame
            expect(not is_instance_valid(weak.get_ref()), "registry retirement frees audio observer")
        world.free()
        await get_tree().physics_frame
    print("PRODUCTION_DEATH_AUDIO_DONE checks=%d failures=%d" % [checks, failures])
    AudioManager.request_quit(failures)
