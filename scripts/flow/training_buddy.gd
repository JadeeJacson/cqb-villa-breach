extends Node3D
## Optional live squad practice. No enemies, GameManager, career or run events.
## Explicit fresh arena/inventory, not a continuation of the shooting range.
const Ui = preload("res://scripts/ui/ui_kit.gd")
const Progress = preload("res://scripts/flow/training_progress.gd")
const Sample = preload("res://scripts/world/level_sample_builder.gd")
const Lesson = preload("res://scripts/flow/training_buddy_lesson.gd")
var lesson = Lesson.new()
var player: Player
var buddy: Buddy
var nav: NavigationRegion3D
var navigation_result: Dictionary
var level_ready := false
var active := false
var failed := false
var panel: Control
var title: Label
var text: Label
var actions: VBoxContainer
var prompt: Label
var hud: HUD

func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    get_tree().paused = false
    _ui()
    _modal("队友练习 / 正在准备导航","正在烘焙真实碰撞与导航；就绪前不刷入队友。")
    # Baking must progress; the loading modal owns the mouse, not the pause flag.
    get_tree().paused = false
    _world()
    navigation_result = await Sample.bake(self,6000)
    if not is_inside_tree(): return
    if not navigation_result.get("ready",false):
        failed = true
        _modal("队友练习不可用","导航未就绪：%s。没有假装完成；可返回训练选择。" % navigation_result.get("reason","unknown"))
        _button("返回训练选择",return_training)
        return
    player = Player.new()
    player.position = Vector3(0,0,5)
    add_child(player)
    buddy = Buddy.new()
    buddy.position = Vector3(-1.8,0,1.5)
    add_child(buddy)
    hud = HUD.new()
    add_child(hud)
    hud.bind_player(player)
    hud.visible = false
    for child in [player,buddy,hud,nav]: child.process_mode = Node.PROCESS_MODE_PAUSABLE
    EventBus.buddy_command_changed.connect(_command_changed)
    EventBus.player_died.connect(_failed)
    level_ready = true
    _modal("队友实操 / 可随时退出","使用正式玩家、队友 AI 与真实导航，练习待命、归队和就地占区。看见他实际执行才算完成，不是只按一下键。\n这是独立安全训练场：无敌人，新场景初始化库存，不写入生涯。尚不教授破门、队友投掷或上铐。")
    _button("开始队友实操" + _count_suffix("orders_basics_v1"),start_practice)
    _button("破门与开缝投掷（独立场景）" + _count_suffix("door_basics_v1"),start_door_training)
    _button("队友上铐（独立场景）" + _count_suffix("cuff_basics_v1"),func() -> void:
        get_tree().paused = false
        get_tree().change_scene_to_file("res://scenes/flow/training_buddy_cuff.tscn"))
    _button("护送人质实操（独立场景）" + _count_suffix("escort_basics_v1"),func() -> void:
        get_tree().paused = false
        get_tree().change_scene_to_file("res://scenes/flow/training_escort.tscn"))
    _button("驻守实操（独立场景）" + _count_suffix("hold_basics_v1"),func() -> void:
        get_tree().paused = false
        get_tree().change_scene_to_file("res://scenes/flow/training_hold.tscn"))
    _button("拆弹实操（独立场景）" + _count_suffix("defuse_basics_v1"),func() -> void:
        get_tree().paused = false
        get_tree().change_scene_to_file("res://scenes/flow/training_defuse.tscn"))
    _button("返回训练选择",return_training)

func _world() -> void:
    nav = NavigationRegion3D.new()
    Sample.configure_navigation_region(nav)
    var mesh := NavigationMesh.new()
    mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
    mesh.geometry_collision_mask = 1
    mesh.agent_radius = 0.5
    mesh.agent_height = 2.0
    nav.navigation_mesh = mesh
    add_child(nav)
    set_meta("nav_region",nav)
    _box(Vector3(0,-0.15,0),Vector3(20,0.3,26),Color(0.24,0.28,0.31))
    for entry in [[Vector3(-10,2,0),Vector3(0.3,4,26)],[Vector3(10,2,0),Vector3(0.3,4,26)],[Vector3(0,2,-13),Vector3(20,4,0.3)],[Vector3(0,2,13),Vector3(20,4,0.3)]]:
        _box(entry[0],entry[1],Color(0.15,0.18,0.22))
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-65,-25,0)
    light.light_energy = 1.6
    add_child(light)
    var env := WorldEnvironment.new()
    env.environment = Environment.new()
    env.environment.background_mode = Environment.BG_COLOR
    env.environment.background_color = Color(0.07,0.09,0.12)
    env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color = Color(0.75,0.8,0.9)
    env.environment.ambient_light_energy = 0.7
    add_child(env)
    var marker := Label3D.new()
    marker.text = "队友实操 · 无敌人安全训练场"
    marker.font = Ui.FONT_REG
    marker.position = Vector3(0,2.5,-10)
    marker.pixel_size = 0.006
    marker.font_size = 64
    add_child(marker)

func _box(at: Vector3, size: Vector3, color: Color) -> void:
    var body := StaticBody3D.new()
    body.position = at
    body.collision_layer = 1
    nav.add_child(body)
    var shape := CollisionShape3D.new()
    shape.shape = BoxShape3D.new()
    shape.shape.size = size
    body.add_child(shape)
    var visual := MeshInstance3D.new()
    visual.mesh = BoxMesh.new()
    visual.mesh.size = size
    visual.material_override = Effects.mat(color)
    body.add_child(visual)

func _ui() -> void:
    var ui := CanvasLayer.new()
    ui.layer = 60
    add_child(ui)
    prompt = Ui.label(ui,"",20,Ui.INK,Vector2(24,160),Vector2(1100,104),HORIZONTAL_ALIGNMENT_LEFT,false,2)
    prompt.vertical_alignment = VERTICAL_ALIGNMENT_TOP
    prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    prompt.add_theme_stylebox_override("normal",Ui.panel_style(Ui.PANEL_BG,Ui.PANEL_EDGE,2,12.0))
    panel = PanelContainer.new()
    panel.position = Vector2(220,90)
    panel.size = Vector2(840,470)
    panel.add_theme_stylebox_override("panel",Ui.panel_style(Ui.PANEL_BG,Ui.PANEL_EDGE,2,20.0))
    ui.add_child(panel)
    var col := VBoxContainer.new()
    col.add_theme_constant_override("separation",18)
    panel.add_child(col)
    title = Ui.label(col,"",26,Ui.GOLD,Vector2.ZERO,Vector2(800,45))
    text = Ui.label(col,"",20,Ui.INK,Vector2.ZERO,Vector2(800,170))
    text.custom_minimum_size = Vector2(800,170)
    text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    actions = VBoxContainer.new()
    actions.add_theme_constant_override("separation",10)
    col.add_child(actions)

func _modal(head: String, body: String) -> void:
    get_tree().paused = true
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
    panel.visible = true
    prompt.visible = false
    title.text = head
    text.text = body
    for child in actions.get_children():
        actions.remove_child(child)
        child.queue_free()

## 课程按钮的进度后缀（练过才显示；总览的另一半在各课开场/完成提示里）
func _count_suffix(lesson_id: String) -> String:
    var n := Progress.count(lesson_id)
    return "" if n == 0 else "　·　已完成 %d 次" % n


func _button(label: String, callback: Callable) -> void:
    var button := Ui.button(actions,label,17)
    button.custom_minimum_size = Vector2(800,44)
    button.pressed.connect(callback)

func start_practice() -> void:
    if not level_ready or failed: return
    lesson.begin(buddy,player)
    active = true
    resume_practice()

func resume_practice() -> void:
    panel.visible = false
    prompt.visible = true
    hud.visible = true
    get_tree().paused = false
    Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _command_changed(actor: Node, id: int, action: int, phase: String, reason: String) -> void:
    if active and not get_tree().paused:
        lesson.command_changed(actor,id,action,phase,reason)

func _physics_process(delta: float) -> void:
    if not active or get_tree().paused: return
    if player.is_dead or buddy.is_dead or buddy.is_downed:
        _failed()
        return
    lesson.observe(delta)
    var keys := {}
    for action in ["squad_hold","squad_follow","squad_area"]: keys[action] = GameState.bound_key_text(action)
    prompt.text = lesson.instruction(keys) + "\nWASD 移动；Esc 暂停 / 重练 / 返回。只检验安全场基本命令，不等于交战协同验收。"
    if lesson.done():
        active = false
        var times := Progress.bump("orders_basics_v1")
        _modal("队友基础命令练习完成　·　本课已完成 %d 次" % times,"已观察到正式队友在待命后留下、归队时实际走近，以及占区后守住原区域。\n不计入生涯；破门、投掷协同、收俘与实战尚未由本训练验证。")
        _button("重练基础命令（不补充库存）",start_practice)
        _button("返回训练选择",return_training)

func _unhandled_input(event: InputEvent) -> void:
    if not level_ready or failed or not active: return
    if event.is_action_pressed("ui_cancel"):
        get_viewport().set_input_as_handled()
        if get_tree().paused:
            resume_practice()
        else:
            _pause_practice()

func _pause_practice() -> void:
    _modal("队友训练暂停","保留当前进度；暂停时不推进计时。重练仅重置观察步骤，不传送角色、不补库存。")
    _button("继续训练",resume_practice)
    _button("重练基础命令（当前位置）",start_practice)
    _button("返回训练选择",return_training)

func _failed() -> void:
    if failed: return
    failed = true
    active = false
    _modal("队友训练中止","玩家死亡或队友失去行动能力；没有计为完成。重新进入会新建训练场。")
    _button("重新进入队友训练",func() -> void:
        get_tree().paused = false
        get_tree().reload_current_scene())
    _button("返回训练选择",return_training)

func return_training() -> void:
    get_tree().paused = false
    get_tree().change_scene_to_file("res://scenes/flow/training.tscn")

func start_door_training() -> void:
    get_tree().paused = false
    get_tree().change_scene_to_file("res://scenes/flow/training_buddy_door.tscn")
