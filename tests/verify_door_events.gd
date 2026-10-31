extends Node3D
## door-interaction 3.1 事件总线契约：门动作 → EventBus 四条门信号，一一对应、
## 既有开度守卫挡住重复发射；文案映射（3.4）一并验。
## 驱动姿势：门体 _physics_process 关掉（动画不走），用 restore_to 同步摆开度
## ——守卫读的就是 _a，摆到位再动作才能测「守卫挡重复」而不是测动画。
## 跑法：run_regression --suites door_events；完成标记 [DOOR-EVENTS]。

var checks := 0
var failures := 0

var n_nudged := 0
var n_opened := 0
var n_closed := 0
var n_kicked := 0

func _ok(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failures += 1
    print("  OK   " if value else "[FAIL] ", label)

func _ready() -> void:
    _run.call_deferred()

func _run() -> void:
    EventBus.door_nudged.connect(func(_d: Node) -> void: n_nudged += 1)
    EventBus.door_opened.connect(func(_d: Node) -> void: n_opened += 1)
    EventBus.door_closed.connect(func(_d: Node) -> void: n_closed += 1)
    EventBus.door_kicked.connect(func(_d: Node) -> void: n_kicked += 1)

    var frame := Node3D.new()
    frame.position = Vector3(18, 0.5, 6)
    add_child(frame)
    var door := Door.create(frame, frame.to_global(Vector3(2, 0, 3.475)), 1.05, -PI * 0.5)
    door.set_physics_process(false)      # 只走显式动作 + restore_to 摆状态

    # 点按开缝 → nudged；已到缝开度再点，开度守卫挡住不重发
    door.crack_open(frame.global_position)
    _ok(n_nudged == 1, "crack_open 发 door_nudged 一次（%d）" % n_nudged)
    door.restore_to(door.global_position, Door.CRACK_ANGLE, 1)
    door.crack_open(frame.global_position)
    _ok(n_nudged == 1, "已到缝开度再 crack_open 不重发（%d）" % n_nudged)

    # 按住开到底 → opened；点按关闭 → closed
    door.hold_open()
    _ok(n_opened == 1, "hold_open 发 door_opened（%d）" % n_opened)
    door.close_door()
    _ok(n_closed == 1, "close_door 发 door_closed（%d）" % n_closed)

    # 未锁门踹门 → kicked + opened（踹开本来就是「开到底」）
    door.kick(frame.global_position)
    _ok(n_kicked == 1 and n_opened == 2, "kick 发 door_kicked + door_opened（%d/%d）" % [n_kicked, n_opened])
    # 已开到底再踹：无动作也不发（踹一扇敞开的门不是门事件）
    door.restore_to(door.global_position, Door.FULL_ANGLE, 1)
    door.kick(frame.global_position)
    _ok(n_kicked == 1, "全开的门 kick 静默（%d）" % n_kicked)

    # AI 推开 / AI 带上：一对 closed/open；已开再 ai_open 不重发
    door.restore_to(door.global_position, Door.CRACK_ANGLE, 1)
    door.ai_open(frame.global_position)
    _ok(n_opened == 3, "ai_open 发 door_opened（%d）" % n_opened)
    door.restore_to(door.global_position, Door.FULL_ANGLE, 1)
    door.ai_open(frame.global_position)
    _ok(n_opened == 3, "已开的门再 ai_open 不重发（%d）" % n_opened)
    door.restore_to(door.global_position, Door.CRACK_ANGLE, 1)
    door.ai_close()
    _ok(n_closed == 2, "ai_close 发 door_closed（%d）" % n_closed)

    # 锁门：crack_open 静默拒绝；kick 每脚必发 kicked。踹没踹开是 RNG（KICK_ODDS），
    # 开了会多发一次 opened——**不进契约**，后续断言一律取增量，别把运气写成账。
    var locked_door := Door.create(frame, frame.to_global(Vector3(2, 0, 5.475)), 1.05, -PI * 0.5)
    locked_door.set_physics_process(false)
    locked_door.locked = true
    locked_door.crack_open(frame.global_position)
    _ok(n_nudged == 1 and n_opened == 3, "锁门 crack_open 静默拒绝不发开类事件（%d/%d）" % [n_nudged, n_opened])
    var k_before: int = n_kicked
    locked_door.kick(frame.global_position)
    _ok(n_kicked == k_before + 1, "锁门 kick 必发 door_kicked（%d）" % n_kicked)

    # 霰弹破锁：kicked + opened 各一次（无 RNG，确定性路径）——断言取增量
    var breach_door := Door.create(frame, frame.to_global(Vector3(2, 0, 7.475)), 1.05, -PI * 0.5)
    breach_door.set_physics_process(false)
    breach_door.locked = true
    var k2: int = n_kicked
    var o2: int = n_opened
    breach_door.breach()
    _ok(n_kicked == k2 + 1 and n_opened == o2 + 1, "breach 发 door_kicked + door_opened 各一次")

    # 3.4 文案映射：纯函数直接喂状态
    _ok(HUD.door_hint_text(true, true) == "门上着锁 · [V] 踹开", "锁门提示引导踹门而不是骗人按 F")
    _ok(HUD.door_hint_text(false, true) == "开缝 [F] · 拉向自己 [Ctrl+F]", "关着的门提示开缝与拉向自己")
    _ok(HUD.door_hint_text(false, false) == "按住 F 前后走推拉 · 点按 [F] 关门", "开着的门提示按住推拉与关门")

    print("[DOOR-EVENTS] checks=%d failed=%d" % [checks, failures])
    AudioManager.request_quit(failures)
