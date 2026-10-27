extends RefCounted
## 运行时表面发现器：网格射线扫描找出「可以摆东西的水平台面」。
##
## 素材库的家具自带 surfaces 字段（台面注册表），但别墅原生家具是早期导入的
## 整场景、没有这层底子——扫描是普适解：不依赖任何标注，谁在台面高度谁算。
##
## 三层楼板各自的射线起点（起点必须在上一层楼板**之下**，否则打到楼板就停）：
## 2F 从屋檐下打向 3.4m 楼板、1F 从 3.3 打向 0、B1 从 -0.1 打向 -2。
## 台面高度带 = 各层楼板上方 0.35~1.15m（桌子/柜台/案面；地板本身够不着这条带）。
## 确定性：纯几何函数，同一份关卡两次扫描结果逐点一致（布点抖动由消费方自己加）。

const STEP := 0.5
const DEDUPE := 0.7          # 同 0.7m 网格只留一个候选
const TABLE_BAND := [0.35, 1.15]

## bands: 每层 {start_y, floor_y}。返回 [{pos: Vector3(台面点+3mm), y: float}]
static func discover(space: PhysicsDirectSpaceState3D, bounds: AABB, bands: Array, exclude: Array = []) -> Array:
    var out: Array = []
    var seen: Dictionary = {}
    for band_v: Dictionary in bands:
        var floor_y := float(band_v["floor_y"])
        var band_min := floor_y + float(TABLE_BAND[0])
        var band_max := floor_y + float(TABLE_BAND[1])
        var start_y := float(band_v["start_y"])
        var x := bounds.position.x
        while x <= bounds.end.x:
            var z := bounds.position.z
            while z <= bounds.end.z:
                var from := Vector3(x, start_y, z)
                var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (start_y - floor_y + 1.0), 1 | 4)
                var hit := space.intersect_ray(q)
                if not hit.is_empty():
                    var at: Vector3 = hit["position"]
                    if (hit["normal"] as Vector3).dot(Vector3.UP) > 0.92 and at.y >= band_min and at.y <= band_max:
                        var key := Vector2i(int(floor(at.x / DEDUPE)), int(floor(at.z / DEDUPE)))
                        if not seen.has(key) and _clear_of(at, exclude):
                            seen[key] = true
                            out.append({"pos": at + Vector3(0, 0.003, 0), "y": at.y})
                z += STEP
            x += STEP
    return out


## 排除点列表（门框线/锚点/物证等）：0.8m 内不要摆东西
static func _clear_of(at: Vector3, exclude: Array) -> bool:
    for e: Variant in exclude:
        var p: Vector3 = e if e is Vector3 else Vector3(e[0], e[1], e[2])
        if Vector2(at.x - p.x, at.z - p.z).length() < 0.8:
            return false
    return true


## 别墅三层楼的射线起点/楼板高度（数据来自 villa_round2 蓝图实测口径：B1=-2 / 1F=0 / 2F=3.4）
static func villa_bands() -> Array:
    return [
        {"start_y": 6.6, "floor_y": 3.4},
        {"start_y": 3.3, "floor_y": 0.0},
        {"start_y": -0.1, "floor_y": -2.0},
    ]
