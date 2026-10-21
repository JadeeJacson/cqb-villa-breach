extends RefCounted
## 拉机柄随开火往复（AK 的拉机柄固定在枪机框上，每发都会向后再回位）。
## 纯函数：t = 距上一发的秒数，返回沿枪管向后的位移（米，≥0）。
## 先快后退（0.03s），再稍慢回位（0.055s）；总长 0.085s < 600rpm 的 0.1s 间隔，所以连射时是干净的一来一回。

const BACK := 0.030
const T_BACK := 0.030
const T_FWD := 0.055
const TOTAL := T_BACK + T_FWD


static func offset(t: float) -> float:
    if t < 0.0 or t >= TOTAL:
        return 0.0
    if t < T_BACK:
        return BACK * sin(t / T_BACK * PI * 0.5)
    return BACK * cos((t - T_BACK) / T_FWD * PI * 0.5)
