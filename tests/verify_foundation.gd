extends Node3D
## 快速地基回归：不建四图，真实 Enemy/Buddy/Player/GameManager 接线。
## godot --headless --path . res://tests/verify_foundation.tscn
const Floors = preload("res://scripts/world/floors.gd")
const Missions = preload("res://scripts/world/missions.gd")

var _checks := 0
var _errors := 0
var _gm: GameManager
var _player: Player
var _buddy: Buddy
var _enemy_source: Enemy
var _serial := 0


func _ready() -> void:
    _run.call_deferred()


func _ok(good: bool, label: String) -> void:
    _checks += 1
    if not good:
        _errors += 1
    print("  OK   " if good else "[FAIL] ", label)


func _run() -> void:
    seed(20261014)
    Effects.level_root = self
    _check_floors()
    _gm = GameManager.new()
    add_child(_gm)
    _gm.set_process(false)
    _player = Player.new()
    _player.position = Vector3(25, 0, 25)
    add_child(_player)
    _player.set_process(false)
    _player.set_physics_process(false)
    _buddy = Buddy.new()
    add_child(_buddy)
    _buddy.set_process(false)
    _buddy.set_physics_process(false)
    _enemy_source = Enemy.new()  # 只作攻击方身份；不入树、不造另一名场上嫌犯
    await get_tree().physics_frame
    await _check_damage()
    _check_state_transitions()
    _check_achievements()
    _check_door_floor()
    _check_grenades()
    await _check_buddy()
    _enemy_source.free()
    Effects.level_root = null
    var drained:bool=await AudioManager.drain_playbacks()
    _ok(drained and AudioManager.pending_playback_count()==0, "native audio playback retired before test shutdown")
    print("[FOUNDATION] checks=%d failed=%d" % [_checks, _errors])
    get_tree().quit(_errors)


func _check_floors() -> void:
    var expected := [
        [0, "villa", [-2.6, 0.0, 3.2, 6.2]],
        [1, "depot", [-2.2, 0.0]],
        [2, "motel", [0.0, 3.2]],
        [3, "mall", [-3.2, 0.0, 4.2, 8.4]],
    ]
    for row in expected:
        var mid := int(row[0])
        var heights: Array = row[2]
        _ok(String(Missions.at(mid).get("map_key", "")) == row[1],
            "任务 %d 显式绑定地图键 %s，不把菜单位置当地图身份" % [mid, row[1]])
        _ok(Floors.bands(mid).size() == heights.size(), "%s 层数正确" % row[1])
        for i in heights.size():
            var feet := Vector3(0, float(heights[i]) + 0.1, 0)
            _ok(Floors.floor_of(mid, feet.y) == i, "%s 标高 %.1f 归第 %d 层" % [row[1], feet.y, i])
            _ok(Floors.same_floor(mid, feet, feet + Vector3(3, -0.05, 2)),
                "%s 第 %d 层地面与角色脚点同层" % [row[1], i])
            for j in heights.size():
                if i == j:
                    continue
                _ok(not Floors.same_floor(mid, feet, Vector3(0, float(heights[j]) + 0.1, 0)),
                    "%s 第 %d/%d 层互不混淆" % [row[1], i, j])
        var bands := Floors.bands(mid)
        for i in range(1, bands.size()):
            var boundary := float(bands[i]["lo"])
            _ok(Floors.floor_of(mid, boundary - 0.001) == i - 1
                    and Floors.floor_of(mid, boundary) == i,
                "%s 楼层边界遵循 [lo, hi)" % row[1])
    _ok(Floors.floor_of(99, 0.0) == -1, "未知地图不借用最后一个任务的楼层表")
    _ok(Floors.same_floor(99, Vector3.ZERO, Vector3.UP)
            and not Floors.same_floor(99, Vector3.ZERO, Vector3.UP * 3), "未知探针保留显式旧近似")


func _fixture(st: int, at: Vector3 = Vector3.INF) -> Enemy:
    var e := Enemy.new()
    _serial += 1
    e.position = at if at != Vector3.INF else Vector3(50 + _serial * 5, 0, 0)
    add_child(e)
    e.set_process(false)
    e.set_physics_process(false)
    e.hp = 100.0
    e.state = st
    return e


func _damage_case(st: int, source: Node3D, amount: float, roe: int, executed: int, label: String) -> void:
    _gm.begin(100)
    var e := _fixture(st)
    e.take_damage(amount, false, Vector3.ZERO, source, "torso")
    _ok(_gm.roe_violations == roe and _gm.executed == executed,
        "%s（违规 %d / 处决 %d）" % [label, _gm.roe_violations, _gm.executed])
    if amount <= 0:
        _ok(e.hp == 100.0 and e.state == st, "无效伤害不回血、不唤醒、不改状态")
    if executed > 0:
        EventBus.enemy_died.emit(e)
        _ok(_gm.executed == executed, "重复死亡事件不重复累计处决")
    e.free()


func _check_damage() -> void:
    _damage_case(Enemy.State.HESITATE, _player, 1, 1, 0, "玩家打犹豫者记违规")
    _damage_case(Enemy.State.HESITATE, _buddy, 1, 0, 0, "搭档伤害不归罪玩家")
    _damage_case(Enemy.State.HESITATE, _enemy_source, 1, 0, 0, "敌方误伤不归罪玩家")
    _damage_case(Enemy.State.HESITATE, null, 1, 0, 0, "未知/机关伤害不猜成玩家")
    _damage_case(Enemy.State.HESITATE, _player, 0, 0, 0, "零伤害不触发违规")
    _damage_case(Enemy.State.HESITATE, _player, -5, 0, 0, "负伤害不触发违规")
    _damage_case(Enemy.State.HESITATE, _player, 999, 1, 0, "致命命中犹豫者只记一次违规")
    _damage_case(Enemy.State.SURRENDER, _player, 1, 1, 0, "非致命射击举手者也违规")
    _damage_case(Enemy.State.SURRENDER, _player, 999, 0, 1, "致命射击举手者记处决、不重复记同一枪")
    _damage_case(Enemy.State.ARRESTED, _player, 999, 0, 1, "致命射击上铐者仍是处决")
    _damage_case(Enemy.State.SURRENDER, _enemy_source, 999, 0, 0, "敌方杀死举手者不算玩家处决")
    _damage_case(Enemy.State.COMBAT, _player, 1, 0, 0, "正常交战不违规")
    _gm.begin(100)
    var rebel := _fixture(Enemy.State.COMBAT)
    rebel._surrender()
    _ok(_gm.surrenders == 1, "反水反证确实先走真实投降事件")
    rebel._rebel()
    _ok(rebel.state == Enemy.State.SURRENDER and not rebel._rig.pickup.active(), "投降动作未完成时不能瞬间反水")
    for frame in 250:rebel._update_rig(1.0 / 60.0)
    var floor_body := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new();box.size = Vector3(4, .2, 4);shape.shape = box
    floor_body.add_child(shape);add_child(floor_body)
    floor_body.global_position = rebel.global_position + Vector3(0, -.1, 0)
    await get_tree().physics_frame
    var rifle: RigidBody3D = rebel._gun_world
    rifle.freeze = true;rifle.linear_velocity = Vector3.ZERO;rifle.angular_velocity = Vector3.ZERO
    rifle.global_transform = Transform3D(Basis.IDENTITY, rebel.global_position + Vector3(0, .12, -.5))
    rebel._rebel()
    for frame in 600:
        rebel._update_rig(1.0 / 60.0)
        if rebel._rig.pickup.active():rebel._tick_weapon_pickup(1.0 / 60.0)
        if rebel.state == Enemy.State.COMBAT:break
    _ok(rebel.state == Enemy.State.COMBAT and rebel._gun.visible, "真实抓握、提枪与站稳后恢复交战态")
    floor_body.queue_free()
    rebel.take_damage(999, false, Vector3.ZERO, _player)
    _ok(_gm.executed == 0 and _gm.roe_violations == 0, "曾投降后重新持枪交战，击毙不算处决")
    rebel.free()
    var hes := _fixture(Enemy.State.HESITATE)
    _ok(not hes.out_of_fight(), "犹豫不改成 out_of_fight，保留再次喊话入口")
    hes._maybe_hesitate(true)
    _ok(hes.state == Enemy.State.SURRENDER, "犹豫中再次喊话仍能立即举手")
    hes.free()


func _check_state_transitions() -> void:
    # 状态转移契约种子（P4-3 测试盲区 1）：此前警觉数值与整局观测账都有守，
    # 但「给定刺激 → 必进某状态」没有直达断言，_enter_* 的门槛改一条只能靠
    # 场景级断言连带变红。这里钉最承重的四条边 + 两条守卫否定边。
    _gm.begin(100)
    var e1 := _fixture(Enemy.State.COMBAT)
    e1.submit(_player.global_position, _player)
    _ok(e1.state == Enemy.State.SURRENDER, "transition: COMBAT --submit--> SURRENDER")
    e1.arrest()
    _ok(e1.state == Enemy.State.ARRESTED, "transition: SURRENDER --arrest--> ARRESTED")
    e1.free()
    var e2 := _fixture(Enemy.State.COMBAT)
    e2.arrest()
    _ok(e2.state == Enemy.State.COMBAT, "transition guard: arrest from COMBAT is a no-op")
    e2.take_damage(1000.0, false, Vector3.ZERO, _player, "torso")
    _ok(e2.state == Enemy.State.DEAD, "transition: COMBAT --lethal damage--> DEAD")
    e2.submit(_player.global_position, _player)
    _ok(e2.state == Enemy.State.DEAD, "transition guard: submit on DEAD is a no-op")
    e2.free()
    var e3 := _fixture(Enemy.State.PATROL)
    e3.take_damage(10.0, false, Vector3.ZERO, _player, "torso")
    _ok(e3.state == Enemy.State.COMBAT, "transition: PATROL --damaged--> COMBAT")
    e3.free()


func _check_buddy() -> void:
    var e := _fixture(Enemy.State.HESITATE, Vector3(0, 0, -6))
    await get_tree().physics_frame
    await get_tree().physics_frame
    e.state = Enemy.State.COMBAT
    _buddy._scan_enemies()
    _ok(_buddy._can_see(e) and _buddy._target == e, "可见性正对照：搭档确实看见并选中同位置武装目标")
    e.state = Enemy.State.HESITATE
    _buddy._scan_enemies()
    _ok(_buddy._target != e, "搭档扫描不选择犹豫者")
    _buddy._target = e
    _buddy._has_los = true
    _buddy._fire_cooldown = 0
    _buddy._burst_left = 1
    var mag := _buddy._mag
    _buddy._tick_firing(0.2)
    _ok(_buddy._target == null and _buddy._mag == mag and e.hp == 100,
        "两次扫描间变成犹豫态：续射前撤销目标，不消耗子弹")
    _buddy._target = e
    _buddy._fire_one_shot()
    _ok(e.hp == 100 and _buddy._target == null, "直接开火入口也不能绕过犹豫保护")
    if e.has_method("is_protected_target") and e.has_method("can_be_engaged"):
        for st in [Enemy.State.HESITATE, Enemy.State.SURRENDER, Enemy.State.ARRESTED]:
            e.state = st
            _ok(e.call("is_protected_target") and not e.call("can_be_engaged"),
                "保护态 %d 不可被自动攻击" % st)
        e.state = Enemy.State.COMBAT
        _ok(e.call("can_be_engaged") and not e.call("is_protected_target"), "武装交战恢复可攻击")
        e.state = Enemy.State.DEAD
        _ok(not e.call("can_be_engaged"), "死亡不再是可攻击目标")
    else:
        _ok(false, "Enemy 提供独立保护态与可攻击语义，不复用 out_of_fight")
    e.state = Enemy.State.COMBAT
    var blocker := _fixture(Enemy.State.COMBAT, Vector3(0, 0, -3))
    blocker._surrender()
    await get_tree().physics_frame
    _buddy._target = e
    _buddy._has_los = true
    _buddy._fire_cooldown = 0
    _buddy._burst_left = 1
    var before_mag := _buddy._mag
    _buddy._tick_firing(0.2)
    _ok(_buddy._mag == before_mag and blocker.hp == 100,
        "举手者挡在武装目标之前：不隔人扫射、不消耗子弹")
    e.free()
    blocker.free()


func _check_door_floor() -> void:
    var before := GameState.mission
    GameState.mission = 1
    var d := Door.create(self, Vector3(0, -2.38, 3), 1.5, 0)
    var e := _fixture(Enemy.State.PATROL)
    _ok(e.nearest_door(Vector3(0, -2.3, 0)) != Vector3.INF,
        "北仓地下门按门脚点归层，不能拿抬高 1m 的洞中心归层")
    d.free()
    e.free()
    GameState.mission = before


func _check_achievements() -> void:
    var result := {"won": true, "hostage_killed": 0, "executed": 0,
        "evidence_total": 3, "evidence_taken": 3, "roe_violations": 0}
    _ok(Achievements.per_run_names(result).has("干净行动"), "无执法违规仍可得干净行动")
    result["roe_violations"] = 1
    _ok(not Achievements.per_run_names(result).has("干净行动"), "有执法违规不能同时发干净行动徽章")


func _check_grenades() -> void:
    for source in [_player, _buddy, _enemy_source, null]:
        var t := Throwable.new()
        var has_owner := false
        for prop in t.get_property_list():
            if prop["name"] == "instigator":
                has_owner = true
        if not has_owner:
            _ok(false, "破片弹保留出手人身份，不能把各方爆炸混为未知来源")
            t.free()
            return
        _gm.begin(100)
        var e := _fixture(Enemy.State.HESITATE, Vector3(10, 0, 0))
        t.set("instigator", source)
        add_child(t)
        # 2026-11-03：破片结算已收敛到共享服务 ExplosionDamage（原 Throwable._frag_damage），
        # 本用例改打服务入口，断言口径（伤害 + 按出手人归责）不变。
        ExplosionDamage.apply(t, Vector3(15, 0, 0), ThrowableData.spec("frag"), source)
        _ok(e.hp < 100 and _gm.roe_violations == (1 if source == _player else 0),
            "真实破片范围伤害按出手人归责（玩家=%s，违规=%d）" % [source == _player, _gm.roe_violations])
        t.free()
        e.free()


## 短测退场时音频仍在播放；只清理夹具，业务音效时序不改。
func _stop_test_audio(node: Node) -> void:
    if node is AudioStreamPlayer or node is AudioStreamPlayer3D:
        node.stop()
        node.stream = null
    for child in node.get_children():
        _stop_test_audio(child)
