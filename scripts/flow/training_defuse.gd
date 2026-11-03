extends "res://scripts/flow/training_buddy.gd"
## 拆弹局实操（E 线模式教学第三课）：读条拆除 + 收证，突袭玩法的胜负条件本体。
## 全生产机制：真实的 Charge（装置自收 F 读条——与正式局同一份 _tick_defuse_input，
## 含 2.4m/瞄准角/遮挡射线门槛）+ 真实的 Evidence（瞄准按 F 收取）。
## 毕业条件与正式突袭局一字不差：只拆弹或只收证都不算完成。
## 无敌人；引信是真的（40s，够从容拆完但拖不得）——引爆即中断，重练重置。
## 不写生涯；进度记 training_progress（RANGE lessonProgress 模式）。

const Progress := preload("res://scripts/flow/training_progress.gd")
const Charge := preload("res://scripts/world/charge.gd")
const LESSON_ID := "defuse_basics_v1"
const CHARGE_AT := Vector3(2.6, 0.9, -5.0)
const FUSE := 40.0
const HOLD := 3.0

var charge: Node
var evidence: Array = []
var taken := 0
var defused := false
var done := false


func _ready() -> void:
    await super._ready()
    if not level_ready:
        return
    charge = Charge.new()
    charge.name = "DefuseTrainingCharge"
    add_child(charge)
    charge.setup(CHARGE_AT + Vector3(0, 0.9, 0), FUSE, HOLD)
    charge.arm(FUSE)
    for i in 2:
        var ev: Node = preload("res://scripts/world/evidence.gd").new()
        ev.name = "Evidence_%d" % i
        add_child(ev)
        ev.setup(["线人笔记本", "转账记录"][i], Vector3(-2.2 + i * 0.35, 0.78, -4.2))
        evidence.append(ev)
    EventBus.charge_defused.connect(_on_defused)
    EventBus.evidence_taken.connect(_on_taken)
    # player_died → _failed 已由基座连接，这里不重复连
    var done_times := Progress.count(LESSON_ID)
    _modal("拆弹实操%s" % ("" if done_times == 0 else "　·　已完成 %d 次" % done_times),
        "突袭局的胜负条件本体，两样缺一不可：\n①走到装置前 2.4m 内、瞄准它，按住 F 走完读条（松手从头来）；\n②桌上两件物证，瞄准按 F 收取。\n引信是真的：拖过 40 秒装置引爆，练习中断重练。\n正式局里还有守装置的嫌犯——那是行动准备页的变数。训练不写生涯。")
    _button("开始拆弹实操", start_practice)
    _button("返回训练选择", return_training)


func start_practice() -> void:
    if not level_ready or failed:
        return
    active = true
    resume_practice()
    _prompt_refresh()


func _prompt_refresh() -> void:
    if prompt == null or charge == null:
        return
    var phase: int = charge.get("phase")
    if phase == 3:            # Charge.Phase.DETONATED
        _prompt_set("装置已引爆——重练一次")
    elif phase == 2:          # Charge.Phase.DEFUSED
        _prompt_set("②装置已拆除。收齐桌上物证：%d/2" % taken)
    elif int(charge.get("aimed")):
        _prompt_set("①按住 F 拆除……读条 %d%%" % int(float(charge.get("defuse_timer")) / HOLD * 100.0))
    else:
        _prompt_set("①靠近装置（2.4m 内）并瞄准它，按住 F 拆除")


func _prompt_set(text: String) -> void:
    if prompt != null:
        prompt.text = text


func _on_defused(_c: Node) -> void:
    if not active:
        return
    defused = true
    _prompt_refresh()


func _on_taken(_e: Node) -> void:
    if not active:
        return
    taken += 1
    _prompt_refresh()


func _physics_process(delta: float) -> void:
    if get_tree().paused:
        return
    if not active or done:
        return
    if player.is_dead:
        _failed()
        return
    if Engine.get_physics_frames() % 12 == 0:
        _prompt_refresh()
    # 毕业条件＝完整走一遍全套动作（拆弹 + 收证）；正式局 2026-11-01 起拆弹即收工、物证选收，
    # 训练课仍要求两样齐 —— 练的是全套手感，不是收工门槛。
    if defused and taken >= evidence.size():
        done = true
        active = false
        var times := Progress.bump(LESSON_ID)
        _modal("拆弹完成　·　本课已完成 %d 次" % times,
            "读条拆除 + 收齐物证：突袭局的全套动作你已经走了一遍。\n正式局里拆掉装置就收工、物证选收；变数是守装置的嫌犯与读秒压力——行动准备页与安全场之外的实战课。")
        _button("再练一次（重置场景）", func() -> void:
            get_tree().paused = false
            get_tree().reload_current_scene())
        _button("返回训练选择", return_training)


func _failed() -> void:
    if failed:
        return
    failed = true
    active = false
    var blown: bool = charge != null and int(charge.get("phase")) == 3
    _modal("练习中断", ("装置引爆——引信是真的，拆弹要赶在它前面。" if blown else "玩家倒下即中断。") + "重练需新建场景，不写生涯。")
    _button("重置本课", func() -> void:
        get_tree().paused = false
        get_tree().reload_current_scene())
    _button("返回训练选择", return_training)
