extends Node
## 挂钟的针：时针/分针/秒针各自绕自己的 pivot 转，秒针**一跳一跳**（不是平滑扫）。
## 时间来源用 Time.get_ticks_msec()，起点写死 10:09（别墅的行动时刻），倍率可调。
## 不抽全局 randf()：这一层的抖动全部来自 hash(实例 id)。

var hour: Node3D = null
var minute: Node3D = null
var second: Node3D = null
var rate := 1.0
var tick_sweep := 0.10          # 秒针越过一格之后的回弹量
var start_min := 9.0 + 10.0 * 60.0

var _last_step := -1


func _process(_delta: float) -> void:
    var secs := float(Time.get_ticks_msec()) / 1000.0 * rate
    var mins_total := start_min + secs / 60.0
    if second != null:
        var step := floorf(secs)
        var over := secs - step                     # 0..1：这一秒内的进度
        # 撞到一格后往前冲一点再弹回，机械秒针就是这个味道
        var ang := step / 60.0 * TAU + over / 60.0 * TAU * tick_sweep
        if _last_step != int(step):
            _last_step = int(step)
        second.rotation.z = -ang
    if minute != null:
        minute.rotation.z = -fposmod(mins_total, 60.0) / 60.0 * TAU
    if hour != null:
        hour.rotation.z = -fposmod(mins_total / 60.0, 12.0) / 12.0 * TAU


## 给实验场与回归读：此刻秒针指到第几格（0..59）
func second_tick() -> int:
    var secs := float(Time.get_ticks_msec()) / 1000.0 * rate
    return int(floorf(secs)) % 60
