extends Node3D
## Run with --fixed-fps 60 in a disposable user profile. No scores written.
## Frame intervals include scheduling. Rig phases are CPU elapsed time and may overlap.
const Runtime = preload("res://scripts/world/mall_reset/mall_reset_runtime.gd")
const Meter = preload("res://scripts/characters/locomotion/character_perf.gd")
const FRAMES := 90
const SEED_VALUE := 90123
var runtime := Runtime.new()
var viewport_rid := RID()
var rendered := DisplayServer.get_name()!="headless"

func _ready() -> void:
    run.call_deferred()

func run() -> void:
    seed(SEED_VALUE)
    GameState.difficulty = 0
    GameState.with_buddy = false
    GameState.pending_seed = SEED_VALUE
    GameState.level_variant = 1
    GameState.daily_mode = false
    runtime.spawn_actors = false
    runtime.prepare_roster = true
    add_child(runtime)
    await runtime.built
    if not runtime.nav_ready:
        push_error(runtime.failure)
        AudioManager.request_quit(1)
        return
    if rendered:
        # A real camera is needed before the player spawns. start_action frees it.
        runtime.menu_camera = Camera3D.new()
        runtime.add_child(runtime.menu_camera)
        runtime.menu_camera.position = runtime.anchor("mall.a.entry")+Vector3.UP*1.65
        runtime.menu_camera.current = true
        viewport_rid = get_viewport().get_viewport_rid()
        RenderingServer.viewport_set_measure_render_time(viewport_rid,true)
    await window("empty")
    Meter.reset()
    Meter.enabled = true
    var start := Time.get_ticks_usec()
    runtime.start_action(true)
    runtime.persist_records = false
    print("MALL_SPAWN_US ",Time.get_ticks_usec()-start)
    Meter.enabled = false
    print("MALL_SPAWN_PARTS ",JSON.stringify(Meter.snapshot()))
    if runtime.enemies.size()!=12 or runtime.player==null:
        push_error("expected standard roster")
        AudioManager.request_quit(1)
        return
    runtime.player.hp = 100000.0
    await window("roster")
    # Use the production combat state and a controlled near miss, with normal AI updates.
    runtime.player.position = Vector3(-18,8.48,-17.25)
    for enemy in runtime.enemies:
        enemy.add_suppression(.55,runtime.player.global_position)
    await window("alert")
    Meter.reset()
    Meter.enabled = true
    start = Time.get_ticks_usec()
    for i in 8: runtime.enemies[i]._die(false)
    print("MALL_HANDOFF_US ",Time.get_ticks_usec()-start)
    Meter.enabled = false
    print("MALL_HANDOFF_PARTS ",JSON.stringify(Meter.snapshot()))
    await window("eight_down")
    if rendered: RenderingServer.viewport_set_measure_render_time(viewport_rid,false)
    print("MALL_PHASES_DONE")
    AudioManager.request_quit(0)

func window(label: String) -> void:
    Meter.reset()
    Meter.enabled = true
    var samples := PackedInt64Array()
    var gpu := PackedFloat64Array()
    var cpu := PackedFloat64Array()
    var last := Time.get_ticks_usec()
    for i in FRAMES:
        await get_tree().physics_frame
        var now := Time.get_ticks_usec()
        samples.append(now-last)
        last = now
        if rendered and i>=10:
            var gpu_ms := RenderingServer.viewport_get_measured_render_time_gpu(viewport_rid)
            var cpu_ms := RenderingServer.viewport_get_measured_render_time_cpu(viewport_rid)
            if gpu_ms>0.0: gpu.append(gpu_ms)
            if cpu_ms>0.0: cpu.append(cpu_ms)
    Meter.enabled = false
    samples.sort()
    print("MALL_WINDOW ",JSON.stringify({"phase":label,"frames":FRAMES,"p50_us":samples[44],
        "p95_us":samples[85],"max_us":samples[-1],"rig":Meter.snapshot(),
        "viewport_cpu":render_times(cpu),"viewport_gpu":render_times(gpu)}))

func render_times(samples: PackedFloat64Array) -> Dictionary:
    if samples.is_empty(): return {"samples":0}
    samples.sort()
    var n := samples.size()
    return {"samples":n,"p50_ms":samples[ceili(n*.5)-1],"p95_ms":samples[ceili(n*.95)-1]}
