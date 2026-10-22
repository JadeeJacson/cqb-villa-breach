extends RefCounted
## 受击画面的数值模型（纯逻辑，无节点、无全局随机）：把“挨了一枪 / 血量低 / 死了”换算成画面与声音要用的几个量。
## 画面层（fps_hurt_fx.gd + fps_hurt.gdshader）和音频低通只读 `out`，所以这里可以 headless 全量断言。
##
## 输出（每帧 step 后读 out）：
##   veins   0..1  边缘血丝强度（受击脉冲 与 低血量心跳 取大）
##   flash   0..1  受击瞬间的红色闪（很短，不遮准星——着色器里中心区域本来就不画）
##   desat   0..1  去色程度（低血量持续、受击略带）
##   dark    0..1  暗角收缩
##   dir     Vector2 屏幕空间来袭方向（x 右、y 下；(0,0)=未知），决定血丝哪一侧更重
##   lowpass Hz    主总线低通截止（20500 = 不处理；大伤害后短暂压到 ~1200 再回升）
##   beat    0..1  心跳包络（低血量时的“咚-咚”），着色器和以后的音频都能读

const LOW_START := 0.50          # 血量比例低于这个开始进入“低血量”
const LOW_FULL := 0.15           # 到这个比例达到最强
const PULSE_PER_HP := 1.0 / 45.0 # 每点伤害加多少脉冲（45 点 = 满）
const PULSE_DECAY := 0.75        # 脉冲每秒衰减量（满脉冲 ≈1.3s 退完）
const FLASH_DECAY := 7.0         # 红闪每秒衰减量（≈0.14s）
const BEAT_HZ_MIN := 1.1
const BEAT_HZ_MAX := 2.1
const TINNITUS_HP := 25.0        # 单次伤害达到这个值才耳鸣
const LP_OPEN := 20500.0
const LP_CLOSED := 1200.0
const LP_HOLD := 0.35            # 压住的时间（秒），之后渐渐放开
const LP_RECOVER := 1.1          # 放开用的时间（秒）
const DEAD_VEINS := 1.0

var intensity := 1.0             # 设置里的“受击画面强度”0..1（0 = 全关，1 = 默认）
var out := {"veins": 0.0, "flash": 0.0, "desat": 0.0, "dark": 0.0, "dir": Vector2.ZERO, "lowpass": LP_OPEN, "beat": 0.0}

var _pulse := 0.0
var _flash := 0.0
var _dir := Vector2.ZERO
var _low := 0.0
var _phase := 0.0
var _lp_hold := 0.0
var _lp_rec := 0.0
var _dead := false


## 挨了一枪：amount = 伤害点数；dir = 世界相对方向 (右, 前)，Vector2.ZERO = 未知
func on_damage(amount: float, dir: Vector2) -> void:
    if _dead:
        return
    _pulse = minf(1.0, _pulse + maxf(amount, 0.0) * PULSE_PER_HP)
    _flash = minf(1.0, maxf(_flash, 0.35 + amount * 0.02))
    if dir != Vector2.ZERO:
        # 世界 (右, 前) → 屏幕 (右, 下)：前方在屏幕上方
        _dir = Vector2(dir.x, -dir.y).normalized()
    if amount >= TINNITUS_HP:
        _lp_hold = LP_HOLD
        _lp_rec = LP_RECOVER


func set_dead(v: bool) -> void:
    _dead = v
    if not v:
        _pulse = 0.0
        _flash = 0.0


## 推进 delta 秒；hp_frac = 当前血量/最大血量（0..1）
func step(delta: float, hp_frac: float) -> void:
    _pulse = maxf(0.0, _pulse - PULSE_DECAY * delta)
    _flash = maxf(0.0, _flash - FLASH_DECAY * delta)
    _low = clampf((LOW_START - hp_frac) / (LOW_START - LOW_FULL), 0.0, 1.0)
    if _dead:
        _low = 1.0
    var hz := lerpf(BEAT_HZ_MIN, BEAT_HZ_MAX, _low)
    _phase = fposmod(_phase + hz * delta, 1.0)
    # 双击心跳：相位 0 与 0.28 各一下，指数衰减
    var b := maxf(exp(-_phase * 14.0), 0.7 * exp(-absf(_phase - 0.28) * 16.0)) * _low
    var veins := maxf(_pulse * 0.9, _low * (0.55 + 0.35 * b))
    if _dead:
        veins = DEAD_VEINS
    var k := clampf(intensity, 0.0, 1.0)
    out["veins"] = clampf(veins, 0.0, 1.0) * k
    out["flash"] = _flash * k
    out["desat"] = clampf(_low * 0.65 + _pulse * 0.10, 0.0, 1.0) * k
    out["dark"] = clampf(_low * 0.45 + _pulse * 0.15, 0.0, 1.0) * k
    out["dir"] = _dir
    out["beat"] = b * k
    # 耳鸣：压住一小会儿再慢慢放开
    var lp := LP_OPEN
    if _lp_hold > 0.0:
        _lp_hold = maxf(0.0, _lp_hold - delta)
        lp = LP_CLOSED
    elif _lp_rec > 0.0:
        _lp_rec = maxf(0.0, _lp_rec - delta)
        var t := 1.0 - _lp_rec / LP_RECOVER
        lp = LP_CLOSED * pow(LP_OPEN / LP_CLOSED, t * t)
    out["lowpass"] = lp if k > 0.0 else LP_OPEN
