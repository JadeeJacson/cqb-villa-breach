extends SceneTree
## 用真挂钟的三根针量走时；手动喂钟表时间，测试不等墙上过一秒。
const Wall := preload("res://scripts/props/prop_wall.gd")
const ClockFx := preload("res://scripts/props/prop_clock_fx.gd")

var checks := 0
var failed := 0


func _initialize() -> void:
    _run.call_deferred()


func _ok(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
    print("  OK   " if value else "[FAIL] ", label)


func _angle_at(fx: ClockFx, sec: float) -> float:
    fx._apply_time(sec)
    return fposmod(-rad_to_deg(fx.second.rotation.z), 360.0)


func _near_degrees(a: float, b: float) -> bool:
    return absf(wrapf(a - b, -180.0, 180.0)) < 0.002


func _run() -> void:
    var clock := Wall.clock_wall({})
    root.add_child(clock)
    var fx := clock.get_node("ClockFx") as ClockFx
    fx.set_process(false)
    var start := _angle_at(fx, 4.0)
    var middle := _angle_at(fx, 4.04)
    var peak := _angle_at(fx, 4.07)
    var settling := _angle_at(fx, 4.13)
    var rest := _angle_at(fx, 4.20)
    _ok(_near_degrees(start, 18.0), "新一步从上一刻度起步，没有跳切")
    _ok(middle > start and middle < 24.0, "快速推进有可见的中间姿态")
    _ok(peak > 24.0 and peak <= 24.61, "越过目标不超过设定的一成格距")
    _ok(settling < peak and settling > 24.0, "越位后回弹")
    _ok(_near_degrees(rest, 24.0), "回弹收在刻度上")
    _ok(_near_degrees(_angle_at(fx, 4.95), rest), "其余时间停驻，不漂移")
    _ok(_near_degrees(_angle_at(fx, 5.0), rest), "下一拍开始前保持连续")
    _ok(_near_degrees(_angle_at(fx, 60.0), 354.0) and _near_degrees(_angle_at(fx, 60.2), 0.0),
        "59 到 0 跨圈时保持正常步距")
    _ok(_near_degrees(_angle_at(fx, 86404.07), peak), "长时运行与短时采样的姿态一致")
    _ok(_near_degrees(_angle_at(fx, 0.04), 0.0), "启动时秒针在零刻度，不从前一圈倒退")
    fx.tick_sweep = 0.0
    _ok(_near_degrees(_angle_at(fx, 4.07), 24.0), "关掉回弹仍能准确进位")
    fx._apply_time(60.0)
    _ok(_near_degrees(-rad_to_deg(fx.minute.rotation.z), 60.0) and
        _near_degrees(-rad_to_deg(fx.hour.rotation.z), 305.0), "10:10 的分针、时针按原时基走时")
    print("[CLOCK-MOTION] checks=%d failed=%d" % [checks, failed])
    quit(0 if failed == 0 else 1)
