extends RefCounted
## S6-2 房间混响：纯数据 + 纯函数层（RoomReverb 节点每 0.25 s 采一次样，交给这里分类、混合）。
## 故意不注册 class_name（同 rooms.gd：headless 回归不重建全局类表，preload 一定解析得到）。
##
## 为什么不按 rooms.gd 的房间表：那张表是旧别墅的坐标，商场/汽车旅馆/仓库没有；新别墅的房间也在变。
## 改成“听者周围打几条射线量空间”：四个水平轴向的宽度 + 头顶有没有天花板 + 脚下地面材质，
## 任何地图都直接可用，也不用跟着改关卡。
##
## 四套预设对应 S6 第 2 项：卫生间（小、硬、亮）、普通房间、走廊（窄长、尾巴长）、室外（无混响尾）。
## 数值是起始值，按制作人本机试听再调；wet 都克制，枪声不会变“洞穴”。

const RAY_LEN := 14.0          # 水平射线长度（打空记作 RAY_LEN）
const UP_LEN := 8.0            # 头顶探测
const DOWN_LEN := 2.6          # 脚下材质探测（从相机往下）
const DIRS := 8                # 水平方向数（每 45°），两两相对组成 4 个轴向宽度
const SMOOTH_TIME := 0.3       # 切换平滑：0.3 s 内走完约 95%

const PRESETS := {
    "outdoor": {"room_size": 0.2, "damping": 0.85, "spread": 1.0, "hipass": 0.3, "wet": 0.0, "predelay_msec": 20.0},
    "room": {"room_size": 0.42, "damping": 0.62, "spread": 0.9, "hipass": 0.18, "wet": 0.09, "predelay_msec": 12.0},
    "corridor": {"room_size": 0.58, "damping": 0.42, "spread": 0.7, "hipass": 0.14, "wet": 0.14, "predelay_msec": 20.0},
    "bathroom": {"room_size": 0.3, "damping": 0.14, "spread": 1.0, "hipass": 0.22, "wet": 0.2, "predelay_msec": 6.0},
}
const KEYS := ["room_size", "damping", "spread", "hipass", "wet", "predelay_msec"]


## dists：DIRS 条水平射线命中距离（打空 = RAY_LEN），按角度顺序；ceiling：头顶距离，<0 表示没天花板
static func classify(dists: Array, ceiling: float, floor_surf: String) -> String:
    var n := dists.size()
    if n < 4 or ceiling < 0.0:
        return "outdoor"
    var hits := 0
    for d in dists:
        if float(d) < RAY_LEN - 0.01:
            hits += 1
    if hits * 2 < n:                       # 一半以上方向打空：门口/院子/大开口，按室外
        return "outdoor"
    var widths := axis_widths(dists)
    var mn := 1e9
    var mx := 0.0
    for w in widths:
        mn = minf(mn, w)
        mx = maxf(mx, w)
    if mx <= 5.0 and (floor_surf == "tile" or floor_surf == "glass"):
        return "bathroom"
    if mn <= 2.4 and mx >= 5.5:
        return "corridor"
    return "room"


## 相对两条射线之和 = 这个轴向的宽度
static func axis_widths(dists: Array) -> Array:
    var half := dists.size() / 2
    var out := []
    for i in half:
        out.append(float(dists[i]) + float(dists[i + half]))
    return out


static func preset(name: String) -> Dictionary:
    return PRESETS.get(name, PRESETS["room"])


## 指数平滑系数：每秒都一样快，跟帧率无关
static func smooth_k(delta: float) -> float:
    return 1.0 - exp(-maxf(delta, 0.0) * 3.0 / SMOOTH_TIME)


static func blend(cur: Dictionary, target: Dictionary, k: float) -> Dictionary:
    var out := {}
    for key in KEYS:
        out[key] = lerpf(float(cur.get(key, target[key])), float(target[key]), clampf(k, 0.0, 1.0))
    return out


## 水平方向单位向量（第 i 条）
static func dir(i: int) -> Vector3:
    var a := TAU * float(i) / float(DIRS)
    return Vector3(sin(a), 0.0, cos(a))
