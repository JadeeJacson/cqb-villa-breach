extends "res://scripts/flow/training_buddy.gd"
## Separate live door exercise. No enemies/hostages or combat certification.
const DoorLesson = preload("res://scripts/flow/training_buddy_door_lesson.gd")
var training_door: Door
var reset_pending := false

func _ready() -> void:
    lesson = DoorLesson.new()
    await super._ready()
    if not level_ready: return
    buddy.projectile_released.connect(_released)
    _modal("队友破门与投掷 / 独立实操","使用正式队友、门与投掷实体，练习破门、开缝闪光与开缝破片。指令接受不是完成，需实际执行并等待真实起爆。\n无敌人/人质，新场景初始化库存；不写入生涯。破片有真实危险，留在门外远处。开始/重练只正常关门，不传送、不补库存；不认证上铐或实战协同。")
    _button("开始破门与投掷实操",start_practice)
    _button("返回基础队友训练",return_basic)
    _button("返回训练选择",return_training)

func _world() -> void:
    super._world()
    # 1.4m real opening, solid walls on either side; layer4 leaf stays dynamic.
    _box(Vector3(-5.35,2,-2),Vector3(9.3,4,0.3),Color(0.19,0.22,0.25))
    _box(Vector3(5.35,2,-2),Vector3(9.3,4,0.3),Color(0.19,0.22,0.25))
    _box(Vector3(0,3.1,-2),Vector3(1.4,1.8,0.3),Color(0.19,0.22,0.25))
    training_door = Door.create(self,Vector3(-0.7,0,-2),1.4,0)
    training_door.process_mode = Node.PROCESS_MODE_PAUSABLE
    lesson.door = training_door

func start_practice() -> void:
    if not level_ready or failed: return
    reset_pending = false
    training_door.close_door()
    super.start_practice()

func _released(item: Throwable) -> void:
    if active and not get_tree().paused and lesson.released(item):
        item.detonated.connect(_detonated,CONNECT_ONE_SHOT)

func _detonated(item: Throwable) -> void:
    if active and not get_tree().paused: lesson.detonated(item)

func _prepare_throws() -> void:
    # Explicit training reset; not presented as a player/buddy achievement.
    training_door.close_door()
    reset_pending = true
    resume_practice()

func _physics_process(_delta: float) -> void:
    if not active or get_tree().paused: return
    if player.is_dead or buddy.is_dead or buddy.is_downed:
        _failed()
        return
    if reset_pending and lesson.begin_throws(): reset_pending = false
    var keys := {}
    for action in ["squad_breach","squad_flash","squad_frag"]: keys[action] = GameState.bound_key_text(action)
    prompt.text = lesson.instruction(keys) + "\nWASD 移动；Esc 暂停/重练/返回；勿靠近破片。库存不足需重新进入新场景。"
    if lesson.step == 1 and not reset_pending:
        _modal("破门实操完成 / 投掷准备","已观察到正式队友实际打开训练门。下一项会正常关闭此门，再使用同一队友的现有库存练习。\n不会传送、补给或复活。关闭门不是队友投掷的完成证据；必须真实出手和起爆。请留在门外远处。")
        _button("关闭训练门 · 继续开缝投掷",_prepare_throws)
        _button("返回基础队友训练",return_basic)
        _button("返回训练选择",return_training)
    elif lesson.done():
        active = false
        var times := Progress.bump("door_basics_v1")
        _modal("队友破门与投掷练习完成　·　本课已完成 %d 次" % times,"正式队友已打开门，并用自身库存完成闪光与破片的真实开缝投掷；已等待两枚实体实际起爆。\n不写生涯；没有验证人质附近拒投、战斗遮挡、上铐或完整实战协同。")
        _button("重练（正常关门，不补库存）",start_practice)
        _button("返回基础队友训练",return_basic)
        _button("返回训练选择",return_training)

func return_basic() -> void:
    get_tree().paused = false
    get_tree().change_scene_to_file("res://scenes/flow/training_buddy.tscn")

func _pause_practice() -> void:
    _modal("队友破门投掷暂停","保留当前进度；暂停冻结导航、门与引信。重练会正常关闭训练门并重置观察步骤，不传送角色、不补充库存。")
    _button("继续训练",resume_practice)
    _button("重练（正常关门，不补库存）",start_practice)
    _button("返回训练选择",return_training)
