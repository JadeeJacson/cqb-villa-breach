extends RefCounted
## --perf 诊断口（第二张读数表）：把「physics 段 16-24ms 到底是谁的」变成一行数。
##
## 为什么要它：ui/perf_probe.gd 的 TIME_PHYSICS_PROCESS 只有总账，分不出
## 敌人状态机、rig、门流量、世界网各占几毫秒。这里按调用点打点，每 5 秒把
## 「每面墙时钟累计多少毫秒」打进日志 —— 除数是真实时间不是 tick 数，
## 所以 60Hz 满负荷时每项的理论上限都是 1000ms/s，直接和 16.7ms/tick 对账。
##
## 用法：enter(tag) 在函数第一行，leave(tag) 在每个 return 前和函数末尾各一行
## （leave 对已关闭的 tag 是空操作，所以多插一行也不会错账）。只在 --perf 时记数：
## 未开时的成本是一次静态布尔判断，不进正常游玩的热路径。

static var enabled := false
static var _checked := false
static var _us := {}          # tag -> 本窗口累计微秒
static var _open := {}        # tag -> 进入时刻（0 = 未在计时）
static var _printed_ms := 0
static var _window_ms := 0    # 本窗口起点，用于把累计换算成真正的 ms/s


static func enter(tag: String) -> void:
    if not _checked:
        _checked = true
        enabled = "--perf" in OS.get_cmdline_user_args()
    if enabled:
        _open[tag] = Time.get_ticks_usec()


static func leave(tag: String) -> void:
    if not enabled:
        return
    var t: int = _open.get(tag, 0)
    if t == 0:
        return
    _us[tag] = int(_us.get(tag, 0)) + (Time.get_ticks_usec() - t)
    _open[tag] = 0
    var now := Time.get_ticks_msec()
    if now - _printed_ms >= 5000:
        _flush(now)


static func _flush(now: int) -> void:
    var span := maxf(1.0, float(now - _window_ms) * 0.001)
    var parts := PackedStringArray()
    var total := 0
    for tag in _us:
        parts.append("%s %.0fms/s" % [tag, float(_us[tag]) * 0.001 / span])
        total += int(_us[tag])
    if parts.is_empty():
        return
    print("[PHYSPROBE] %.0fs窗: " % span + " | ".join(parts) + (" | 合计 %.0fms/s" % (float(total) * 0.001 / span)))
    _us.clear()
    _printed_ms = now
    _window_ms = now
