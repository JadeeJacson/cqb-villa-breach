extends Node
## S6-2 房间混响：AudioManager 的子节点。世界音效（AudioManager.play_3d）走 "World" 总线，
## 总线上一个 AudioEffectReverb；这里每 TICK 在听者（当前 3D 相机）周围打几条射线，
## 分类成卫生间/房间/走廊/室外，参数在 0.3 s 内平滑过去（不会爆音，室外 wet=0 没有尾巴）。
## UI/2D 音效仍走 Master，不加混响。总线不存在时创建，退出树时不删（别的播放器可能还挂着）。

const Acoustics = preload("res://scripts/core/room_acoustics.gd")
const BUS := "World"
const TICK := 0.25
const MASK := 1 | 4            # 世界几何 + 门板（与弹壳同一套位值）

var enabled := true
var preset_name := "outdoor"
var current: Dictionary = {}
var target: Dictionary = {}
var _fx: AudioEffectReverb = null
var _acc := TICK


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    current = Acoustics.preset("outdoor").duplicate()
    target = current.duplicate()
    ensure_bus()
    _apply()


## 建（或找回）World 总线与它上面的混响效果；返回总线下标
func ensure_bus() -> int:
    var idx := AudioServer.get_bus_index(BUS)
    if idx < 0:
        AudioServer.add_bus()
        idx = AudioServer.bus_count - 1
        AudioServer.set_bus_name(idx, BUS)
        AudioServer.set_bus_send(idx, "Master")
    _fx = null
    for i in AudioServer.get_bus_effect_count(idx):
        if AudioServer.get_bus_effect(idx, i) is AudioEffectReverb:
            _fx = AudioServer.get_bus_effect(idx, i)
            break
    if _fx == null:
        _fx = AudioEffectReverb.new()
        _fx.dry = 1.0
        AudioServer.add_bus_effect(idx, _fx, 0)
    return idx


func _process(delta: float) -> void:
    _acc += delta
    if _acc >= TICK:
        _acc = 0.0
        var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
        if cam != null and cam.is_inside_tree():
            set_target(classify_at(cam.get_world_3d().direct_space_state, cam.global_position))
    step(delta)


func set_target(name: String) -> void:
    preset_name = name if enabled else "outdoor"
    target = Acoustics.preset(preset_name)


func step(delta: float) -> void:
    current = Acoustics.blend(current, target, Acoustics.smooth_k(delta))
    _apply()


func _apply() -> void:
    if _fx == null:
        return
    _fx.room_size = float(current["room_size"])
    _fx.damping = float(current["damping"])
    _fx.spread = float(current["spread"])
    _fx.hipass = float(current["hipass"])
    _fx.wet = float(current["wet"])
    _fx.predelay_msec = float(current["predelay_msec"])


## 在 at 处采样并分类（回归直接调它）
static func classify_at(space: PhysicsDirectSpaceState3D, at: Vector3) -> String:
    var s := sample(space, at)
    return Acoustics.classify(s["dists"], float(s["ceiling"]), String(s["floor"]))


static func sample(space: PhysicsDirectSpaceState3D, at: Vector3) -> Dictionary:
    var dists := []
    for i in Acoustics.DIRS:
        dists.append(_ray(space, at, at + Acoustics.dir(i) * Acoustics.RAY_LEN, Acoustics.RAY_LEN))
    var up := _ray(space, at, at + Vector3.UP * Acoustics.UP_LEN, -1.0)
    var floor_surf := "wood"
    var q := PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * Acoustics.DOWN_LEN, MASK)
    var hit := space.intersect_ray(q)
    if not hit.is_empty() and hit.get("collider") != null:
        floor_surf = String((hit["collider"] as Object).get_meta("surf", "wood"))
    return {"dists": dists, "ceiling": up, "floor": floor_surf}


static func _ray(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, miss: float) -> float:
    var q := PhysicsRayQueryParameters3D.create(a, b, MASK)
    var hit := space.intersect_ray(q)
    if hit.is_empty():
        return miss
    return a.distance_to(hit["position"])
