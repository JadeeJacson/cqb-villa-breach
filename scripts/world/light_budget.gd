extends Node
## 实时灯预算（第三阶段性能项）：别墅里 18 盏房间灯原本全程全开，
## forward+ 下每盏灯都要进簇列表、范围内每个像素都要算一遍 —— 房间越深越贵。
## 这里按「离镜头远近」只留最近的 BUDGET 盏点亮，其余关掉；
## 关掉的那几盏在隔壁房间，中间隔着墙，肉眼本来也看不见。

const BUDGET := 6
## 生效盏数（P4-5 F3）：默认 = BUDGET（图的出厂值）；画质设置层的
## 「限流点亮盏数」选了具体值时由 GraphicsSettings.apply_budgets 改写，
## 跟随场景时复位到 BUDGET。迟滞带恒为 budget+2（原 6/8 的关系）。
static var budget := BUDGET
## 已经亮着的灯要挤到名次 KEEP_UNTIL 以后才熄。6 与 8 之间留一段迟滞：
## 只有名次没有迟滞时，玩家在两个房间的门口蹭一步，灯就会整批来回闪。
## 但迟滞只决定「谁有资格占名额」，名额本身仍是 6 个 —— 上一版按名次直接放行，
## 实测同时亮到了 8 盏（灯多出来的正是迟滞带里那两盏），等于把上限写成了平均数。
const KEEP_UNTIL := 8
## 0.25 秒重排一次：比一帧粗得多（排序开销摊平了），又比人眼挑出灯灭的速度细。
const TICK := 0.25

## 制作人 2026-10-07 判：「灯在我进入某个房间时才亮」这个体感不行。默认不裁，房间灯全亮着；
## 限流的算法、迟滞与账本全部留着，要重新打开只改这一句（回归会两头都测）。
static var cutting := false

## 本关账（回归直接读这些实例变量，不靠脚本自报）
var rounds := 0          ## 重排跑了多少轮
var lit_peak := 0        ## 同时亮着的最多几盏
var dark_peak := 0       ## 同时被关掉的最多几盏
var switches_peak := 0   ## 单轮里被点/熄的最多几盏（迟滞有没有生效看它）
var nearest_off := 0     ## 有几轮连最近那盏都是黑的（应当恒为 0）
var no_camera := 0       ## 有几轮找不到相机所以没重排
var _t := 0.0


func _process(delta: float) -> void:
    _t -= delta
    if _t > 0.0:
        return
    _t = TICK
    var cam := get_viewport().get_camera_3d()
    if cam == null:
        no_camera += 1
        return
    _apply(cam.global_position)


## 关掉 = visible=false。这台 4.7 的 Light3D 没有 enabled 属性（实测 get_property_list 里没有它，
## 赋值得到的是「Invalid assignment of property or key 'enabled'」），藏起来才是把灯从渲染里摘掉。
func _apply(eye: Vector3) -> void:
    var ranked: Array = []
    for n in get_tree().get_nodes_in_group("villa_lights"):
        var l := n as OmniLight3D
        if l == null:
            continue
        ranked.append({"d": eye.distance_squared_to(l.global_position), "l": l})
    ranked.sort_custom(func(a, b): return float(a["d"]) < float(b["d"]))
    # 不裁的时候把名额放到盏数那么多，走同一条分配代码 —— 这样「全亮」与「限流」是同一套逻辑的
    # 两个参数，不是两条分支：账本（lit_peak / dark_peak / nearest_off）在两种模式下都算得出真数。
    var eff_budget := budget   # 静态生效盏数（先取出来，下行局部同名会遮蔽它）
    var budget := eff_budget if cutting else ranked.size()
    var keep_until := (eff_budget + 2) if cutting else ranked.size()
    # 名额分配：先给已经亮着的（只认最近 keep_until 盏里的，按名次取，最多占满 budget），
    # 没占满再按名次从近到远补新灯。这样 budget 是硬上限，迟滞只影响「谁优先」。
    var want: Array = []
    for i in mini(ranked.size(), keep_until):
        if want.size() >= budget:
            break
        var held: OmniLight3D = ranked[i]["l"]
        if held.visible:
            want.append(held)
    for i in ranked.size():
        if want.size() >= budget:
            break
        var near: OmniLight3D = ranked[i]["l"]
        if not want.has(near):
            want.append(near)
    var lit := 0
    var switches := 0
    for i in ranked.size():
        var l: OmniLight3D = ranked[i]["l"]
        var on: bool = want.has(l)
        if on != l.visible:
            switches += 1
            l.visible = on
        if on:
            lit += 1
    if not ranked.is_empty() and not (ranked[0]["l"] as OmniLight3D).visible:
        nearest_off += 1
    rounds += 1
    lit_peak = maxi(lit_peak, lit)
    dark_peak = maxi(dark_peak, ranked.size() - lit)
    switches_peak = maxi(switches_peak, switches)
