extends Node
## 手部动作叠加（scripts/fps/ak/fps_hand_action.gd）headless 回归：
## 动作枚举与状态机一致、起止偏移为零、open 在 0..1、全程连续有界、无动作不介入、道具可见区间。

const HandAction := preload("res://scripts/fps/ak/fps_hand_action.gd")
const Machine := preload("res://scripts/fps/core/fps_state_machine.gd")
const Director := preload("res://scripts/fps/fps_director.gd")
const FakeView := preload("res://tests/fps_fake_view.gd")

var _checks := 0
var _failed := 0


func check(ok: bool, msg: String) -> void:
    _checks += 1
    if not ok:
        _failed += 1
        print("[FPS-HAND] FAIL: ", msg)


func _ready() -> void:
    t_enums()
    t_empty()
    t_endpoints()
    t_bounds()
    t_continuity()
    t_prop()
    t_director_wiring()
    print("[FPS-HAND] checks=%d failed=%d" % [_checks, _failed])
    get_tree().quit(1 if _failed > 0 else 0)


func t_enums() -> void:
    var A = Machine.Action
    check(HandAction.A_THROW == A.THROW and HandAction.A_INTERACT == A.INTERACT and HandAction.A_INSPECT == A.INSPECT, "action enum matches state machine")


func t_empty() -> void:
    check(HandAction.sample({}).is_empty(), "empty dict -> no overlay")
    for a in [0, 1, 2, 3, 4, 5, 6]:
        check(HandAction.sample({"a": a, "p": 0.5}).is_empty(), "action %d has no hand overlay" % a)


func t_endpoints() -> void:
    for a in [7, 8, 9]:
        for p in [0.0, 1.0]:
            var s := HandAction.sample({"a": a, "p": p})
            for side in s:
                if side == "prop":
                    continue
                var h: Dictionary = s[side]
                check((h["pos"] as Vector3).length() < 1e-5 and (h["rot"] as Vector3).length() < 1e-4 and float(h["open"]) < 1e-5, "action %d side %s p=%.0f is zero offset" % [a, side, p])
    # 越界 p 被钳到 0..1
    check(HandAction.sample({"a": 7, "p": 3.0})["R"]["pos"].length() < 1e-5, "p>1 clamped")


func t_bounds() -> void:
    for a in [7, 8, 9]:
        var maxp := 0.0
        var maxr := 0.0
        for i in 201:
            var s := HandAction.sample({"a": a, "p": i / 200.0})
            for side in s:
                if side == "prop":
                    continue
                var h: Dictionary = s[side]
                var o := float(h["open"])
                check(o >= 0.0 and o <= 1.0, "open in [0,1] (a=%d %s p=%.3f: %.3f)" % [a, side, i / 200.0, o])
                maxp = maxf(maxp, (h["pos"] as Vector3).length())
                maxr = maxf(maxr, absf((h["rot"] as Vector3).x))
        check(maxp < 0.25 and maxr < 70.0, "action %d bounded (%.3f m, %.1f deg)" % [a, maxp, maxr])
    # 投掷确实有可见幅度
    var peak := 0.0
    for i in 101:
        peak = maxf(peak, (HandAction.sample({"a": 7, "p": i / 100.0})["R"]["pos"] as Vector3).length())
    check(peak > 0.10, "throw right hand travels visibly (%.3f m)" % peak)


func t_continuity() -> void:
    for a in [7, 8, 9]:
        var prev := {}
        var worst := 0.0
        for i in 1001:
            var s := HandAction.sample({"a": a, "p": i / 1000.0})
            if i > 0:
                for side in s:
                    if side == "prop":
                        continue
                    worst = maxf(worst, ((s[side]["pos"] as Vector3) - (prev[side]["pos"] as Vector3)).length())
            prev = s
        check(worst < 0.004, "action %d position step per 0.1%% progress %.5f m" % [a, worst])


func t_prop() -> void:
    check(not HandAction.sample({"a": 7, "p": 0.05})["prop"], "no prop before reaching the grenade")
    check(HandAction.sample({"a": 7, "p": 0.30})["prop"], "prop visible before release")
    check(not HandAction.sample({"a": 7, "p": 0.40})["prop"], "prop gone after release")
    check(not HandAction.sample({"a": 8, "p": 0.30})["prop"], "interact has no prop")


## 导演接线：投掷/互动/检视时把 {a, p} 写给视图；其它状态（含换弹）写空
func t_director_wiring() -> void:
    var d = Director.new()
    var v = FakeView.new()
    d.view = v
    d._throw_kind = "frag"
    d._drive_hand_action({"action": Machine.Action.THROW, "action_p": 0.4})
    check(int(v.hand_action.get("a", 0)) == Machine.Action.THROW and absf(float(v.hand_action["p"]) - 0.4) < 1e-6, "throw writes hand_action")
    check(v.prop_kind == "frag", "throw writes grenade kind")
    d._drive_hand_action({"action": Machine.Action.INTERACT, "action_p": 0.1})
    check(int(v.hand_action["a"]) == Machine.Action.INTERACT, "interact writes hand_action")
    d._drive_hand_action({"action": Machine.Action.INSPECT, "action_p": 0.9})
    check(int(v.hand_action["a"]) == Machine.Action.INSPECT, "inspect writes hand_action")
    for a in [Machine.Action.NONE, Machine.Action.FIRE, Machine.Action.RELOAD_TAC, Machine.Action.RELOAD_EMPTY, Machine.Action.MELEE, Machine.Action.DRAW, Machine.Action.HOLSTER]:
        d._drive_hand_action({"action": Machine.Action.THROW, "action_p": 0.2})
        d._drive_hand_action({"action": a, "action_p": 0.5})
        check(v.hand_action.is_empty(), "action %d clears hand_action" % a)
    v.free()
    d.free()
