extends RefCounted
## ir40 转轮推进的进度 → 角度纯函数：每发 72°（五巢），击发后 SPIN_TIME 内
## 缓出到位。转轮结算权威在 Weapon（ammo_in_mag 就是巢里的实弹数，整「匣」制
## 不动）—— 与 M870「提交在 Weapon」、m490「折转结算在 Weapon」同一分工。
##
## 纯函数、无 RNG（全局流纪律）；几何件 gun_kit 早已登记（drum_ir40 转轮）。

const CHAMBERS := 5
const SPIN_TIME := 0.28         ## 击发后转轮推进用时（秒）：跟得上 40mm 的低射速
const STEP := TAU / CHAMBERS    ## 每发 72°


## 已推进 index 发后的目标角（负值 = 俯视时顺时针换巢，与管轴 z 一致）
static func target_angle(index: int) -> float:
    return -STEP * float(index)


## 击发后 t∈[0,1] 的缓出插值：前快后停，转轮「咔哒」到位的手感
static func eased(t: float) -> float:
    var x: float = clampf(t, 0.0, 1.0)
    return 1.0 - pow(1.0 - x, 2.2)
