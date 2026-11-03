extends StaticBody3D
## 绑在配电箱/货架上的炸药装置：读秒 + 按住 F 拆。突袭玩法的那根弦。
##
## 引爆**不自己写第二套爆炸伤害** —— 生成一枚 0.05s 引信的破片雷（Throwable），
## 让原有那一条路径负责范围伤害、致盲、抖动与音效（与 V3.4「AI 手雷必须复用 Throwable」同一条纪律）。
## 倒计时走法参照商场卡车的 `time_left` + `truck_timer` 信号那套：暂停时物理进程被树冻住，读秒自然跟着冻。
##
## 故意不注册 class_name（引用方 preload）：headless 跑回归时全局类表可能没更新，
## 新增一个全局类名会让老脚本在缓存重建前解析不到。
##
## 碰撞层与物证同一条（16）：射线打得着、人走得到、但谁也挡不住 ——
## 装置不是掩体，躲在它后面挡的是空气。

const Objectives = preload("res://scripts/world/objectives.gd")

enum Phase { IDLE, ARMED, DEFUSED, DETONATED }

var label := "炸药装置"
var phase := Phase.IDLE
var fuse_total := 150.0
var fuse_left := 150.0
var defuse_hold := 3.0          # 按住多久拆得掉（与上铐/割带/救队友同一类门槛）
var defuse_timer := 0.0
## 玩家此刻指着它吗（HUD 用它出提示；输入是装置自己收的，见 _tick_defuse_input）
var aimed := false

var _led: MeshInstance3D
var _blink := 0.0
var _tick_at := 0.0


func setup(at: Vector3, seconds: float, hold: float = 3.0) -> void:
    position = at
    fuse_total = seconds
    fuse_left = seconds
    defuse_hold = hold


func _ready() -> void:
    collision_layer = 16
    collision_mask = 0
    add_to_group("charges")
    _build_body()


func _build_body() -> void:
    var case_m := Effects.mat(Color(0.16, 0.15, 0.14), Color.BLACK, 0.7, 0.3)
    var tape := Effects.mat(Color(0.72, 0.66, 0.5), Color.BLACK, 0.9)
    var box := BoxMesh.new()
    box.size = Vector3(0.44, 0.26, 0.30)
    var body := MeshInstance3D.new()
    body.mesh = box
    body.material_override = case_m
    add_child(body)
    # 捆炸药的胶带给一眼"这不是配电箱"的轮廓
    for i in 2:
        var strap := BoxMesh.new()
        strap.size = Vector3(0.48, 0.05, 0.34)
        var s := MeshInstance3D.new()
        s.mesh = strap
        s.material_override = tape
        s.position = Vector3(0, 0.07 - float(i) * 0.14, 0)
        add_child(s)
    _led = MeshInstance3D.new()
    var led_mesh := SphereMesh.new()
    led_mesh.radius = 0.035
    led_mesh.height = 0.07
    _led.mesh = led_mesh
    _led.material_override = Effects.mat(Color(0.9, 0.1, 0.08), Color(2.6, 0.2, 0.1), 0.3, 0.6)
    _led.position = Vector3(0.16, 0.1, 0.16)
    # 没 arm 之前别亮：主菜单那台绕着房子转的相机会看见一颗红点在闪，玩家以为已经开计了
    _led.visible = false
    add_child(_led)


## 导演在开火前 arm：读秒才走（避免关卡一建好就在跑，主菜单上那台旋转相机看得到 LED 闪）
func arm(seconds: float) -> void:
    fuse_total = seconds
    fuse_left = seconds
    phase = Phase.ARMED


func _physics_process(delta: float) -> void:
    # 输入先收，再走读秒：最后一 tick 拆掉的话就不该再引爆一次
    _tick_defuse_input(delta)
    if phase != Phase.ARMED:
        return
    fuse_left -= delta
    # 闪得越来越快：最后 10 秒几乎常亮，玩家不用读数字也知道要出事
    var rate := 1.2 + clampf(1.0 - fuse_left / 20.0, 0.0, 1.0) * 6.0
    _blink += delta * rate
    if _led != null:
        _led.visible = fmod(_blink, 1.0) < 0.5
    EventBus.charge_timer.emit(maxf(fuse_left, 0.0))
    # 每秒一声滴：越接近终点 pitch 越高（音效复用 ui_click，不给 audio_manager 添新条目）
    if fuse_left <= _tick_at:
        _tick_at = fuse_left - 1.0
        AudioManager.play_2d("ui_click", -12.0, 1.0 + clampf(1.0 - fuse_left / 30.0, 0.0, 0.6))
    if fuse_left <= 0.0:
        _detonate()


## 拆弹的输入由装置自己收 —— 不改 player.gd：并行 agent 正在那上面加三把新枪，
## 两个 agent 往同一条交互链里插分支，谁后写谁覆盖。
## 判定口径抄 Player._best_in_range / _evidence_aimed：2.4m 内 + 视线锥 0.55 + 中间没有墙/门板挡着，
## 松手或准心移开就从头再来（与上铐 / 割带 / 救队友同一条手感）。
func _tick_defuse_input(delta: float) -> void:
    aimed = false
    if phase != Phase.ARMED:
        defuse_timer = 0.0
        return
    var p := get_tree().get_first_node_in_group("player") as Node3D
    if p == null or bool(p.get("is_dead")):
        defuse_timer = 0.0
        return
    var cam := p.get("cam") as Camera3D
    if cam == null:
        defuse_timer = 0.0
        return
    var eye := cam.global_position
    var body := global_position + Vector3.UP * 0.15
    var to := body - eye
    var d := to.length()
    if d > 2.4 or d < 0.2:
        defuse_timer = 0.0
        return
    if to.normalized().dot(-cam.global_transform.basis.z) < 0.55:
        defuse_timer = 0.0
        return
    var q := PhysicsRayQueryParameters3D.create(eye, body, 1 | 4)
    var hit := get_world_3d().direct_space_state.intersect_ray(q)
    if not hit.is_empty() and (hit["position"] as Vector3).distance_to(eye) < d - 0.25:
        defuse_timer = 0.0
        return
    aimed = true
    if not Input.is_action_pressed("interact"):
        defuse_timer = 0.0
        return
    tick_defuse(delta)


## 按住 F 拆：与 player.gd 的上铐/割带/救援同一个节奏 —— 松手从头来
func tick_defuse(delta: float) -> bool:
    if phase != Phase.ARMED:
        return false
    defuse_timer += delta
    if not Objectives.defuse_done(defuse_timer, defuse_hold):
        return false
    phase = Phase.DEFUSED
    defuse_timer = 0.0
    if _led != null:
        _led.visible = false
    AudioManager.play_3d("reload_slide", global_position, -8.0, 0.8)
    EventBus.charge_defused.emit(self)
    return true


func cancel_defuse() -> void:
    defuse_timer = 0.0


func _detonate() -> void:
    phase = Phase.DETONATED
    var pos := global_position + Vector3(0, 0.12, 0)
    # 唯一一条爆炸伤害路径：破片雷本体，引信压到 0.05s（走 Throwable.setup
    # 正式入口，不再戳写 _fuse 私有字段）
    var g := preload("res://scripts/weapons/throwable.gd").new()
    g.setup("frag", 0.05)
    g.launch_dir = Vector3.ZERO
    get_parent().add_child(g)
    g.position = pos
    EventBus.charge_detonated.emit(pos)
    queue_free()


func defuse_frac() -> float:
    if defuse_hold <= 0.0:
        return 0.0
    return clampf(defuse_timer / defuse_hold, 0.0, 1.0)
