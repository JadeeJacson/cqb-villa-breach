extends Node
## 声音事件总线（autoload）：AI 听觉的地基。
## 任何"会响的事"按【种类 → 传播半径(米)】广播，感知方按 距离/半径 折算警觉增量。
## 这样"抑制器、蹲走、缓速开门"这类行为天然变成战术资源：半径小了，隔壁就听不见。

## pos: 声源世界坐标；radius: 能被听到的最大半径；kind: KINDS 里的名字；source: 发声者（AI 用它排除自己）
signal heard(pos: Vector3, radius: float, kind: StringName, source: Node)

const GUNSHOT := &"gunshot"
const GUNSHOT_SUPPRESSED := &"gunshot_supp"
const ENEMY_GUNSHOT := &"enemy_gunshot"
const FOOTSPRINT := &"foot_sprint"
const FOOTWALK := &"foot_walk"
const FOOTCROUCH := &"foot_crouch"
const DOOR_SLOW := &"door_slow"
const DOOR_PUSH := &"door_push"
const DOOR_KICK := &"door_kick"
const RELOAD := &"reload"
const SHOUT := &"shout"
const GLASS := &"glass"
const EXPLOSION := &"explosion"
const FLASHBANG := &"flashbang"
const MATE_DOWN := &"mate_down"
const ARREST := &"arrest"
## 敌人接敌喊话（潜行规则下的 alert_share 替身，PLAN_stealth 片 A1）：走遮挡听觉，
## 旁人只拿到「那一片」（_react_to_sound 的锚点收束），不再是脸前精确坐标。
## 纯逻辑广播——真人声仍走 _say 的语音包；SHOUT 语义留给玩家的招降喊话，别混。
const CONTACT := &"contact"
## 近战挥击（枪托/匕首，潜行片 B 顺带填「枪托完全无声」的漏洞）：4m 内听见有人挥了东西
const MELEE_SWING := &"melee_swing"
## 诱饵罐（潜行片 C）：16m 刻意 ≤ HEAR_MOVE_R 18m——半径内的人一律够格离岗查看
const NOISE_LURE := &"noise_lure"

## 基准半径（米）：别墅纵深约 34m，所以步枪枪声全场可闻、抑制器只能糊住一个房间。
const RADIUS := {
    GUNSHOT: 46.0,
    GUNSHOT_SUPPRESSED: 9.0,
    ENEMY_GUNSHOT: 40.0,
    FOOTSPRINT: 16.0,
    FOOTWALK: 8.5,
    FOOTCROUCH: 3.2,
    DOOR_SLOW: 4.0,
    DOOR_PUSH: 11.0,
    DOOR_KICK: 25.0,
    RELOAD: 8.0,
    SHOUT: 20.0,
    GLASS: 18.0,
    EXPLOSION: 45.0,
    FLASHBANG: 30.0,
    MATE_DOWN: 30.0,
    ARREST: 6.0,
    CONTACT: 20.0,
    MELEE_SWING: 4.0,
    NOISE_LURE: 16.0,
}

## 每种声音对警觉值的贡献（0~100 累积，30 起疑、70 戒备、看见玩家直接交战）
const ALERT_GAIN := {
    GUNSHOT: 42.0,
    GUNSHOT_SUPPRESSED: 18.0,
    ENEMY_GUNSHOT: 30.0,
    FOOTSPRINT: 14.0,
    FOOTWALK: 8.0,
    FOOTCROUCH: 5.0,
    DOOR_SLOW: 8.0,
    DOOR_PUSH: 22.0,
    DOOR_KICK: 55.0,
    RELOAD: 12.0,
    SHOUT: 26.0,
    GLASS: 26.0,
    EXPLOSION: 60.0,
    FLASHBANG: 45.0,
    MATE_DOWN: 50.0,
    ARREST: 10.0,
    CONTACT: 26.0,
    MELEE_SWING: 12.0,
    NOISE_LURE: 20.0,
}

var _last_pos := Vector3.INF
var _last_kind: StringName = &""
var _last_radius := 0.0
var _last_source: Node = null       # 潜行片 D：HUD 噪声读数只认玩家自己出的声


## 广播一次声音事件。gain=1.0 为基准音量；蹲走 0.35、抑制器 0.2 之类由调用方给。
func ping(pos: Vector3, kind: StringName, gain: float = 1.0, source: Node = null) -> void:
    var base: float = RADIUS.get(kind, 10.0)
    var radius := base * clampf(gain, 0.02, 4.0)
    _last_pos = pos
    _last_kind = kind
    _last_radius = radius
    _last_source = source
    heard.emit(pos, radius, kind, source)


## 某声音种类的基准半径（UI 噪声条、测试断言用）
func radius_of(kind: StringName) -> float:
    return RADIUS.get(kind, 10.0)


## 该声音应贡献的警觉值（感知方用）
func alert_gain(kind: StringName) -> float:
    return ALERT_GAIN.get(kind, 8.0)


## 地面材质对"你有多吵"的倍率。木是基准（别墅里能踩到的基本都是木），
## 草地吸音、水泥略响、铁皮/车壳最响 —— 蹲着踩上草坪几乎无声，
## 而翻上车库那辆车则等于告诉屋里所有人你在哪。
# Provisional stone/glass hard-floor presets match concrete; fabric keeps the
# former unknown-surface wood baseline. No measured acoustic realism is claimed.
const STEP_LOUD := {"wood": 1.0, "concrete": 1.15, "grass": 0.6, "metal": 1.45,
    "stone": 1.15, "glass": 1.15, "fabric": 1.0}


## 脚下材质对应的音量倍率（没标记的材质按木算）
func step_gain(surf: String) -> float:
    return STEP_LOUD.get(surf, 1.0)


## 最近一次声源（调试/HUD「你有多吵」指示）
func last_event() -> Dictionary:
    return {"pos": _last_pos, "kind": _last_kind, "radius": _last_radius, "source": _last_source}
