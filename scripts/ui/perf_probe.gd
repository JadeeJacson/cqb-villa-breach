extends Node
## 帧时间直方图（第三阶段性能项的"读数表"）：把"这图到底卡不卡、卡在哪一档"变成读得出来的数。
##
## 为什么要它：遮挡剔除与灯预算在 V4.7 被制作人判成"体感不值那点性能"而默认关掉，
## 但那条判断当时没有毫秒数支撑 —— headless 是 dummy 渲染器，`_process` 的间隔由脚本驱动，
## 量不到真实帧时间，回归只能验语义（剔得对、关得掉），证不了"省了多少"。
## 这个节点把窗口里的一局变成一行数：分帧占比 + 最坏帧 + draw call / 三角形峰值，
## 并且把两个开关的当前状态打在同一行上 —— 他要判"重开剔除值不值"，只需要按 F3 各跑一遍对比。
##
## 采样一直在跑（只是几个计数），F3 只切换"显示与打印"：
## 这样即使他没按键，一局结束时日志里也有数；而默认不打扰任何人。

const OcclusionCuller = preload("res://scripts/world/occlusion.gd")
const LightBudget = preload("res://scripts/world/light_budget.gd")

## 60 / 30 / 20 fps 三条线（毫秒）。落在哪一档比平均值更能说明"卡不卡"：
## 平均 20ms 里混着 5 帧 90ms，玩家感到的是那 5 帧。
const BUCKETS := [16.7, 33.3, 50.0]
const REPORT_EVERY := 5.0

static var frames := 0
static var in_bucket := [0, 0, 0, 0]        # <16.7 / <33.3 / <50 / ≥50
static var worst_ms := 0.0
static var sum_ms := 0.0
static var peak_draws := 0
static var peak_prims := 0
## F3 切换：只管"显示与打印"，采样不受它影响
static var enabled := false

var _acc := 0.0
var _label: Label


func _ready() -> void:
    var cl := CanvasLayer.new()
    cl.layer = 20
    cl.name = "PerfLayer"
    add_child(cl)
    _label = Label.new()
    _label.name = "PerfLabel"
    _label.position = Vector2(896, 8)
    _label.size = Vector2(376, 88)
    _label.add_theme_font_size_override("font_size", 12)
    _label.add_theme_color_override("font_color", Color(0.75, 0.85, 0.75, 0.9))
    _label.text = ""
    _label.visible = false
    # 读数表不能抢鼠标：菜单还要点得动
    _label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    cl.add_child(_label)
    # 自动化采集口：--perf 等效于开局按下 F3，让无人值守跑法也能把帧数据打进日志
    if "--perf" in OS.get_cmdline_user_args():
        enabled = true
        _label.visible = true
        _label.text = line()
    # 诊断开关：--cull 在正式任务里临时开视锥/遮挡剔除（与 art slice 同款），量"剔除=关"的真实代价
    if "--cull" in OS.get_cmdline_user_args():
        get_viewport().use_occlusion_culling = true
    # 反向诊断口：--no-cull 把 main.gd 默认开的剔除关回去，做剔除收益的 A/B
    if "--no-cull" in OS.get_cmdline_user_args():
        get_viewport().use_occlusion_culling = false
    # --no-shadows：关掉全部阴影，量「draw call 里影子 pass 占多少」——
    # 40764 draw ≫ 3049 个 MeshInstance，差额的嫌疑人就是逐灯阴影重渲染
    if "--no-shadows" in OS.get_cmdline_user_args():
        _kill_shadows.call_deferred(self)


static func _kill_shadows(from: Node) -> void:
    # 等一帧让关卡建完（PerfProbe 在 main._ready 里创建时关卡刚成型，灯已就位即可）
    await from.get_tree().process_frame
    for l in from.get_tree().current_scene.find_children("*", "Light3D", true, false):
        (l as Light3D).shadow_enabled = false


func _unhandled_key_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
        enabled = not enabled
        _label.visible = enabled
        if enabled:
            _label.text = line()
            print("[PERF] 读数表打开（再按一次 F3 关闭）｜这一行也会每 %.0fs 打进日志" % REPORT_EVERY)


func _process(delta: float) -> void:
    # 渲染统计要在帧尾读，所以先记这一帧的时间、再问引擎这一帧画了多少
    note(delta * 1000.0)
    _acc -= delta
    if _acc > 0.0:
        return
    _acc = REPORT_EVERY
    if not enabled:
        return
    var s := line()
    print("[PERF] " + s)
    # --perf 自动采集时补一行 CPU 归因：脚本两段耗时 + 场景规模，
    # 用来区分「主线程被脚本吃掉」还是「被渲染提交吃掉」（两数都低 = 提交/等待侧）。
    if enabled:
        var proc_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
        var phys_ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
        var nodes := get_tree().get_node_count()
        var meshes := 0
        var lights := 0
        # find_children(owned=false)：运行时程序化生成的节点没有 editor owner，必须带这个才数得到
        for n in get_tree().current_scene.find_children("*", "MeshInstance3D", true, false):
            meshes += 1
        for n in get_tree().current_scene.find_children("*", "Light3D", true, false):
            lights += 1
        var top := PackedStringArray()
        for c in get_tree().current_scene.get_children():
            top.append("%s(%d)" % [c.name, c.get_child_count()])
        print("[PERF-CPU] 场景 %s｜顶层 %s" % [
            get_tree().current_scene.scene_file_path if get_tree().current_scene != null else "?", " ".join(top)])
        print("[PERF-CPU] process %.2fms｜physics %.2fms｜节点 %d｜MeshInstance3D %d｜Light3D %d｜VillaDoorTraffic ticks/s" % [
            proc_ms, phys_ms, nodes, meshes, lights, _door_traffic_ticks()])
    _label.text = s


## 门流量节点每秒物理 tick 数（0 = 节点不在或没在跑）。
## 别用 find_children(pattern, "*")——4.7.2 里该通配类型匹配不到任何东西
## （2026-10-26 探针实证：全新同名 dummy 也打不中，type="" 才行），
## 旧写法把「一直在跑的门流量」误报成不在树上。这里按路径找 + 读生产脚本自带的 ticks 计数。
func _door_traffic_ticks() -> int:
    var traffic: Node = get_tree().current_scene.find_child("VillaDoorTraffic", true, false)
    if traffic == null or not traffic.is_inside_tree():
        return 0
    return int(traffic.get("ticks"))


## 记一帧。公开是为了让回归能喂进确定的帧长、验"分桶这件事本身是对的"
## （真实帧时间在这里量不到，但把 20ms 记进 30fps 档这种错，是可以当场证伪的）。
func note(ms: float) -> void:
    frames += 1
    sum_ms += ms
    worst_ms = maxf(worst_ms, ms)
    if ms < BUCKETS[0]:
        in_bucket[0] += 1
    elif ms < BUCKETS[1]:
        in_bucket[1] += 1
    elif ms < BUCKETS[2]:
        in_bucket[2] += 1
    else:
        in_bucket[3] += 1
    var draws := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
    var prims := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
    peak_draws = maxi(peak_draws, draws)
    peak_prims = maxi(peak_prims, prims)


## 重新起一个窗口：对比"开关开 / 关"各跑一段时用，免得两段的数混在一起
static func reset_window() -> void:
    frames = 0
    in_bucket = [0, 0, 0, 0]
    worst_ms = 0.0
    sum_ms = 0.0
    peak_draws = 0
    peak_prims = 0


static func pct(i: int) -> int:
    if frames == 0:
        return 0
    return int(round(100.0 * float(in_bucket[i]) / float(frames)))


static func line() -> String:
    var avg := 0.0 if frames == 0 else sum_ms / float(frames)
    return "帧 %d｜<16.7ms %d%%｜<33.3 %d%%｜<50 %d%%｜≥50 %d%%｜最坏 %.1fms 均 %.1fms｜draw 峰 %d 三角峰 %d｜剔除=%s 灯限=%s" % [
        frames, pct(0), pct(1), pct(2), pct(3), worst_ms, avg, peak_draws, peak_prims,
        "开" if OcclusionCuller.enabled else "关", "开" if LightBudget.cutting else "关"]
