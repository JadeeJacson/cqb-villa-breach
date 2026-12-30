extends Node3D
## P4-1 F2 躲雷的接缝测试：真实 Enemy / Throwable / Ai.step_flee，无 mock。
## 验三件事：察觉（近身活破片雷 → 置撤离状态、方向背离爆点）、不误报
## （闪光弹与远处破片雷不触发、同雷不重复触发）、撤离步进真能走出距离并封顶。
const Ai = preload("res://scripts/ai/ai_common.gd")

var checks := 0
var failures := 0
var enemy: Enemy
var _flee_frames := 0
var _flee_done := false
var _step_phase := false
var _walker: CharacterBody3D
var _flee_origin := Vector3.ZERO


func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        print("[FAIL] ", label)


func sync() -> void:
    await get_tree().physics_frame
    await get_tree().physics_frame


func _ready() -> void:
    Effects.level_root = self
    var floor_body := StaticBody3D.new()
    floor_body.collision_layer = 1
    var fshape := CollisionShape3D.new()
    var fbox := BoxShape3D.new()
    fbox.size = Vector3(60, 1, 60)
    fshape.shape = fbox
    floor_body.add_child(fshape)
    add_child(floor_body)
    floor_body.global_position = Vector3(0, -0.5, 0)

    enemy = Enemy.new()
    add_child(enemy)
    enemy.global_position = Vector3(0, 0.05, 0)
    enemy.process_mode = Node.PROCESS_MODE_DISABLED
    await sync()

    # --- 察觉：2m 处的活破片雷（冻结本体防它自己滚走/起爆，口径同 production_effects）---
    var frag := Throwable.new()
    frag.setup("frag")
    add_child(frag)
    frag.freeze = true
    frag.global_position = Vector3(2, 0.1, 0)
    await sync()
    check(frag.is_live() and frag.time_left() > 2.0, "活雷就位（is_live/引信读数）")
    enemy._tick_frag_flee(0.2)
    check(enemy._frag_flee_left > 0.0, "近身活破片雷触发撤离")
    var away := (enemy.global_position - frag.global_position)
    away.y = 0.0
    check(enemy._frag_flee_dir.dot(away.normalized()) > 0.9, "撤离方向背离爆点")

    # --- 同一颗雷不重复触发 ---
    enemy._frag_flee_left = 0.0
    enemy._flee_scan = 0.0
    enemy._tick_frag_flee(0.2)
    check(enemy._frag_flee_left == 0.0, "同一颗雷只触发一次")
    frag.queue_free()
    await sync()

    # --- 不误报：闪光弹不触发 ---
    var flash := Throwable.new()
    flash.setup("flash")
    add_child(flash)
    flash.freeze = true
    flash.global_position = Vector3(2, 0.1, 0)
    await sync()
    enemy._flee_scan = 0.0
    enemy._tick_frag_flee(0.2)
    check(enemy._frag_flee_left == 0.0, "闪光弹不触发躲雷")
    flash.queue_free()
    await sync()

    # --- 不误报：12m 外的破片雷不触发 ---
    var far := Throwable.new()
    far.setup("frag")
    add_child(far)
    far.freeze = true
    far.global_position = Vector3(12, 0.1, 0)
    await sync()
    enemy._flee_scan = 0.0
    enemy._tick_frag_flee(0.2)
    check(enemy._frag_flee_left == 0.0, "感知半径外的破片雷不触发")
    far.queue_free()
    await sync()

    # --- 撤离步进：Ai.step_flee 是通用 CharacterBody3D 原语（_tick_combat 里
    # 以敌人本体调用）；这里用带碰撞的通用身体在真实物理帧里验它走满并封顶。
    # （裸 Enemy 的 process 被关掉后物理体不积分，测原语必须用活体，口径如上。）---
    _walker = CharacterBody3D.new()
    var wshape := CollisionShape3D.new()
    var wcapsule := CapsuleShape3D.new()
    wcapsule.radius = 0.35
    wcapsule.height = 1.7
    wshape.shape = wcapsule
    _walker.add_child(wshape)
    add_child(_walker)
    _walker.global_position = Vector3(0, 0.9, 0)
    _flee_origin = _walker.global_position
    _flee_frames = 0
    _flee_done = false
    _step_phase = true
    await _wait_flee()
    var walked := (_walker.global_position - _flee_origin)
    walked.y = 0.0
    check(walked.length() > 3.5, "撤离步进走出 >3.5m（实走 %.2fm）" % walked.length())
    check(walked.length() <= Enemy.FRAG_FLEE_DIST + 0.35, "撤离距离封顶不超 FRAG_FLEE_DIST")
    check(walked.normalized().dot(Vector3(-1, 0, 0)) > 0.9, "撤离沿既定方向")
    _walker.queue_free()

    Effects.level_root = null
    print("[TACTICAL-E-FLEE-DONE] checks=%d failures=%d" % [checks, failures])
    enemy.queue_free()
    await get_tree().process_frame
    await get_tree().process_frame
    await AudioManager.request_quit(1 if failures else 0)


func _wait_flee() -> void:
    while not _flee_done and _flee_frames < 240:
        await get_tree().physics_frame


func _physics_process(delta: float) -> void:
    if not _step_phase or _flee_done or _walker == null or not is_instance_valid(_walker):
        return
    _flee_frames += 1
    if not Ai.step_flee(_walker, Vector3(-1, 0, 0), _flee_origin,
            Enemy.FRAG_FLEE_DIST, 3.4, delta):
        _flee_done = true
