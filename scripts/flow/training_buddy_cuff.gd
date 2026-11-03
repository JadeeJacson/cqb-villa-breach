extends "res://scripts/flow/training_buddy.gd"
## Authored surrendered role, autonomous hostility explicitly disabled.
## Only a fresh real Buddy CUFF command + actual Enemy.arrest can graduate.
var prisoner: Enemy
var command_id := -1
var arrest_seen := false
var cuff_complete := false
var command_complete := false
var start_at := Vector3.ZERO

func _ready() -> void:
    await super._ready()
    if not level_ready: return
    prisoner = Enemy.new(); prisoner.name = "SurrenderedTrainingRole"
    prisoner.position = Vector3(2.8,0,-4)
    add_child(prisoner)
    prisoner.process_mode = Node.PROCESS_MODE_PAUSABLE
    prisoner._surrender()
    prisoner.set_physics_process(false)
    EventBus.enemy_arrested.connect(_arrested)
    _modal("队友上铐 / 收俘实操","训练角色已预先投降并关闭自主敌对 AI；本练习不教如何逼降或应对反水。\n使用正式队友、导航与 Enemy.arrest：对准队友下令，等他走到嫌犯身边并持续上铐，最终完成收俘。只接令不算完成；不写生涯。重练需新建场景，不会悄悄解除手铐。")
    _button("开始上铐实操",start_practice)
    _button("返回基础队友训练",return_basic)
    _button("返回训练选择",return_training)

func start_practice() -> void:
    if not level_ready or failed or not is_instance_valid(prisoner) or prisoner.state != Enemy.State.SURRENDER: return
    command_id = -1; arrest_seen = false; cuff_complete = false; command_complete = false
    active = true; start_at = buddy.global_position
    resume_practice()

func _command_changed(actor: Node, id: int, action: int, phase: String, _reason: String) -> void:
    if not active or get_tree().paused or actor != buddy: return
    if phase == "executing" and action == Buddy.Order.CUFF:
        command_id = id; arrest_seen = false
    elif id == command_id:
        if phase in ["failed","cancelled"]: command_id = -1; arrest_seen = false
        elif phase == "completed" and arrest_seen and prisoner.state == Enemy.State.ARRESTED:
            command_complete = true

func _arrested(actor: Node) -> void:
    if active and not get_tree().paused and actor == prisoner and command_id == buddy.command_id and buddy.command_action == Buddy.Order.CUFF and buddy.command_phase == "executing" and prisoner.state == Enemy.State.ARRESTED:
        arrest_seen = true

func _physics_process(delta: float) -> void:
    if get_tree().paused: return
    # Production presentation advances while only the role's autonomous AI is disabled.
    if is_instance_valid(prisoner): prisoner._update_rig(delta)
    if not active: return
    if player.is_dead or buddy.is_dead or buddy.is_downed or prisoner.state == Enemy.State.DEAD:
        _failed(); return
    prompt.text = "收俘 1/1 · 对准队友按 %s；等他真实走近、持续上铐并报告完成。\nEsc 暂停 / 返回；已投降不等于已上铐。本场不验证逼降或交战协同。" % GameState.bound_key_text("squad_cuff")
    if command_complete and prisoner._rig.restraint.phase() == "cuffed_hold":
        cuff_complete = true
    if cuff_complete:
        active = false
        var times := Progress.bump("cuff_basics_v1")
        _modal("队友上铐练习完成　·　本课已完成 %d 次" % times,"已收到此队友当前收俘命令完成，并观察到此训练角色通过正式上铐机制进入已拘捕状态。\n不计生涯；逼降、反水、人质附近作战和实战协同不属于本练习。")
        _button("新建场景重练（重新初始化）",reload_training)
        _button("返回基础队友训练",return_basic)
        _button("返回训练选择",return_training)

func _pause_practice() -> void:
    _modal("上铐训练暂停","当前进度保留；暂停冻结队友导航和真实上铐计时。重练会明确新建场景，不在原场景解除手铐或重置角色。")
    _button("继续训练",resume_practice)
    _button("新建场景重练",reload_training)
    _button("返回训练选择",return_training)

func reload_training() -> void:
    get_tree().paused = false
    get_tree().reload_current_scene()

func return_basic() -> void:
    get_tree().paused = false
    get_tree().change_scene_to_file("res://scenes/flow/training_buddy.tscn")
