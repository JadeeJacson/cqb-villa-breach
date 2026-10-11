extends Node
## 植物的风：叶片各自绕自己的叶柄转轴摆，共享一阵"有 gust 的风"。
##
## 为什么不用顶点着色器：headless 里验不了 shader 编译，而这个工程的全部结论都要能被断言。
## 挂在节点上的做法 _process 里就能量（"第 3 片叶 4 秒内转过的角 > 0.02rad"），
## 而且一盆 20 片叶子写 20 个 rotation，比给整株加一个 shader 便宜得多。
## 想升级成 shader 风摆随时可以，接口不变：pivots 与 amp。
##
## 不抽全局 randf()：相位与阵风系数来自 hash(实例 id)，同一种子同一姿态。

var pivots: Array = []           # 叶片转轴节点（builder 填）
var amp := 0.045                 # 幅度（弧度）
var speed := 1.0
var leaves_swayed := 0

var _ph := 0.0
var _seed := 0
var _moved := 0.0


func _ready() -> void:
    _seed = absi(hash(get_instance_id())) % 7919
    leaves_swayed = pivots.size()


func _process(delta: float) -> void:
    if amp <= 0.0 or pivots.is_empty():
        return
    _ph += delta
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
        p.rotation.z = base_z + w * amp * gust
        p.rotation.x = base_x + w2 * amp * 0.55 * gust
        _moved += absf(w * amp * gust) * delta


## 给实验场与回归读：这株植物累计摆动了多少（0 = 风被关了或压根没接上）
func sway_energy() -> float:
    return _moved
