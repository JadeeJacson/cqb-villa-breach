extends RefCounted
## m490 折转双管的铰链呈现：换弹进度 → 枢轴开合角。
##
## 语义与结构对齐：折转机（本文件）只管「动作与事件时刻」，弹药/时机权威在
## Weapon._finish_reload —— 与 M870 的「管式装填提交在 Weapon」同一分工。
## 结构件（hinge_m490 / tube_m490_l / tube_m490_r / forewood_m490）gun_kit 早已
## 登记，weapon.gd 在建模时把管与前护木重挂到铰链枢轴下，本文件给角度。
##
## 纯函数、无 RNG（全局流纪律）；开铰枪口上翘 ~35°（折转的真实几何：
## 肘在机匣尾，管口向上翻），不是通用换弹的下压。

const OPEN_ANGLE := -0.62      ## 弧度，负值 = 枪口向上翻（绕铰链横轴）
const OPEN_AT := 0.25          ## 进度 25%：铰到位，此刻抛壳
const CLOSE_AT := 0.75         ## 进度 75%：开始合拢（丢两发、压两发在那之前）


static func angle(progress: float) -> float:
    var t: float = clampf(progress, 0.0, 1.0)
    if t <= OPEN_AT:
        return OPEN_ANGLE * smoothstep(0.0, OPEN_AT, t)
    if t >= CLOSE_AT:
        return OPEN_ANGLE * (1.0 - smoothstep(CLOSE_AT, 1.0, t))
    return OPEN_ANGLE


## 抛壳时刻：铰刚到位的那次推进抛出全部已击发的空壳（一次性）
static func should_eject(progress: float, ejected: bool) -> bool:
    return not ejected and progress >= OPEN_AT
