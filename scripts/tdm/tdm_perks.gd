extends RefCounted
## TDM 技能特长（P2-2）：3 槽 12 选，与装备面板并排。
## 全部走 TDM 自己的配置/存档（TdmSettings.perks），不写 GameState。
## 12 项均接真实机制：共享脚本只提供默认 1.0 的乘数锚点，
## 主线对局/旧存档不写这些锚点，行为逐字不变。

const SLOT_COUNT := 3

## 空槽排首位：循环按钮按表序切换，未选技能就是空。
const DEFS: Array[Dictionary] = [
    {"id": "", "name": "无", "desc": "空槽"},
    {"id": "quick_reload", "name": "快速换弹", "desc": "换弹时间 −35%"},
    {"id": "lightweight", "name": "轻装上阵", "desc": "移动速度 +12%"},
    {"id": "hardline", "name": "强硬路线", "desc": "连杀奖励阈值 −1（2/4/6）"},
    {"id": "low_profile", "name": "静步", "desc": "脚步声传播半径 −65%"},
    {"id": "scavenger", "name": "拾弹", "desc": "击杀补满弹匣并返还 2 个备弹匣"},
    {"id": "extra_ammo", "name": "弹药充足", "desc": "出生额外带 2 个弹匣"},
    {"id": "prolonged", "name": "延长保护", "desc": "出生保护 +1 秒"},
    {"id": "quick_respawn", "name": "快速重生", "desc": "重生延迟 −1 秒"},
    {"id": "tough", "name": "坚韧", "desc": "受到伤害 −15%"},
    {"id": "steady_aim", "name": "稳瞄", "desc": "武器散布 −25%"},
    {"id": "quick_swap", "name": "快速切枪", "desc": "切枪耗时 −40%"},
    {"id": "fast_ads", "name": "快速开镜", "desc": "举镜过渡 +35%"},
]


static func ids() -> Array[String]:
    var out: Array[String] = []
    for row: Dictionary in DEFS:
        out.append(String(row.id))
    return out


static func display_name(id: String) -> String:
    for row: Dictionary in DEFS:
        if String(row.id) == id:
            return String(row.name)
    return "无"


static func desc(id: String) -> String:
    for row: Dictionary in DEFS:
        if String(row.id) == id:
            return String(row.desc)
    return ""


## 三槽校验：非法 id 回落空槽、同一特长不重复（明文存档可改）。
static func validated(raw: Variant) -> Array[String]:
    var legal: Array[String] = ids()
    var out: Array[String] = ["", "", ""]
    if not (raw is Array):
        return out
    for slot in SLOT_COUNT:
        if slot >= int((raw as Array).size()):
            break
        var id := String((raw as Array)[slot])
        if id.is_empty() or not id in legal:
            continue
        if id in out:
            continue
        out[slot] = id
    return out


static func has(perks: Variant, id: String) -> bool:
    if id.is_empty() or not (perks is Array):
        return false
    for value: Variant in (perks as Array):
        if String(value) == id:
            return true
    return false
