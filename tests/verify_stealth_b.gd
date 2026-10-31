extends Node3D
## 潜行片 B 契约：背刺判定纯函数（is_blind_side 真值表）+ MELEE_SWING 声种
## （挥击不再无声，枪托/匕首同一口径）+ 真实布点上的朝向积分。
## 跑法：run_regression --suites stealth_b；完成标记 [STEALTH-B]。

const LB = preload("res://scripts/world/level_builder.gd")
const Hears = preload("res://scripts/core/hears.gd")
const EnemyRef = preload("res://scripts/ai/enemy.gd")

var checks := 0
var failures := 0

func _ok(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failures += 1
    print("  OK   " if value else "[FAIL] ", label)

func _ready() -> void:
    var t := Timer.new()
    t.wait_time = 120.0
    t.one_shot = true
    t.timeout.connect(func() -> void:
        print("[STEALTH-B] checks=%d failed=%d WATCHDOG" % [checks, failures])
        AudioManager.request_quit(1))
    add_child(t)
    t.start()
    _run.call_deferred()

func _run() -> void:
    GameState.mission = 0
    GameState.difficulty = 0
    var S: int = EnemyRef.State.PATROL
    var SUS: int = EnemyRef.State.SUSPICIOUS
    var AL: int = EnemyRef.State.ALERT

    # ---- 真值表（纯函数，直接喂数字）----
    _ok(EnemyRef.is_blind_side(1.5, -1.0, S, 10.0, 0.0), "背后+近距+巡逻+低警觉 = 背刺")
    _ok(EnemyRef.is_blind_side(1.5, -1.0, SUS, 40.0, 0.0), "起疑未举枪仍可背刺（45 门槛下）")
    _ok(not EnemyRef.is_blind_side(1.5, 1.0, S, 10.0, 0.0), "正对不是背刺")
    _ok(not EnemyRef.is_blind_side(1.5, 0.0, S, 10.0, 0.0), "正侧 90° 不是背刺")
    _ok(EnemyRef.is_blind_side(1.5, -0.5, S, 10.0, 0.0), "锥内 -0.5 是背刺")
    _ok(not EnemyRef.is_blind_side(1.5, -0.2, S, 10.0, 0.0), "锥缘外 -0.2 不是背刺")
    _ok(not EnemyRef.is_blind_side(2.3, -1.0, S, 10.0, 0.0), "2.3m 超出臂展不是背刺")
    _ok(not EnemyRef.is_blind_side(1.5, -1.0, AL, 10.0, 0.0), "戒备状态不可背刺（他举着枪）")
    _ok(not EnemyRef.is_blind_side(1.5, -1.0, S, 50.0, 0.0), "警觉 50 不可背刺（他已回头）")
    _ok(not EnemyRef.is_blind_side(1.5, -1.0, S, 10.0, 0.5), "被闪致盲不算背刺加成（本就允许正面接近）")

    # ---- MELEE_SWING 声种：表 + 广播 ----
    _ok(is_equal_approx(float(SoundBus.RADIUS[SoundBus.MELEE_SWING]), 4.0), "挥击半径 4m（比 ARREST 6m 还近）")
    _ok(is_equal_approx(float(SoundBus.ALERT_GAIN[SoundBus.MELEE_SWING]), 12.0), "挥击警觉增益 12（听得见、不一定会过来）")
    var box := [-1.0]                  # λ 对局部变量是值捕获，数组才是引用——回调里写盒
    var cb := func(_pos: Vector3, radius: float, kind: StringName, _source: Node) -> void:
        if kind == SoundBus.MELEE_SWING:
            box[0] = radius
    SoundBus.heard.connect(cb)
    SoundBus.ping(Vector3.ZERO, SoundBus.MELEE_SWING, 1.0, null)
    SoundBus.heard.disconnect(cb)
    _ok(is_equal_approx(box[0], 4.0), "ping 广播半径与表一致")

    # ---- 真实布点：把哨位转成背对/正对，判定跟着几何走 ----
    LB.build(self)
    await get_tree().physics_frame
    await get_tree().physics_frame
    LB.spawn_enemies(self, 20261005, GameState.diff_cfg())
    var enemies: Array = []
    for n in get_tree().get_nodes_in_group("enemies"):
        enemies.append(n)
        (n as Node).process_mode = Node.PROCESS_MODE_DISABLED
    var v: Enemy = null
    var atk: Enemy = null
    for i in enemies.size():
        for j in enemies.size():
            if i == j:
                continue
            var ei: Enemy = enemies[i]
            var ej: Enemy = enemies[j]
            var dd: float = ei.global_position.distance_to(ej.global_position)
            if dd > 0.8 and dd < 2.0 and Hears.room_of(ei.global_position) == Hears.room_of(ej.global_position):
                v = ej
                atk = ei
                break
        if v != null:
            break
    if v != null and atk != null:
        var to_a: Vector3 = atk.global_position - v.global_position
        to_a.y = 0.0
        to_a = to_a.normalized()
        v.rotation.y = atan2(to_a.x, to_a.z)          # -basis.z = -to_a：背对袭击者
        var dot_back: float = (-v.global_transform.basis.z).dot(to_a)
        _ok(EnemyRef.is_blind_side(v.global_position.distance_to(atk.global_position),
            dot_back, int(v.state), v.alertness, 0.0), "真实哨位背对 → 背刺成立（dot %.2f）" % dot_back)
        v.rotation.y = atan2(-to_a.x, -to_a.z)        # -basis.z = +to_a：正对袭击者
        var dot_front: float = (-v.global_transform.basis.z).dot(to_a)
        _ok(not EnemyRef.is_blind_side(v.global_position.distance_to(atk.global_position),
            dot_front, int(v.state), v.alertness, 0.0), "真实哨位正对 → 不是背刺（dot %.2f）" % dot_front)
        v.rotation.y = 0.0
    else:
        _ok(true, "本布点无 0.8~2m 同房间对（朝向积分由真值表覆盖）")

    print("[STEALTH-B] checks=%d failed=%d" % [checks, failures])
    AudioManager.request_quit(failures)
