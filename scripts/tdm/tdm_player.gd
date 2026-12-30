extends Player

const CombatStyle = preload("res://scripts/tdm/combat_style.gd")

var match_controller: Node
var team_id := 0
var slot_id := 0
var spawn_protection := 2.0


## 自由选配：三槽枪从 TDM 自己的配置读（match.config.loadout），
## 不碰 GameState.loadout_guns / 主游戏存档。钩子语义见 Player.loadout_gun_id。
## gungame 三槽同枪（下一生效的进度枪）；武器限制由规则层过闸。
func loadout_gun_id(slot: int) -> String:
    if match_controller != null and match_controller.rules != null:
        if match_controller.rules.mode == "gungame":
            return String(match_controller.rules.gun_for(0))
    var cfg: Dictionary = match_controller.config if match_controller != null else {}
    var guns: Variant = cfg.get("loadout", [])
    if guns is Array and slot >= 0 and slot < guns.size():
        var picked := String(guns[slot])
        if match_controller != null and match_controller.rules != null:
            return String(match_controller.rules.admit_gun(picked))
        return picked
    return GameState.gun_id(slot)


func _ready() -> void:
    super._ready()
    flashlight_on = false
    flashlight.visible = false
    # 战术道具按风格配给（S2c，2026-11-18）：机动 2 闪光 + 2 破片（gun game 热换不清账）；
    # 经典维持零投掷（throw_allowed() 同口径双重闸门）。每次出生重建实例，天然按命重置。
    if match_controller.config.get("style", CombatStyle.DEFAULT) == CombatStyle.MOBILE:
        weapon_mgr.flash_count = 2
        weapon_mgr.frag_count = 2
    else:
        weapon_mgr.flash_count = 0
        weapon_mgr.frag_count = 0
    for weapon in weapon_mgr.weapons:
        weapon.attack_started.connect(break_protection)
    # 热换枪重建后重连出生保护（新 Weapon 实例没有旧连接）。
    weapon_mgr.loadout_rebuilt.connect(_rebind_attack_started)
    add_to_group("tdm_combatants")


func _rebind_attack_started() -> void:
    for weapon in weapon_mgr.weapons:
        if weapon != null and not weapon.attack_started.is_connected(break_protection):
            weapon.attack_started.connect(break_protection)
    # gun game 热换重建武器实例：重挂技能特长乘数（默认 1.0，主线不触发）。
    if match_controller != null and match_controller.has_method("apply_player_perks"):
        match_controller.apply_player_perks()


func _physics_process(delta: float) -> void:
    if not match_controller.controls_active():
        velocity = Vector3.ZERO
        return
    spawn_protection = maxf(0.0, spawn_protection - delta)
    # 自由观战/死亡镜头下身体原地待命（不走 WASD 位移）。
    if match_controller.camera_mode != "player":
        return
    super._physics_process(delta)
    if not is_dead and global_position.y < -4.0:
        match_controller.eliminate_environment(self)


func _unhandled_input(event: InputEvent) -> void:
    if not match_controller.controls_active():
        return
    # 自由观战/死亡镜头接管输入；死透了也不许走路（旧账：死亡后 WASD 仍驱动）。
    if match_controller.camera_mode != "player" or is_dead:
        return
    if event is InputEventMouseButton and event.pressed             and event.button_index == MOUSE_BUTTON_MIDDLE:
        # Apex 式 ping（P0）：中键标记敌人/位置，蓝队 AI 响应。
        match_controller.request_ping(eye_position(), eye_forward())
        get_viewport().set_input_as_handled()
        return
    super._unhandled_input(event)


func classic_style() -> bool:
    return is_instance_valid(match_controller) and match_controller.config.get("style", CombatStyle.DEFAULT) == CombatStyle.CLASSIC


func aim_requested() -> bool:
    return not classic_style() and super.aim_requested()


func sprint_requested() -> bool:
    return not classic_style() and super.sprint_requested()


func movement_speed(crouched: bool, sprinting: bool, ads: bool, peek: float, ads_factor: float) -> float:
    if not classic_style():
        return super.movement_speed(crouched, sprinting, ads, peek, ads_factor)
    return CombatStyle.movement_speed(String(weapon_mgr.current().data.model_kind), crouched)


func movement_acceleration() -> float:
    if classic_style() and is_on_floor():
        return 28.0
    return super.movement_acceleration()


func head_bob_scale() -> float:
    return 0.35 if classic_style() else 1.0


func fire_spread(data: WeaponData, requested: float) -> float:
    if not classic_style():
        # 机动风格：不看传进来的腰射值，整条锥由风格法重算（举到位归零）。
        # 同一函数也被 current_spread_px 调用，所以准星显示的就是这条。
        return CombatStyle.mobile_spread(data, weapon_mgr.ads_amount,
            Vector2(velocity.x, velocity.z).length(), not is_on_floor(), is_sliding())
    return CombatStyle.classic_spread(data, Vector2(velocity.x, velocity.z).length(), not is_on_floor())


## 机动风格不开压枪图：弹道严格沿准星走，"上抬"由相机后坐表达（指哪打哪）。
## 经典风格维持主线的确定性弹道图 —— 那是它 CF 味的一部分。
func spray_pattern_enabled() -> bool:
    return classic_style()


func fire_shake_scale() -> float:
    if classic_style():
        return 1.0
    return CombatStyle.mobile_shake_scale(String(weapon_mgr.current().data.model_kind))


# ---- 滑铲（机动风格）：真实缩胶囊 + 速度突发衰减，经典风格一律关闭 ----
func slide_enabled() -> bool:
    return not classic_style()


func slide_duration() -> float:
    return 0.85


func slide_burst(sprint_speed: float) -> float:
    return maxf(sprint_speed * 1.3, 6.2)


func slide_steering() -> float:
    return 2.2


func throw_allowed() -> bool:
    # 经典风格禁投掷（HUD 底栏同口径）；机动风格 G 闪光 / B 破片。
    return not classic_style()


func _lean_input() -> float:
    return 0.0 if classic_style() else super._lean_input()


func _try_mantle(was_on_floor: bool, before: Vector3, wanted: Vector3, jumping: bool) -> void:
    if not classic_style():
        super._try_mantle(was_on_floor, before, wanted, jumping)


func add_recoil(vert_deg: float, horiz_deg: float) -> void:
    if classic_style():
        super.add_recoil(vert_deg * 0.7, horiz_deg * 0.7)
        return
    # 机动风格：散布归零了，后坐就得真的看得见 —— 抬量按枪族补射速差，
    # 绝对量仍来自每把枪自己的 recoil_vert/horiz（含配件修正），枪与枪不一样。
    var kind := String(weapon_mgr.current().data.model_kind)
    super.add_recoil(vert_deg * CombatStyle.mobile_recoil_vert(kind),
        horiz_deg * CombatStyle.mobile_recoil_horiz(kind))


func break_protection() -> void:
    spawn_protection = 0.0


func receive_weapon_hit(amount: float, head: bool, from_pos: Vector3,
        attacker: Node3D, part: String = "", impact: Dictionary = {}) -> Dictionary:
    return match_controller.damage_actor(self, amount, attacker, head, from_pos, part, impact)


func take_damage(amount: float, head: bool, from_pos: Vector3,
        attacker: Node3D = null, part: String = "", impact: Dictionary = {}) -> void:
    receive_weapon_hit(amount, head, from_pos, attacker, part, impact)


func damage(amount: float, from_pos: Vector3) -> void:
    receive_weapon_hit(amount, false, from_pos, null)


func on_hit(from_pos: Vector3) -> void:
    _shake = 0.45
    EventBus.player_damaged.emit(hp, from_pos)
    AudioManager.play_2d("player_hurt", -8.0)


func on_eliminated(_from_pos: Vector3, _part: String, _head: bool) -> void:
    is_dead = true
    hp = 0.0
    velocity = Vector3.ZERO
    collision_layer = 0
    collision_mask = 1
    flashlight.visible = false
    night_vision_on = false
    weapon_mgr.vm.visible = false
    var tween := create_tween().set_parallel(true)
    tween.tween_property(rig, "position:y", 0.38, 0.5)
    tween.tween_property(cam, "rotation:z", 0.7, 0.5)


func _melee() -> void:
    if not is_dead and _melee_cd <= 0.0:
        break_protection()
    super._melee()


func _commit_melee_hit() -> void:
    if is_dead:
        return
    var query := PhysicsRayQueryParameters3D.create(eye_position(),
        eye_position() + eye_forward() * 1.7, 1 | 8 | Hitboxes.LAYER, [get_rid()])
    query.collide_with_areas = true
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    if hit.is_empty():
        return
    var target: Node = hit.collider.get_meta("target", hit.collider)
    if target.has_method("receive_weapon_hit"):
        var receipt: Dictionary = target.receive_weapon_hit(38.0, false, eye_position(), self, "torso", {})
        if receipt.accepted:
            AudioManager.play_2d("melee_hit", -8.0)
            EventBus.hit_confirmed.emit(receipt.killed)


func _shout() -> void:
    pass


func _throw_noise_lure() -> void:
    pass


## 5v5 门交互（2026-12-04 制作人口径）：按 F 直接开到底 / 直接关上，不走主线的
## 开缝—抓门推拉—松手关门三段式。爆破的按住 F 安包/拆包优先（先判炸弹），
## 门摆向仍按来人现场算，所以两侧都能开。锁门由 match 建图后统一解锁。
func _on_interact_pressed() -> void:
    if match_controller.rules.mode == "demolition" and match_controller.try_bomb_interact(slot_id):
        return
    var door := _door_aimed()
    if door == null:
        return
    if door.is_open:
        door.close_door()
    else:
        door.swing_open(cam.global_position)


func _on_interact_released() -> void:
    match_controller.cancel_bomb_interaction(slot_id)
    pass


func _command_buddy(_what: int) -> void:
    pass


func _update_interact_text() -> void:
    if match_controller.rules.mode == "demolition":
        current_interact_text = match_controller.bomb_prompt(slot_id)
        return
    var door := _door_aimed()
    if door != null:
        current_interact_text = "按 F 关门" if door.is_open else "按 F 开门"
        return
    current_interact_text = ""


## 弹药拾取走 Player 的原实现（2026-12-08 制作人第 3 条）：这里原来把它短路成空函数，
## 所以 5v5 里走过敌人掉的枪什么也拿不到。掉枪的来源见 team_bot._drop_gun_prop。
