extends "res://scripts/flow/training_buddy.gd"
## 护送人质实操（E 线模式教学第一课）：真实的扶起、跟随与撤离，不是文案页。
## 只用生产机制：Hostage TIED→rescue()（按住交互键扶起，保留背铐）→ 8m 跟随 →
## order_evac 到绿色撤离圈 → hostage_evacuated 毕业。无敌人、不写生涯；
## 进度记在 training_progress（RANGE 的 lessonProgress 模式），重练随时可以。
##
## 本课不教：交火中护送（训练场无敌人）、人质死亡处理（误伤即砸的规则在
## briefing 准备页讲过）。

const Hostage := preload("res://scripts/ai/hostage.gd")
const Progress := preload("res://scripts/flow/training_progress.gd")
const LESSON_ID := "escort_basics_v1"
const RING_AT := Vector3(0, 0, -7.5)
const RING_R := 1.6

var hostage: Hostage
var ring: MeshInstance3D
var started := false
var evac_ordered := false
var done := false


func _ready() -> void:
    await super._ready()
    if not level_ready:
        return
    hostage = Hostage.new()
    hostage.name = "EscortTrainingHostage"
    hostage.position = Vector3(2.8, 0, -4)
    add_child(hostage)
    hostage.process_mode = Node.PROCESS_MODE_PAUSABLE
    _ring()
    EventBus.hostage_rescued.connect(_rescued)
    EventBus.hostage_evacuated.connect(_arrived)
    var done_times := Progress.count(LESSON_ID)
    _modal("护送人质实操%s" % ("" if done_times == 0 else "　·　已完成 %d 次" % done_times),
        "三步，全部是正式机制：①走到背铐人质身边，按住交互键（F）扶起——保留背铐；\n②扶起后他只在你 8m 内迈步，走远了他就停——贴着他走；\n③把他带到绿色撤离圈，人踏进圈算送达。\n训练不写生涯；本课进度只记「完成过几次」。重练随时可以。")
    _button("开始护送实操", start_practice)
    _button("返回训练选择", return_training)


## 撤离圈：与生产撤离同义的绿色环（视觉参考 villa 的撤离圈样式，独立绘制）
func _ring() -> void:
    ring = MeshInstance3D.new()
    ring.name = "ExfilRing"
    var mesh := CylinderMesh.new()
    mesh.top_radius = RING_R
    mesh.bottom_radius = RING_R
    mesh.height = 0.012
    ring.mesh = mesh
    ring.position = RING_AT + Vector3(0, 0.01, 0)
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.25, 0.85, 0.4, 0.85)
    mat.emission_enabled = true
    mat.emission = Color(0.15, 0.6, 0.25)
    mat.emission_energy_multiplier = 0.6
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    ring.material_override = mat
    add_child(ring)


func start_practice() -> void:
    if not level_ready or failed or not is_instance_valid(hostage) or hostage.state != Hostage.State.TIED:
        return
    started = true
    active = true
    resume_practice()
    _prompt_set("①按住交互键（F）扶起背铐人质")


func _rescued(h: Hostage) -> void:
    if not started or get_tree().paused or h != hostage:
        return
    _prompt_set("②人质已扶起（保留背铐）。他只在你 8m 内迈步——贴着他走")


func _prompt_set(text: String) -> void:
    if prompt != null:
        prompt.text = text


func _arrived(h: Hostage) -> void:
    if not started or done or h != hostage:
        return
    done = true
    active = false
    var times := Progress.bump(LESSON_ID)
    _modal("护送完成　·　本课已完成 %d 次" % times,
        "人质送达撤离圈：扶起、跟随、送达三段全部走的是正式机制。\n正式局里这段路的变数是交火与人质死亡（误伤即任务失败）——\n那是行动准备页的规则，本课只练护送本身。")
    _button("再练一次（重置场景）", func() -> void:
        get_tree().paused = false
        get_tree().reload_current_scene())
    _button("返回训练选择", return_training)


func _physics_process(delta: float) -> void:
    if get_tree().paused:
        return
    # 人质的姿态由它自己的 _physics_process/导航驱动（Hostage 没有 _update_rig——
    # 那是 Enemy 的方法，cuff 场景的囚犯是 Enemy 才需要手动推）。
    if not active or done:
        return
    if player.is_dead:
        _failed()
        return
    # 扶起完成 → 下达撤离指令（生产 API：人质只跟玩家 8m 内的步子走向圈心）
    if not evac_ordered and is_instance_valid(hostage) and hostage.state == Hostage.State.RESCUED:
        evac_ordered = true
        hostage.order_evac(RING_AT, RING_R)
        _prompt_set("③带他进绿色撤离圈")


func _failed() -> void:
    failed = true
    active = false
    _modal("练习中断", "玩家倒下即中断；重练需新建场景。人质与进度都不写生涯。")
    _button("重置本课", func() -> void:
        get_tree().paused = false
        get_tree().reload_current_scene())
    _button("返回训练选择", return_training)
