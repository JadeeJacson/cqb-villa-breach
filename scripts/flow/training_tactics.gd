extends RefCounted
## Read-only onboarding progress. Caller supplies actual Player state, not key presses.
## No gameplay singleton, score, unlock, scene reference or synthetic success signal.
enum Step { CROUCH, LEAN_LEFT, LEAN_RIGHT, NIGHT_CHANGE, NIGHT_RESTORE, LIGHT_CHANGE, LIGHT_RESTORE, DONE }
var step := Step.DONE
var initial_night := false
var initial_light := true

func begin(night_on: bool, light_on: bool) -> void:
    initial_night = night_on
    initial_light = light_on
    step = Step.CROUCH

func observe(crouched: bool, lean: float, night_on: bool, light_on: bool) -> bool:
    if not is_finite(lean) or lean < -1.0 or lean > 1.0:
        return false
    # At most one lesson per observation; an advanced stance cannot skip lessons.
    var completed := false
    match step:
        Step.CROUCH: completed = crouched
        Step.LEAN_LEFT: completed = lean <= -0.75
        Step.LEAN_RIGHT: completed = lean >= 0.75
        Step.NIGHT_CHANGE: completed = night_on != initial_night
        Step.NIGHT_RESTORE: completed = night_on == initial_night
        Step.LIGHT_CHANGE: completed = light_on != initial_light
        Step.LIGHT_RESTORE: completed = light_on == initial_light
    if completed:
        step += 1
    return completed

func done() -> bool:
    return step == Step.DONE

func instruction(keys: Dictionary) -> String:
    var lines := [
        "按 %s 蹲下；以实际姿态为准，不是只按一下键。" % keys.get("crouch","蹲伏键"),
        "按 %s 向左侧倾，确认视线真正移到左侧。" % keys.get("lean_left","左侧倾键"),
        "按 %s 向右侧倾，练习在掩体两侧观察。" % keys.get("lean_right","右侧倾键"),
        "按 %s 切换夜视；被动夜视不是向外照射的手电。" % keys.get("night_vision","夜视键"),
        "再按 %s，把夜视恢复到进入练习前的状态。" % keys.get("night_vision","夜视键"),
        "按 %s 切换手电；照明与暴露位置需要权衡。" % keys.get("flashlight","手电键"),
        "再按 %s，把手电恢复到进入练习前的状态。" % keys.get("flashlight","手电键")]
    if done(): return "战术姿态练习完成"
    return "战术 %d/7 · %s" % [step+1,lines[step]]
