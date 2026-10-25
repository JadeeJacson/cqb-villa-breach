extends "res://scripts/flow/training_buddy.gd"
## 驻守局实操（E 线模式教学第二课）：黄圈读表的规则本体，不是文案页。
## 站位判定用的是**生产的** `Objectives.inside_zone`（与正式守点局同一函数），
## 离圈不读表、回圈继续——这两个行为就是本课要练的规则本身。
## 无敌人无增援（增援应对是正式局的变数，准备页的规则讲过）；不写生涯；
## 进度记在 training_progress（RANGE lessonProgress 模式）。

const Progress := preload("res://scripts/flow/training_progress.gd")
const Objectives = preload("res://scripts/world/objectives.gd")
const LESSON_ID := "hold_basics_v1"
const ZONE_AT := Vector3(0, 0, -7.5)
const ZONE_R := 2.2
const NEED := 15.0             ## 教学读秒：正式局更长，规则相同

var held := 0.0
var done := false


func _ready() -> void:
    await super._ready()
    if not level_ready:
        return
    _ring()
    var done_times := Progress.count(LESSON_ID)
    _modal("驻守实操%s" % ("" if done_times == 0 else "　·　已完成 %d 次" % done_times),
        "规则本体两条：①站在黄色圈内，读秒才走；②离圈读秒立刻停，回圈接着走。\n\n正式守点局里圈外还有增援要应对——那是行动准备页的变数，\n本课的安全场里只有你和这个圈，先把「圈=读表」练成肌肉记忆。\n训练不写生涯；本课进度只记「完成过几次」。")
    _button("开始驻守实操", start_practice)
    _button("返回训练选择", return_training)


func _ring() -> void:
    var ring := MeshInstance3D.new()
    ring.name = "HoldZone"
    var mesh := CylinderMesh.new()
    mesh.top_radius = ZONE_R
    mesh.bottom_radius = ZONE_R
    mesh.height = 0.012
    ring.mesh = mesh
    ring.position = ZONE_AT + Vector3(0, 0.01, 0)
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.9, 0.75, 0.2, 0.8)
    mat.emission_enabled = true
    mat.emission = Color(0.7, 0.55, 0.1)
    mat.emission_energy_multiplier = 0.55
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    ring.material_override = mat
    add_child(ring)


func start_practice() -> void:
    if not level_ready or failed:
        return
    active = true
    resume_practice()
    _prompt_hold()


func _prompt_hold() -> void:
    if prompt != null:
        prompt.text = "站在黄色圈内读秒：%.0f / %.0f%s" % [held, NEED,
            "（离圈读秒停）" if held > 0.0 else ""]


func _physics_process(delta: float) -> void:
    if get_tree().paused:
        return
    if not active or done:
        return
    if player.is_dead:
        _failed()
        return
    # 生产的站位判定（与正式守点局同一函数，含同层/高差语义）
    var inside := Objectives.inside_zone(
        player.global_position, ZONE_AT, ZONE_R, -1)
    if inside:
        held += delta
    if prompt != null and Engine.get_physics_frames() % 12 == 0:
        _prompt_hold()
    if held >= NEED:
        done = true
        active = false
        var times := Progress.bump(LESSON_ID)
        _modal("驻守完成　·　本课已完成 %d 次" % times,
            "读表走满：进圈读、离圈停，回圈接——这条规则你已经练进手感了。\n正式守点局的其余变数（增援、交火、S/A 评级）在行动准备页。")
        _button("再练一次（重置场景）", func() -> void:
            get_tree().paused = false
            get_tree().reload_current_scene())
        _button("返回训练选择", return_training)


func _failed() -> void:
    failed = true
    active = false
    _modal("练习中断", "玩家倒下即中断；重练需新建场景。不写生涯。")
    _button("重置本课", func() -> void:
        get_tree().paused = false
        get_tree().reload_current_scene())
    _button("返回训练选择", return_training)
