extends Node
## 影子预算：灯照常亮（制作人对「灯光体感」的裁决一字不动），只让离镜头最近的
## SHADOW_BUDGET 盏实时投影，其余 shadow_enabled=false。
##
## 为什么要有它：2026-10-25 完整导入别墅实测（--seed=20261024），40764 draw 里
## **38566 个是阴影 pass**（--no-shadows 只剩 2198、帧均值 100ms→6.7ms）——
## 约 13 盏投影灯，Omni 一盏要 6 面立方重渲染范围内场景，ShadowLease 还把图集
## 开到 4096。几何合批救不了逐灯重渲染，影子预算是同一杠杆的正确端点。
##
## 为什么不是把 light_budget.gd 打开：那份的裁决是「灯在我进房间时才亮」体感
## 不行 —— 它关的是**照明**。本节点只关**投影**：远灯的影子本来就被墙挡着，
## 影子开关的可见度远低于灯的开关。照明全程不动，制作人的判断不背锅。
##
## 纪律：只关 shadow_enabled，绝不碰 visible/base_shadow meta（policy 的账本
## 还要靠它对账）；不碰 DirectionalLight3D（月光影是单级联，预算化=户外影子
## 整体消失，另议）；不消耗任何 RNG（渲染侧，verify 门禁不受影响）。

const SHADOW_BUDGET := 4
## 迟滞：已投影的灯要跌出 keep_until 名次才熄，防门口蹭一步影子整批闪。
const KEEP_UNTIL := 8
const TICK := 0.25

## --no-shadow-budget A/B 用；默认开（本节点的存在理由就是那 38566 个 draw）
static var enabled: bool = not "--no-shadow-budget" in OS.get_cmdline_user_args()
static var budget_override: int = -1

## 本关账（回归/A/B 直接读）
var rounds := 0
var shadow_peak := 0
var switches_peak := 0
var _t := 0.0
var _held: Array = []          # 当前持名额的灯（迟滞用）
var _listed: Array = []        # 缓存的 Light3D 列表，TICK 时重扫一次


func _ready() -> void:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--shadow-budget="):
            budget_override = int(arg.trim_prefix("--shadow-budget="))


func _process(delta: float) -> void:
    if not enabled:
        return
    _t -= delta
    if _t > 0.0:
        return
    _t = TICK
    var cam := get_viewport().get_camera_3d()
    if cam == null:
        return
    _listed = get_tree().current_scene.find_children("*", "Light3D", true, false)
    _apply(cam.global_position)


func _apply(eye: Vector3) -> void:
    var ranked: Array = []
    for n in _listed:
        var l := n as Light3D
        if l == null or l is DirectionalLight3D or not l.shadow_enabled:
            continue
        ranked.append({"d": eye.distance_squared_to(l.global_position), "l": l})
    ranked.sort_custom(func(a, b): return float(a["d"]) < float(b["d"]))
    var budget: int = budget_override if budget_override >= 0 else mini(SHADOW_BUDGET, ranked.size())
    var keep_until: int = maxi(KEEP_UNTIL, budget)
    var want: Array = []
    for i in mini(ranked.size(), keep_until):
        if want.size() >= budget:
            break
        var held: Light3D = ranked[i]["l"]
        if _held.has(held):
            want.append(held)
    for i in ranked.size():
        if want.size() >= budget:
            break
        var near: Light3D = ranked[i]["l"]
        if not want.has(near):
            want.append(near)
    var switches := 0
    for i in ranked.size():
        var l: Light3D = ranked[i]["l"]
        var on: bool = want.has(l)
        if on != l.shadow_enabled:
            switches += 1
            l.shadow_enabled = on
        _held = want
    shadow_peak = maxi(shadow_peak, want.size())
    switches_peak = maxi(switches_peak, switches)
    rounds += 1
