extends Node3D
## Optional production-mechanism onboarding. No GameManager, run_started or
## run_finished: practice cannot award ranks, achievements, daily wins or records.
const Briefing = preload("res://scripts/flow/training_briefing.gd")
const Progress = preload("res://scripts/flow/training_progress.gd")
const Throwing = preload("res://scripts/flow/training_throwing.gd")
const Tactics = preload("res://scripts/flow/training_tactics.gd")
const GhostShots = preload("res://scripts/flow/training_ghost_shots.gd")
const Ui = preload("res://scripts/ui/ui_kit.gd")
enum Stage { INTRO, PRACTICE, BRIEFING, PAUSED }
var tactics = Tactics.new()
var tactics_active := false
var throwing_lesson = Throwing.new()
var throwing_active := false
var stage := Stage.INTRO
var player: Player
var target: Enemy
var hostage: Hostage
var evidence: Evidence
var door: Door
var hud: HUD
var panel: Control
var title: Label
var text: Label
var actions: VBoxContainer
var prompt: Label
var step := 0
var shots := 0
var hits := 0
var _aim_seen := false
var _ammo_after_hit := -1
var _origin := Vector3(0,0,5)
var _return_stage := Stage.PRACTICE
var _released := false
var _failure := false
var career_at_entry: Dictionary
# 幽灵弹着层：ghost_layer 只挂上一轮弹着的青色点；ghost_count 给自由靶场提示行用
var ghost_layer: Node3D
var ghost_count := 0

func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    career_at_entry = GameState.career.duplicate(true)
    _world()
    player = Player.new()
    add_child(player)
    player.position = _origin
    player.weapon_mgr.projectile_released.connect(_on_training_projectile)
    target = Enemy.new()
    target.name = "PassivePracticeTarget"
    add_child(target)
    target.position = Vector3(0,0,-8)
    # Explicit passive target, not a substitute for autonomous-AI acceptance.
    target.set_physics_process(false)
    hostage = Hostage.new()
    add_child(hostage)
    hostage.position = Vector3(-4,0,-4)
    evidence = Evidence.new()
    evidence.setup("训练用证物（不计入生涯）", Vector3(-4,0.94,-7))
    add_child(evidence)
    door = Door.create(self,Vector3(3,0,-4),1.2,0)
    hud = HUD.new()
    add_child(hud)
    hud.bind_player(player)
    hud.visible = false
    var ui := CanvasLayer.new()
    ui.layer = 60
    ui.process_mode = Node.PROCESS_MODE_ALWAYS
    add_child(ui)
    prompt = Ui.label(ui,"",20,Ui.INK,Vector2(24,160),Vector2(1100,104),HORIZONTAL_ALIGNMENT_LEFT,false,2)
    # HUD owns y=16..146; training owns y=160..264 in the shared 1280x720
    # design frame. Never overlay the objective/light hint or center interaction.
    prompt.vertical_alignment = VERTICAL_ALIGNMENT_TOP
    prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    prompt.add_theme_stylebox_override("normal",Ui.panel_style(Ui.PANEL_BG,Ui.PANEL_EDGE,2,12.0))
    panel = PanelContainer.new()
    panel.position = Vector2(220,170)
    panel.size = Vector2(840,450)
    panel.add_theme_stylebox_override("panel",Ui.panel_style(Ui.PANEL_BG,Ui.PANEL_EDGE,2,20.0))
    ui.add_child(panel)
    var col := VBoxContainer.new()
    col.add_theme_constant_override("separation",18)
    panel.add_child(col)
    title = Ui.label(col,"",26,Ui.GOLD,Vector2.ZERO,Vector2(800,45))
    text = Ui.label(col,"",20,Ui.INK,Vector2.ZERO,Vector2(800,150))
    text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    text.custom_minimum_size = Vector2(800,140)
    actions = VBoxContainer.new()
    actions.add_theme_constant_override("separation",10)
    col.add_child(actions)
    EventBus.stats_shot_fired.connect(func() -> void: shots += 1)
    EventBus.stats_shot_hit.connect(func() -> void: hits += 1)
    EventBus.shot_landed.connect(_on_shot_landed)
    EventBus.player_died.connect(_practice_failed)
    for child in get_children():
        if child != ui:
            child.process_mode = Node.PROCESS_MODE_PAUSABLE
    _intro()

func _world() -> void:
    _box(Vector3(0,-0.15,0),Vector3(20,0.3,26),Color(0.24,0.28,0.31))
    _box(Vector3(0,2,-13),Vector3(20,4,0.3),Color(0.15,0.18,0.22))
    _box(Vector3(-10,2,0),Vector3(0.3,4,26),Color(0.15,0.18,0.22))
    _box(Vector3(10,2,0),Vector3(0.3,4,26),Color(0.15,0.18,0.22))
    _box(Vector3(0,2,13),Vector3(20,4,0.3),Color(0.15,0.18,0.22))
    _box(Vector3(-4,0.4,-7),Vector3(1.5,0.8,1),Color(0.35,0.3,0.22))
    for entry in [[Vector3(0,2.8,-9),"01 / 真实弹道靶位"],[Vector3(3.6,2.8,-4),"02 / 开门"],[Vector3(-4,2.8,-4),"03 / 人质与证物"]]:
        var label := Label3D.new()
        label.text = entry[1]
        label.font = Ui.FONT_REG
        label.font_size = 48
        label.pixel_size = 0.006
        label.position = entry[0]
        add_child(label)
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-65,-25,0)
    light.light_energy = 1.6
    add_child(light)
    var environment := WorldEnvironment.new()
    environment.environment = Environment.new()
    environment.environment.background_mode = Environment.BG_COLOR
    environment.environment.background_color = Color(0.07,0.09,0.12)
    environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.environment.ambient_light_color = Color(0.75,0.8,0.9)
    environment.environment.ambient_light_energy = 0.7
    add_child(environment)

func _box(at: Vector3,size: Vector3,color: Color) -> void:
    var body := StaticBody3D.new()
    body.position = at
    body.collision_layer = 1
    add_child(body)
    var shape := CollisionShape3D.new()
    shape.shape = BoxShape3D.new()
    shape.shape.size = size
    body.add_child(shape)
    var mesh := MeshInstance3D.new()
    mesh.mesh = BoxMesh.new()
    mesh.mesh.size = size
    mesh.material_override = Effects.mat(color)
    body.add_child(mesh)

func _modal(head: String,body: String) -> void:
    get_tree().paused = true
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
    panel.visible = true
    prompt.visible = false
    panel.position = Vector2(220,170)
    panel.size = Vector2(840,450)
    text.custom_minimum_size.y = 140
    Ui.ink(text,20,Ui.INK)
    title.text = head
    text.text = body
    for child in actions.get_children():
        actions.remove_child(child)
        child.queue_free()

func _button(label: String,action: Callable) -> void:
    var button := Ui.button(actions,label,17)
    button.custom_minimum_size = Vector2(800,44)
    button.pressed.connect(action)

func _intro() -> void:
    stage = Stage.INTRO
    _modal("行动前训练 / 可随时跳过","你将进入有武装嫌犯与被绑人质的建筑。先识别、再决定是否开火；举手者应上铐，人质误伤会导致任务失败。\n本训练使用正式玩家、武器、判定盒与交互机制；靶位角色明确关闭自主 AI。训练不计生涯。\n训练进度：已完成课程 %d / %d（各课次数见开场与完成提示）。" % [Progress.completed_count(), Progress.COURSE_IDS.size()])
    _button("开始引导训练",func() -> void: start_practice(true))
    _button("战术练习 · 姿态 / 夜视 / 投掷物",_tactical_menu)
    _button("自由靶场",func() -> void: start_practice(false))
    _button("跳过训练 · 查看行动简报",briefing)
    _button("返回主菜单",return_menu)

func start_practice(guided: bool) -> void:
    stage = Stage.PRACTICE
    tactics_active = false
    throwing_active = false
    step = 0 if guided else -1
    panel.visible = false
    prompt.visible = true
    hud.visible = true
    get_tree().paused = false
    Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
    _respawn_ghost_layer()

## 幽灵弹着（RANGE ghostShots）：每次开练读出上一轮弹着重放成青色点，
## 然后清账从头记——本轮的弹着边打边落盘，下一轮 start_practice 时重放。
## 同一场景内多次进入练习（战术/投掷完成后回来）也是一轮新账。
func _respawn_ghost_layer() -> void:
    if ghost_layer != null and is_instance_valid(ghost_layer):
        ghost_layer.queue_free()
    ghost_layer = Node3D.new()
    ghost_layer.name = "GhostShotLayer"
    add_child(ghost_layer)
    ghost_count = GhostShots.spawn_layer(ghost_layer, GhostShots.take_prev_session(GhostShots.LESSON_RANGE))

func _on_shot_landed(pos: Vector3, normal: Vector3) -> void:
    if stage != Stage.PRACTICE:
        return
    GhostShots.append(GhostShots.LESSON_RANGE, pos, normal)

func start_tactics() -> void:
    start_practice(false)
    tactics.begin(player.night_vision_on,player.flashlight_on)
    tactics_active = true
    _tactics_tick()

func _tactics_tick() -> void:
    tactics.observe(player.is_crouched(),player.lean_amount(),player.night_vision_on,player.flashlight_on)
    if tactics.done():
        tactics_active = false
        stage = Stage.INTRO
        var times := Progress.bump("stance_basics_v1")
        # 标题被 adapter 契约逐字钉住（verify_tactics_adapter），次数放正文首行
        _modal("战术姿态练习完成","本课已完成 %d 次。\n已实际完成蹲伏、左右侧倾、夜视切换与恢复、手电切换与恢复。姿态练习不等于交战、队友破门或投掷物教学；不计入生涯。\n可继续基础操练，或进入行动简报。" % times)
        _button("继续基础操练",func() -> void: start_practice(true))
        _button("继续投掷物练习",start_throwing)
        _button("行动简报",briefing)
        _button("返回主菜单",return_menu)
        return
    var keys := {}
    for action in ["crouch","lean_left","lean_right","night_vision","flashlight"]:
        keys[action] = GameState.bound_key_text(action)
    prompt.text = tactics.instruction(keys) + "\nEsc：暂停 / 重置 / 简报 / 返回菜单；侧倾和蹲伏遵循你的长按/切换设置。"

func _tactical_menu() -> void:
    stage = Stage.INTRO
    _modal("战术练习 / 可单独选择","姿态练习使用正式玩家的真实姿态与灯光；投掷物练习使用正式库存、出手动画、实体投掷物与引信。不会补弹、免伤或写入生涯。队友基础命令可进入独立安全训练场；新场景初始化库存，不继承靶场进度。")
    _button("蹲伏 / 侧倾 / 夜视 / 手电",start_tactics)
    _button("闪光与破片 · 实际投掷",start_throwing)
    _button("队友 · 待命 / 归队 / 占区（独立场景）",start_buddy)
    _button("返回训练选择",_intro)
    _button("行动简报",briefing)

func start_buddy() -> void:
    get_tree().paused = false
    get_tree().change_scene_to_file("res://scenes/flow/training_buddy.tscn")

func start_throwing() -> void:
    start_practice(false)
    throwing_lesson.begin()
    throwing_active = true
    _throwing_tick()

func _on_training_projectile(item: Throwable) -> void:
    if stage != Stage.PRACTICE or not throwing_active: return
    if throwing_lesson.released(item,player):
        item.detonated.connect(_on_training_detonation,CONNECT_ONE_SHOT)

func _on_training_detonation(item: Throwable) -> void:
    if stage == Stage.PRACTICE and throwing_active:
        throwing_lesson.detonated(item)

func _throwing_tick() -> void:
    if throwing_lesson.done():
        throwing_active = false
        stage = Stage.INTRO
        var times := Progress.bump("throwing_basics_v1")
        _modal("投掷物练习完成","本课已完成 %d 次。\n已使用正式库存投出闪光弹与破片，并等待各自真实引信起爆。库存按真实消耗保留；重置训练才能恢复。未认证所有遮挡/队友协同战术，不计入生涯。" % times)
        _button("继续基础操练",func() -> void: start_practice(true))
        _button("重练投掷物（保留库存）",start_throwing)
        _button("行动简报",briefing)
        _button("返回训练选择",_intro)
        return
    prompt.text = throwing_lesson.instruction(GameState.bound_key_text("throw_flash"),GameState.bound_key_text("throw_frag")) + "\nEsc：暂停 / 完整重置补充库存 / 简报 / 返回菜单。误伤或死亡仍会中止。"

func _process(_delta: float) -> void:
    if stage != Stage.PRACTICE:
        return
    if is_instance_valid(hostage) and hostage.state == Hostage.State.DEAD:
        _practice_failed()
        return
    if throwing_active:
        _throwing_tick()
        return
    if tactics_active:
        _tactics_tick()
        return
    _aim_seen = _aim_seen or player.weapon_mgr.ads_amount >= 0.9
    if step == 0 and player.global_position.distance_to(_origin) > 1.5:
        hits = 0
        step = 1
    if step == 1 and hits > 0 and _aim_seen:
        _ammo_after_hit = player.weapon_mgr.weapons[0].ammo_in_mag
        step = 2
    if step == 2 and player.weapon_mgr.weapons[0].ammo_in_mag > _ammo_after_hit:
        step = 3
    if step == 3 and door.open_frac > 0.4:
        step = 4
    if step == 4 and hostage.state == Hostage.State.RESCUED:
        step = 5
    if step == 5 and not is_instance_valid(evidence):
        step = 6
        Progress.bump("guide_basics_v1")   # 引导课走完（本链只在引导模式推进）
        briefing()
        return
    var interact := GameState.bound_key_text("interact")
    var lines := ["1/6 移动至少 1.5 米：%s / %s / %s / %s" % [GameState.bound_key_text("move_forward"),GameState.bound_key_text("move_back"),GameState.bound_key_text("move_left"),GameState.bound_key_text("move_right")],"2/6 对准正前方被动训练靶：瞄准并命中一次（使用真实弹药与命中判定）","3/6 按 %s 完成换弹；等待弹匣实际补充" % GameState.bound_key_text("reload"),"4/6 走到右侧门，按住 %s 把门推开" % interact,"5/6 走到左侧人质，按住 %s 扶起（保留背铐）" % interact,"6/6 到左后方桌边，按 %s 收取训练证物" % interact]
    var range_line := "自由靶场 / 正式武器与交互 · 被动靶不会自主还击"
    if ghost_count > 0:
        range_line += "\n青色幽灵点 = 上一轮的 %d 处弹着，对照本轮散布" % ghost_count
    prompt.text = (lines[step] if step >= 0 and step < lines.size() else range_line) + "\nEsc：暂停 / 重置 / 简报 / 返回菜单"

func briefing() -> void:
    stage = Stage.BRIEFING
    var detail := Briefing.describe(GameState.mission,GameState.op,GameState.diff_name(),GameState.variant_name(),GameState.bound_key_text("interact"))
    _modal("训练结束 / 行动准备",detail.body)
    # Longer selected-objective text owns its own bounded modal region.
    panel.position.y = 60
    text.custom_minimum_size.y = 240
    Ui.ink(text,17,Ui.INK)
    _button("按当前配置出发",launch_mission)
    _button("重新进入训练",restart_training)
    _button("返回主菜单 · 调整装备",return_menu)

func _practice_failed() -> void:
    _failure = true
    stage = Stage.PAUSED
    _modal("训练中止","人质误伤或玩家死亡。训练失败不写入生涯；可以重置，不会伪造任务成功。")
    _button("重置训练",restart_training)
    _button("跳过 · 行动简报",briefing)
    _button("返回主菜单",return_menu)

func _unhandled_input(event: InputEvent) -> void:
    if not event.is_action_pressed("ui_cancel"):
        return
    get_viewport().set_input_as_handled()
    if stage == Stage.PRACTICE:
        _return_stage = stage
        stage = Stage.PAUSED
        _modal("训练暂停","当前练习保留。也可完整重置或跳过，不影响正式任务与生涯。")
        _button("继续训练",resume_practice)
        _button("重置训练",restart_training)
        _button("跳过 · 行动简报",briefing)
        _button("返回主菜单",return_menu)
    elif stage == Stage.PAUSED and not _failure:
        resume_practice()

func resume_practice() -> void:
    if _failure:
        return
    stage = Stage.PRACTICE
    panel.visible = false
    prompt.visible = true
    get_tree().paused = false
    Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func restart_training() -> void:
    get_tree().paused = false
    if get_tree().reload_current_scene() != OK:
        _practice_failed()

func launch_mission() -> void:
    _leave(true)

func return_menu() -> void:
    _leave(false)

func _leave(auto_start: bool) -> void:
    GameState.auto_start = auto_start
    get_tree().paused = false
    _released = true
    if get_tree().change_scene_to_file("res://scenes/main.tscn") != OK:
        _released = false
        GameState.auto_start = false
        _practice_failed()

func _exit_tree() -> void:
    if not _released and is_inside_tree():
        get_tree().paused = false
