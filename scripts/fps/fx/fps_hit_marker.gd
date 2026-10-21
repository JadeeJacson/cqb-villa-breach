extends CanvasLayer
## 命中标记（P6 先行）：准星中心的四臂 X，COD 式 —— 命中“啪”地弹大再回落，连续命中越叠越粗，
## 击杀变红、更大、停得更久；爆头再大一号。替换 HUD 原来那组 0.14s 的固定 X（接管期间由导演藏掉旧的）。
## 由导演驱动：on_hit() 在 EventBus.hit_confirmed 时调，tick(delta) 每帧调；本节点不跑 _process（测试可控）。
## sample() 是纯函数：给定状态返回这一帧要画的样子，回归直接断言它。

const HIT_T := 0.18               # 普通命中持续（秒）
const KILL_T := 0.42              # 击杀持续
const POP_T := 0.06               # 弹出 → 回落的时长
const POP := 1.45                 # 命中瞬间的放大倍数（击杀/爆头再乘 POP_BONUS）
const POP_BONUS := 1.25
const STACK_WINDOW := 0.30        # 两次命中间隔小于它就算连续命中，叠加粗细
const STACK_MAX := 4
const GAP := 7.0                  # 中心空隙（720p 像素）
const ARM := 8.0                  # 臂长
const ARM_STACK := 1.2            # 每层叠加的额外臂长
const WIDTH := 2.0
const WIDTH_STACK := 0.35
const FADE_FROM := 0.55           # 生命周期过了这一比例开始淡出
const COL_HIT := Color(1.0, 1.0, 1.0, 0.95)
const COL_HEAD := Color(1.0, 0.92, 0.70, 1.0)
const COL_KILL := Color(0.96, 0.17, 0.13, 1.0)

var state := {"t": 1.0e9, "life": HIT_T, "stack": 0, "kill": false, "head": false}
var hits := 0
var _canvas: Control


func _init() -> void:
    layer = 11                    # 压在 HUD(10) 上面、低于结算(30)/暂停(40)
    _canvas = Control.new()
    _canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
    _canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _canvas.draw.connect(_draw_marker)
    add_child(_canvas)


## 一次命中。killed = 这一发打死了；head = 爆头
func on_hit(killed: bool, head: bool = false) -> void:
    hits += 1
    state = hit(state, killed, head)
    _canvas.queue_redraw()


func tick(delta: float) -> void:
    if float(state["t"]) >= float(state["life"]):
        return
    state["t"] = float(state["t"]) + delta
    _canvas.queue_redraw()


func is_showing() -> bool:
    return bool(sample(state)["visible"])


func reset() -> void:
    state = {"t": 1.0e9, "life": HIT_T, "stack": 0, "kill": false, "head": false}
    _canvas.queue_redraw()


## 纯函数：把一次命中叠到状态上
static func hit(st: Dictionary, killed: bool, head: bool) -> Dictionary:
    var live := float(st["t"]) < float(st["life"])
    var chained := live and float(st["t"]) < STACK_WINDOW
    var out := {
        "t": 0.0,
        "stack": mini(int(st["stack"]) + 1, STACK_MAX) if chained else 1,
        "kill": killed or (live and bool(st["kill"])),
        "head": head or (live and bool(st["head"])),
    }
    out["life"] = KILL_T if bool(out["kill"]) else HIT_T
    return out


## 纯函数：这一帧画成什么样（像素按 720p，调用方再乘屏幕缩放）
static func sample(st: Dictionary) -> Dictionary:
    var t := float(st["t"])
    var life := float(st["life"])
    if t >= life:
        return {"visible": false, "scale": 1.0, "gap": GAP, "arm": ARM, "width": WIDTH, "color": Color(1, 1, 1, 0)}
    var kill := bool(st["kill"])
    var head := bool(st["head"])
    var stack := int(st["stack"])
    var pop := POP * (POP_BONUS if (kill or head) else 1.0)
    var k := clampf(t / POP_T, 0.0, 1.0)
    var s := lerpf(pop, 1.0, 1.0 - (1.0 - k) * (1.0 - k))     # 先大后回落（ease-out）
    if kill:
        s *= 1.2
    var f := t / life
    var a := 1.0 if f < FADE_FROM else 1.0 - (f - FADE_FROM) / (1.0 - FADE_FROM)
    var col: Color = COL_KILL if kill else (COL_HEAD if head else COL_HIT)
    col.a *= clampf(a, 0.0, 1.0)
    var extra := float(maxi(stack - 1, 0))
    return {
        "visible": true,
        "scale": s,
        "gap": GAP * s,
        "arm": (ARM + ARM_STACK * extra) * s,
        "width": (WIDTH + WIDTH_STACK * extra) * (1.25 if kill else 1.0),
        "color": col,
    }


func _draw_marker() -> void:
    var sm := sample(state)
    if not bool(sm["visible"]):
        return
    var sz := _canvas.size
    var px := sz.y / 720.0 if sz.y > 0.0 else 1.0
    var c := sz * 0.5
    var g := float(sm["gap"]) * px
    var l := float(sm["arm"]) * px
    var w := maxf(float(sm["width"]) * px, 1.0)
    var col: Color = sm["color"]
    var shadow := Color(0, 0, 0, col.a * 0.45)
    for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
        var dir: Vector2 = (d as Vector2).normalized()
        var a := c + dir * g
        var b := c + dir * (g + l)
        _canvas.draw_line(a + Vector2(1, 1) * px, b + Vector2(1, 1) * px, shadow, w + px, true)
        _canvas.draw_line(a, b, col, w, true)
