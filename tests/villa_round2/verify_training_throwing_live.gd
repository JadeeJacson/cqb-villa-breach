extends "res://tests/villa_round2/verify_training_tactics_live.gd"
## Real input -> WeaponManager -> Throwable -> physics fuse -> effects -> lesson.
## No direct _throw/_detonate calls, inventory/health writes or fake EventBus blasts.
func _until_step(scene: Node,expected: int,limit: int) -> bool:
    for i in limit:
        if scene.throwing_lesson.step == expected: return true
        await _frames(1)
    return scene.throwing_lesson.step == expected

func _run() -> void:
    var career: Dictionary = GameState.career.duplicate(true)
    var records: Array = GameState.records.duplicate(true)
    check(get_tree().change_scene_to_file("res://scenes/flow/training.tscn") == OK,"load production training")
    var scene := await _training()
    check(scene != null,"real training ready")
    if scene == null:AudioManager.request_quit(1);return
    var manager: WeaponManager = scene.player.weapon_mgr
    var initial_flash: int = manager.flash_count
    var initial_frag: int = manager.frag_count
    scene._tactical_menu()
    check(scene.actions.get_child_count() == 5 and get_tree().paused,"reachable tactics choice modal includes independent buddy entry")
    scene.start_throwing()
    await _frames(5)
    check(scene.throwing_active and scene.throwing_lesson.step == 0,"idle does not complete throw")
    check(scene.prompt.text.contains(GameState.bound_key_text("throw_flash")),"instruction uses actual mapped flash key")
    # Negative observer injection only; not a claim of a naturally thrown grenade.
    var foreign := Throwable.new();foreign.kind="flash";foreign.instigator=scene.target
    check(not scene.throwing_lesson.released(foreign,scene.player) and scene.throwing_lesson.step == 0,"non-player projectile cannot complete release lesson")
    foreign.free()
    # Initial production draw action rejects throws while the rifle is busy.
    # Wait for its real animation; never write its state to make this pass.
    await _frames(90)
    await _tap("throw_frag")
    await _frames(190)
    check(manager.frag_count == initial_frag-1,"wrong-order real grenade still consumes real inventory")
    check(scene.throwing_lesson.step == 0,"wrong grenade/detonation cannot skip flash lesson")
    check(not scene.player.is_dead,"normal forward throw does not require invulnerability")
    await _tap("throw_flash")
    check(scene.throwing_lesson.step == 0,"input/prepare alone is not release completion")
    check(await _until_step(scene,1,70),"production flash release advances first lesson")
    var item: Throwable = scene.throwing_lesson.projectile
    check(is_instance_valid(item) and item.instigator == scene.player and item.kind == "flash","tracked projectile is real player-owned Throwable")
    check(item.get_script().resource_path == "res://scripts/weapons/throwable.gd","no fixture projectile")
    check(manager.flash_count == initial_flash-1,"inventory decremented exactly once at real release")
    check(not scene.hud._feed_lines.is_empty() and String(scene.hud._feed_lines[-1].text) == "闪光弹 · 已出手","real release replaces stale pin-pull feedback")
    var stray := Throwable.new();stray.kind="flash";stray.instigator=scene.player
    check(not scene.throwing_lesson.detonated(stray) and scene.throwing_lesson.step == 1,"untracked projectile cannot complete detonation lesson")
    stray.free()
    var fuse: float = item._fuse
    var event := InputEventAction.new();event.action="ui_cancel";event.pressed=true
    scene._unhandled_input(event)
    await _frames(100)
    check(get_tree().paused and scene.throwing_lesson.step == 1,"pause cannot advance detonation lesson")
    check(is_instance_valid(item) and is_equal_approx(item._fuse,fuse),"pause freezes actual physical fuse")
    scene.resume_practice()
    check(await _until_step(scene,2,160),"only tracked physical flash detonation completes wait")
    await _frames(3)
    check(not is_instance_valid(item),"detonated flash freed normally")
    check(scene.prompt.text.contains(GameState.bound_key_text("throw_frag")),"frag instruction uses actual mapped key")
    await _tap("throw_frag")
    check(await _until_step(scene,3,70),"real frag release advances next lesson")
    check(manager.frag_count == initial_frag-2,"second real frag consumes inventory without refill")
    check(await _until_step(scene,4,200),"real frag fuse completes final lesson")
    await _frames(4)
    check(scene.throwing_lesson.done() and not scene.throwing_active and scene.stage == scene.Stage.INTRO and get_tree().paused,"completion opens safe modal only after real detonation")
    check(scene.text.text.contains("真实引信") and scene.actions.get_child_count() == 4,"honest completion text and bounded actions")
    check(GameState.career == career and GameState.records == records,"throw practice awards no career or records")
    scene.start_throwing()
    check(manager.flash_count == initial_flash-1 and manager.frag_count == initial_frag-2,"restart lesson does not silently refill grenades")
    scene.briefing()
    check(get_tree().paused and scene.stage == scene.Stage.BRIEFING,"can skip into real selected mission preparation")
    check(GameState.career == career and GameState.records == records,"skip does not forge mission completion")
    get_tree().paused=false
    scene.queue_free()
    await _frames(4)
    check(get_tree().get_nodes_in_group("player").is_empty(),"training teardown removes actual Player")
    print("[TRAINING-THROWING-LIVE-DONE] checks=%d failures=%d" % [checks,failures])
    AudioManager.request_quit(0 if failures == 0 else 1)
