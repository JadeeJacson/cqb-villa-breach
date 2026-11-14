extends Player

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


func _physics_process(delta: float) -> void:
    if match_controller.phase != "running":
        return
    spawn_protection = maxf(0.0, spawn_protection - delta)
    # 自由观战/死亡镜头下身体原地待命（不走 WASD 位移）。
    if match_controller.camera_mode != "player":
        return
    super._physics_process(delta)
    if not is_dead and global_position.y < -4.0:
        match_controller.eliminate_environment(self)


func _unhandled_input(event: InputEvent) -> void:
    if match_controller.phase != "running":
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


func _on_interact_pressed() -> void:
    pass


func _on_interact_released() -> void:
    pass


func _command_buddy(_what: int) -> void:
    pass


func _update_interact_text() -> void:
    current_interact_text = ""


func _tick_ammo_loot() -> void:
    pass
