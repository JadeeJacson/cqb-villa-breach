extends Node
## 通用"活起来"的行为件：闪烁 / 扫动 / 自转。
##
## 为什么合成一个而不是每个场景写一个：控制柜的指示灯、监控摄像头的云台、探照灯的扫动、
## 地球仪的自转、应急灯的频闪 —— 本质都是"按时间写一个角度或一个发光强度"。
## 分开写会各写一遍"要不要 duplicate 材质""要不要防抖"，然后各漏一条。
##
## 三条纪律（和 LampFx 一样）：
## 1) 被驱动的材质一律 `duplicate()`：材质工厂返回的是共享缓存对象，直接写会串台。
## 2) 不抽全局 randf()：相位来自 hash(实例 id)，同一种子同一动作。
## 3) 只写自己该写的东西（rotation / emission_energy），不碰 visible、不碰碰撞层。

const Tex = preload("res://scripts/props/props_tex.gd")

enum Mode { BLINK, SWEEP, SPIN }

var mode := Mode.BLINK
var targets: Array = []            # BLINK: MeshInstance3D；SWEEP/SPIN: 任意 Node3D
var speed := 1.0
var sweep_deg := 40.0             # SWEEP 的半幅（度）
var on_energy := 3.0              # BLINK 亮时的自发光能量
var off_energy := 0.15
var axis := Vector3.UP            # SPIN/SWEEP 的轴
var phase := 0.0

var _t := 0.0
var _mats: Array = []
var _base: Array = []
var _blink_state := false


func _ready() -> void:
    phase += float(absi(hash(get_instance_id())) % 1000) * 0.00628
    _mats.clear()
    _base.clear()
    for n in targets:
        var mi := n as MeshInstance3D
        if mode == Mode.BLINK and mi != null and mi.material_override is StandardMaterial3D:
            var dup := (mi.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
            mi.material_override = dup
            _mats.append(dup)
            _base.append(dup.emission_energy_multiplier)
        else:
            _mats.append(null)
            _base.append(0.0)
    if mode == Mode.SWEEP:
        for n in targets:
            var nd := n as Node3D
            if nd != null:
                nd.set_meta("sweep_base", nd.rotation.y)


func _process(delta: float) -> void:
    _t += delta
    match mode:
        Mode.BLINK:
            var cyc := fposmod(_t * speed * 0.6 + phase, 1.0)
            var on := cyc < 0.55
            if on != _blink_state:
                _blink_state = on
                for m in _mats:
                    if m != null:
                        m.emission_energy_multiplier = on_energy if on else off_energy
        Mode.SWEEP:
            var a := sin(_t * speed + phase) * deg_to_rad_local(sweep_deg)
            for n in targets:
                var nd := n as Node3D
                if nd != null:
                    nd.rotation.y = float(nd.get_meta("sweep_base", 0.0)) + a
        Mode.SPIN:
            for n in targets:
                var nd := n as Node3D
                if nd != null:
                    if axis.y > 0.5:
                        nd.rotation.y += delta * speed
                    else:
                        nd.rotation.z += delta * speed


## 给回归读：这一件此刻"动了多少"（BLINK 给累计闪烁次数，SWEEP/SPIN 给累计角度）
func activity() -> float:
    if mode == Mode.BLINK:
        return _t * speed * 0.6
    return absf(_t) * maxf(speed, 0.001)


func is_blinking_on() -> bool:
    return _blink_state


static func deg_to_rad_local(deg: float) -> float:
    return deg * 0.0174532925199433
