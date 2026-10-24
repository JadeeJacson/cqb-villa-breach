extends RefCounted
## Observe only real production release/detonation callbacks owned by this lesson.
## No Input shortcut, inventory refill, scoring, or synthetic explosion completion.
enum Step { FLASH_RELEASE, FLASH_DETONATE, FRAG_RELEASE, FRAG_DETONATE, DONE }
var step := Step.DONE
var projectile: Node = null

func begin() -> void:
    step = Step.FLASH_RELEASE
    projectile = null

func released(item: Node, owner_actor: Node) -> bool:
    if not is_instance_valid(item) or not is_instance_valid(owner_actor): return false
    if item.get("instigator") != owner_actor: return false
    var expected := "flash" if step == Step.FLASH_RELEASE else "frag" if step == Step.FRAG_RELEASE else ""
    if expected.is_empty() or item.get("kind") != expected: return false
    projectile = item
    step += 1
    return true

func detonated(item: Node) -> bool:
    if not is_instance_valid(item) or item != projectile: return false
    if step not in [Step.FLASH_DETONATE,Step.FRAG_DETONATE]: return false
    projectile = null
    step += 1
    return true

func done() -> bool: return step == Step.DONE

func instruction(flash_key: String,frag_key: String) -> String:
    var lines := [
        "面向无人空地，按 %s 投闪光；需要真实出手与扣除库存，贴墙失败不算完成。" % flash_key,
        "闪光已出手：等待该枚真实引信起爆；移开视线或利用实体遮挡，避免自己受闪。",
        "确认落点远离自己，按 %s 投破片；它会反弹并造成真实伤害，不要在脚边试投。" % frag_key,
        "破片已出手：退到安全距离/实体掩体后，等待该枚真实起爆；不是按键即完成。"]
    return "投掷物练习完成" if done() else "投掷 %d/4 · %s" % [step+1,lines[step]]
