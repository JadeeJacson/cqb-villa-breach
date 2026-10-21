extends RefCounted
## 相机后坐图案（纯函数，无全局随机）。
##
## 旧 Weapon 的后坐是纯随机（竖直 ×0.85~1.15、水平 ±×0.5~1.3），连射时准星乱飘、没法“压枪”。
## COD 的手感是：竖直后坐稳定、水平有固定走向（可学习），再叠一点点随机让它不死板。
## 这里给出每一发的相机后坐增量（度）：index = 连发序号（状态机 shot 事件，停火 0.35s 归零），
## jitter = 状态机种子化的 (-1..1, -1..1)。同一把枪同一串输入 → 同一条弹道。
## 导演把 Weapon 已经加进去的随机后坐换成这里的结果（见 fps_director.gd 的 _retarget_recoil）。

const PERIOD := 16
## 水平走向（-1..1，一个周期求和为 0：长连发不会一直往一侧漂）
const PATTERN_H: Array[float] = [0.15, 0.45, 0.80, 0.55, 0.10, -0.40, -0.85, -0.60,
    -0.10, 0.35, 0.70, 0.40, -0.20, -0.70, -0.60, -0.05]
## 竖直系数：前几发略有爬升，之后稳定
const PATTERN_V: Array[float] = [1.00, 1.06, 1.10, 1.08, 1.02, 0.98, 0.96, 0.96]
const JITTER_V := 0.06          # 竖直随机幅度（比例）
const JITTER_H := 0.12          # 水平随机幅度（占水平幅度的比例）
const H_MIN_RATIO := 0.30       # 数据里水平后坐为 0 时，用竖直的这个比例保底，图案才看得见


## 这一发的相机后坐增量 (竖直度, 水平度)
static func kick(index: int, jitter: Vector2, vert: float, horiz: float) -> Vector2:
    var i := maxi(index, 0)
    var v := vert * PATTERN_V[mini(i, PATTERN_V.size() - 1)] * (1.0 + JITTER_V * jitter.y)
    var amp := maxf(absf(horiz), absf(vert) * H_MIN_RATIO)
    var h := amp * (PATTERN_H[i % PERIOD] + JITTER_H * jitter.x)
    return Vector2(v, h)


## 要补多少才能把“已经加进去的”变成“想要的”
static func correction(desired: Vector2, applied: Vector2) -> Vector2:
    return desired - applied
