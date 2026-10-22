extends Node3D
## Real Enemy/GameplayRig/presenter/CPU prop/audio/registry path, not a raw body lab.
## Headless sandbox measurements are observations, never a target-GPU FPS gate.
var checks := 0
var failures := 0
var reports: Array[Dictionary] = []
func expect(ok: bool, label: String) -> void:
    checks += 1
    if not ok: failures += 1; push_error("FAIL " + label)
func _ready() -> void: run.call_deferred()
func distribution(values: Array[float]) -> Dictionary:
    if values.is_empty(): return {}
    var sorted := values.duplicate(); sorted.sort()
    return {"samples": sorted.size(), "p50_ms": sorted[int((sorted.size()-1)*.5)], "p95_ms": sorted[int((sorted.size()-1)*.95)], "max_ms": sorted[-1]}
func run() -> void:
    for count in [8, 16, 24]:
        var world := Node3D.new(); add_child(world); Effects.level_root = world
        var floor_body := StaticBody3D.new(); floor_body.collision_layer = 1
        var cs := CollisionShape3D.new(); var shape := BoxShape3D.new(); shape.size = Vector3(40,.2,40)
        cs.shape = shape; floor_body.add_child(cs); world.add_child(floor_body); floor_body.position.y = -.1
        var actors: Array[Enemy] = []
        for i in count:
            var enemy := Enemy.new(); world.add_child(enemy)
            enemy.position = Vector3((i%6-2.5)*2.2,0,(i/6)*2.5)
            enemy.set_process(false); enemy.set_physics_process(false)
            for warm in 4: enemy._rig.update(1.0/60,0)
            actors.append(enemy)
            await get_tree().physics_frame
        var handoffs: Array[float] = []
        var owned: Array[WeakRef] = []
        var peak_active := 0; var peak_kits := 0
        var nodes_before := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
        var memory_before := int(Performance.get_monitor(Performance.MEMORY_STATIC))
        var registry: Node
        var death_batch_begin := Time.get_ticks_usec()
        # Intentionally same physics tick; no stagger to hide activation spikes.
        for enemy in actors:
            var begin := Time.get_ticks_usec(); enemy._die(false)
            handoffs.append((Time.get_ticks_usec()-begin)/1000.0)
            registry = enemy._rig.death_registry
            for node in [enemy._rig.actor,enemy._rig.death_aftermath,enemy._rig.death_audio,enemy._rig.death_presenter.dropped_weapon]:
                if is_instance_valid(node): owned.append(weakref(node))
            var snap: Dictionary = registry.snapshot()
            peak_active = maxi(peak_active,int(snap.active)); peak_kits = maxi(peak_kits,int(snap.corpses))
            var prior: int = registry.entries.size()
            enemy._die(false)
            expect(registry.entries.size() == prior, "same-frame duplicate does not adopt twice")
        var death_batch_ms := (Time.get_ticks_usec()-death_batch_begin)/1000.0
        expect(peak_active <= 12 and peak_kits <= 12, "production active/corpse hard caps held")
        expect(registry.lifetime_seconds == 120.0 and registry.budget.limit == 6, "default production lifecycle policy unchanged")
        var physics: Array[float] = []; var wall: Array[float] = []
        var previous := Time.get_ticks_usec(); var audio_bounded := true; var finite := true
        var peak_memory := memory_before; var peak_nodes := nodes_before
        for frame in 600:
            await get_tree().physics_frame
            var now := Time.get_ticks_usec(); wall.append((now-previous)/1000.0); previous = now
            physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0)
            peak_memory = maxi(peak_memory,int(Performance.get_monitor(Performance.MEMORY_STATIC)))
            peak_nodes = maxi(peak_nodes,int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
            var snap: Dictionary = registry.snapshot()
            peak_active = maxi(peak_active,int(snap.active)); peak_kits = maxi(peak_kits,int(snap.corpses))
            for enemy in actors:
                if is_instance_valid(enemy._rig.death_audio):
                    audio_bounded = audio_bounded and enemy._rig.death_audio.events.size() <= 12
                if is_instance_valid(enemy._rig.death_ragdoll) and enemy._rig.death_ragdoll.state == "simulating":
                    for body: PhysicalBone3D in enemy._rig.death_ragdoll.bodies.values():
                        finite = finite and body.global_transform.is_finite() and body.linear_velocity.is_finite()
        expect(finite and audio_bounded, "production motion finite and observer budget bounded")
        expect(peak_active <= 12 and peak_kits <= 12, "caps remain bounded through simulation")
        registry.clear_all()
        for i in 3: await get_tree().physics_frame
        var remaining := 0
        for ref in owned:
            if is_instance_valid(ref.get_ref()): remaining += 1
        expect(remaining == 0 and registry.entries.is_empty(), "all skin/gun/aftermath/audio weak references retired")
        var report := {"requested": count,"same_tick_handoff_total_ms":death_batch_ms,"handoff":distribution(handoffs),"physics_engine_monitor":distribution(physics),"wall_interval_including_scheduling":distribution(wall),"peak_active":peak_active,"peak_kits":peak_kits,"memory_before":memory_before,"memory_peak":peak_memory,"nodes_before":nodes_before,"nodes_peak":peak_nodes,"remaining_owned":remaining,"default_ttl_seconds":120,"profile":"Linux headless sandbox; no rendering, not Windows/4060 certification"}
        world.free(); Effects.level_root = null
        for i in 30: await get_tree().physics_frame
        report["memory_after_world_free"] = int(Performance.get_monitor(Performance.MEMORY_STATIC))
        report["nodes_after_world_free"] = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
        reports.append(report); print("PRODUCTION_STRESS_CASE ",JSON.stringify(report))
    var out := OS.get_environment("PRODUCTION_STRESS_OUT")
    if not out.is_empty():
        var file := FileAccess.open(out,FileAccess.WRITE); file.store_string(JSON.stringify(reports,"  "))
    print("PRODUCTION_DEATH_STRESS_DONE checks=%d failures=%d" % [checks,failures])
    AudioManager.request_quit(failures)
