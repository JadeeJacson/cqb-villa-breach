extends Node
## 挂钟的针：时针/分针/秒针各自绕自己的 pivot 转，秒针**一跳一跳**（不是平滑扫）。
## 时间来源用 Time.get_ticks_msec()，起点写死 10:09（别墅的行动时刻），倍率可调。
## 秒针由绝对时间采样；各钟走时一致，不抽全局随机数，也不逐帧累积误差。

var hour: Node3D = null
var minute: Node3D = null
var second: Node3D = null
var rate := 1.0
var tick_sweep := 0.10          # 秒针越过一格之后的回弹量
var start_min := 9.0 + 10.0 * 60.0

## 秒针的一拍：先越位，再回弹，之后保持在整格；时间单位是钟表秒。
const STEP_PEAK := 0.07
const STEP_SETTLED := 0.18


func _enter_tree() -> void:
    # Decorative clocks share the engine's monotonic time. Sample before the
    # first draw, and again after reparenting/re-entry, not a frame later.
    _apply_time(_sample_seconds())


func _sample_seconds() -> float:
    return float(Time.get_ticks_msec()) / 1000.0 * rate


func _process(_delta: float) -> void:
    _apply_time(_sample_seconds())


func _apply_time(secs: float) -> void:
    var mins_total := start_min + secs / 60.0
    if second != null:
        second.rotation.z = -fposmod(_second_position(secs), 60.0) * (TAU / 60.0)
    if minute != null:
        minute.rotation.z = -fposmod(mins_total, 60.0) / 60.0 * TAU
    if hour != null:
        hour.rotation.z = -fposmod(mins_total / 60.0, 12.0) / 12.0 * TAU


## 单位是钟面上的「格」。只从时间取样：掉帧不会错过某次启动，
## 12 点的跨圈也不在欧拉角两端之间倒着插值。
func _second_position(secs: float) -> float:
    if secs >= 0.0 and secs < 1.0:
        return 0.0  # 刚启动时本来就停在 0，不必从上一圈拨过来。
    var step := floorf(secs)
    var phase := secs - step
    var overshoot := maxf(tick_sweep, 0.0)
    if phase < STEP_PEAK:
        return lerpf(step - 1.0, step + overshoot, smoothstep(0.0, STEP_PEAK, phase))
    if phase < STEP_SETTLED:
        return lerpf(step + overshoot, step, smoothstep(STEP_PEAK, STEP_SETTLED, phase))
    return step


## 给实验场与回归读：此刻秒针指到第几格（0..59）
func second_tick() -> int:
    var secs := _sample_seconds()
    return int(floorf(secs)) % 60
