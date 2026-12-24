extends Node
## 植物的风：叶片各自绕自己的叶柄转轴摆，共享一阵"有 gust 的风"。
##
## 为什么不用顶点着色器：headless 里验不了 shader 编译，而这个工程的全部结论都要能被断言。
## 挂在节点上的做法 _process 里就能量（"第 3 片叶 4 秒内转过的角 > 0.02rad"），
## 花盆与叶柄不动，摆动只叠加在叶片原有角度上。
## 想升级成 shader 风摆随时可以，接口不变：pivots 与 amp。
##
## 不抽全局 randf()：用实例相位错开邻近植物。

const WIND_BLEND_SECONDS := 0.32
# Small ornamental leaf motion fades smoothly before distant plants settle.
# Keep the weather clock going; this only affects what is drawn.
const DISTANCE_FADE_START := 8.0
const DISTANCE_REST := 14.0

var pivots: Array = []           # 叶片转轴节点（builder 填）
var amp := 0.045                 # 幅度（弧度）
var speed := 1.0
var leaves_swayed := 0

var _ph := 0.0
var _seed := 0
var _moved := 0.0
var _target_amp := 0.0
var _from_amp := 0.0
var _current_amp := 0.0
var _blend_time := 0.0
var _visual_idle := true


func _ready() -> void:
    _seed = absi(hash(get_instance_id())) % 7919
    leaves_swayed = pivots.size()


func _distance_fade() -> float:
    var camera := get_viewport().get_camera_3d()
    var plant := get_parent() as Node3D
    # Standalone native art studies without a camera still exercise the
    # complete authored motion.
    if camera == null or plant == null:
        return 1.0
    return 1.0-smoothstep(DISTANCE_FADE_START,DISTANCE_REST,
        camera.global_position.distance_to(plant.global_position))


func _process(delta: float) -> void:
    var target := maxf(0.0, amp)
    if pivots.is_empty() or (target == 0.0 and _current_amp == 0.0 and _target_amp == 0.0):
        return  # 已回到原姿态；静止期间不再遍历叶片。
    if target != _target_amp:
        _from_amp = _current_amp  # 半途改风力也从当前实际姿态续上
        _target_amp = target
        _blend_time = 0.0
    _blend_time = minf(_blend_time + delta, WIND_BLEND_SECONDS)
    _current_amp = _target_amp if _blend_time >= WIND_BLEND_SECONDS else lerpf(
        _from_amp, _target_amp, smoothstep(0.0, WIND_BLEND_SECONDS, _blend_time))
    _ph += delta
    # Distance multiplies the visual amplitude *after* its independent wind
    # ramp. A moving camera must not restart that physical-time interpolation.
    var draw_amp := _current_amp * _distance_fade()
    if draw_amp == 0.0 and _visual_idle:
        return  # Already at authored rest: no per-leaf trigonometry or writes.
    _visual_idle = draw_amp == 0.0
    # 阵风：慢正弦调制，风大时叶子摆幅翻倍但不改变平均姿态
    var gust := 0.55 + 0.45 * sin(_ph * 0.37 + float(_seed) * 0.013)
    for i in pivots.size():
        var p := pivots[i] as Node3D
        if p == null or not is_instance_valid(p):
            continue
        var base_z := float(p.get_meta("base_z", 0.0))
        var base_x := float(p.get_meta("base_x", 0.0))
        var w := sin(_ph * speed * 1.9 + float(i) * 0.72 + float(_seed) * 0.0071)
        var w2 := cos(_ph * speed * 1.3 + float(i) * 0.41)
        var angles := p.rotation
        angles.z = base_z + w * draw_amp * gust
        angles.x = base_x + w2 * draw_amp * 0.55 * gust
        p.rotation = angles
        _moved += absf(w * draw_amp * gust) * delta


## 给实验场与回归读：这株植物累计摆动了多少（0 = 风被关了或压根没接上）
func sway_energy() -> float:
    return _moved
