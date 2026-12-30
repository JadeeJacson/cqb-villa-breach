extends "res://scripts/ai/villa_mission_buddy.gd"
## The generic FOLLOW offset may project off a narrow stair onto the floor below.
## Rejoin the player's real position until both bodies are on the same landing;
## retain the original command/combat behavior and RVO/body motor elsewhere.
##
## 2026-10-26 跨层追不上的根因（squad follow_f2 4800 帧钉死在楼梯底实测）：
## 导航网格在楼梯侧沿（坡高 ≤ agent_max_climb=0.25 的那一段）也把「上楼」连成
## 合法路径，但那 0.1~0.25m 的侧向台阶身体物理上爬不上去——move_and_slide 没有
## step-up，stair_hop 的连续踏步探测也正确拒绝侧向。Buddy 顶着楼梯侧沿永远楔死。
## 修复（只动旅馆 Buddy 的跨层分支，同层与命令/战斗行为原样走 super）：
## ① 目标重设节流——玩家每挪 0.3m 才重设 target_position，不再每物理帧重算路径
##   （玩家在楼梯上移动时路径在脚下不断重排，是 Buddy 绕着梯口打转的一半原因）；
## ② 停滞 1s 沿「远离玩家」水平方向退 1.5m 再重新路径——退回房间内侧后正对楼梯
##   底缘进场，走人走的路线（traversal 套件证明正对进场必能爬）；
## ③ 三次退却仍无进展就放弃恢复，交给既有 hold/开门/自救设施，避免无限往返。

const CROSS_RETARGET_STEP := 0.3
const CROSS_STALL_TIME := 1.0
const CROSS_RETRACE_TIME := 1.2
const CROSS_RETRACE_DIST := 1.5
const CROSS_RETRACE_MAX := 3

var _cross_active := false
var _cross_best := INF
var _cross_last_target := Vector3.INF
var _cross_stall := 0.0
var _retrace_left := 0.0
var _retrace_target := Vector3.ZERO
var _retraces := 0

func _tick_behavior(delta: float) -> void:
    if order == Order.FOLLOW and is_instance_valid(_player) and not _player.is_dead \
            and absf(global_position.y - _player.global_position.y) > .65:
        _follow_across_floors(delta)
        return
    if _cross_active:
        _cross_active = false
        _retrace_left = 0.0
        _cross_best = INF
        _cross_stall = 0.0
    super._tick_behavior(delta)

func _follow_across_floors(delta: float) -> void:
    if not _cross_active:
        _cross_active = true
        _cross_best = INF
        _cross_stall = 0.0
        _retraces = 0
        _cross_last_target = Vector3.INF
    var dist := global_position.distance_to(_player.global_position)
    if _retrace_left > 0.0:
        _retrace_left -= delta
        _nav.target_position = _retrace_target
        _move_nav(FOLLOW_SPEED * 0.8, delta)
        if _retrace_left <= 0.0:
            _cross_best = global_position.distance_to(_player.global_position)
            _cross_last_target = Vector3.INF
        return
    if dist < _cross_best - 0.05:
        _cross_best = dist
        _cross_stall = 0.0
    else:
        _cross_stall += delta
    if _cross_stall > CROSS_STALL_TIME and _retraces < CROSS_RETRACE_MAX:
        _retraces += 1
        _cross_stall = 0.0
        var away := global_position - _player.global_position
        away.y = 0.0
        if away.length() < 0.5:
            away = -global_basis.z
        _retrace_target = global_position + away.normalized() * CROSS_RETRACE_DIST
        _retrace_left = CROSS_RETRACE_TIME
        return
    if _cross_last_target == Vector3.INF \
            or _cross_last_target.distance_to(_player.global_position) > CROSS_RETARGET_STEP:
        _cross_last_target = _player.global_position
        _nav.target_position = _cross_last_target
    _move_nav(FOLLOW_SPEED, delta)
