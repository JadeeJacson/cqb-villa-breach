extends Node3D
## 素材库专属回归（**不碰共享的 verify.gd**，那条并行 agent 正在改）。
##
## 用法：../engines/godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/verify_props.tscn
## 退出码 = 失败项数。必须以场景方式启动（autoload 才注册）。
##
## 这个 harness 证明的是"造得出来、对得上表、行为件真的在动、碎玻璃真的把声音发出去了"，
## 不证明"好看" —— 好不好看由制作人本人在窗口里判（见 PROPS.md 的验收口径）。

const Props = preload("res://scripts/props/props_lib.gd")
const Tex = preload("res://scripts/props/props_tex.gd")
const M = preload("res://scripts/props/props_mat.gd")
const G = preload("res://scripts/props/props_geo.gd")
const Kit = preload("res://scripts/world/furniture_kit.gd")
const Glass = preload("res://scripts/props/prop_glass.gd")

var _checks := 0
var _errors := 0
var _heard: Array = []


func _ready() -> void:
    # 每帧只做几件：整表 48 件 + 首次生成贴图约 15 秒，一口气做完会把主循环卡死到超时
    set_process(true)


var _stage := 0
var _props_built: Dictionary = {}
var _mats_before := 0
var _lab_node: Node = null
var _lab_wait_ticks := 0
var _finished := false


func _process(_d: float) -> void:
    # 阶段 12 是"等实验场的逐帧队列出货"，它不该推进 stage，所以放在 match 外面单独处理
    if _stage == 12:
        _lab_wait_ticks += 1
        if _lab_wait_ticks >= 40:
            _lab_assert()
            _stage = 13
        return
    match _stage:
        0:
            _registry_table()
        1:
            _noise_and_tex()
        2:
            _build_all()
        3:
            _geometry_audit()
        4:
            _lamp_behaviour()
        5:
            _tv_behaviour()
        6:
            _plant_behaviour()
        7:
            _clock_behaviour()
        8:
            _glass_behaviour()
        9:
            _library_checks()
        10:
            _material_discipline()
        11:
            _lab_start()
        13:
            _finish()
            return
    _stage += 1


# ============================================================
#  1. 注册表本身
# ============================================================

func _registry_table() -> void:
    var keys := Props.keys()
    _ok(keys.size() >= 40, "注册表规格数 %d ≥ 40" % keys.size())
    var missing: Array = []
    var dup_build: Dictionary = {}
    var bad_swap: Array = []
    for k in keys:
        var d := Props.info(String(k))
        for f in ["cn", "size", "anchor", "build", "tris", "replaces"]:
            if not d.has(f):
                missing.append("%s 缺字段 %s" % [k, f])
        var b := String(d["build"])
        if dup_build.has(b):
            missing.append("build 名重复：%s（%s 与 %s）" % [b, dup_build[b], k])
        dup_build[b] = String(k)
        if not ["floor", "surface", "hang", "ceiling"].has(String(d["anchor"])):
            missing.append("%s 的锚点 %s 不在约定的四种里" % [k, d["anchor"]])
        var rep := String(d["replaces"])
        # 顶替关系必须指着 furniture_kit 里真存在的规格，否则关卡里没东西可换
        if rep != "" and not Kit.has(rep):
            bad_swap.append("%s → 白模规格 %s 不存在" % [k, rep])
    _ok(missing.is_empty(), "注册表字段/锚点/build 唯一性（违规 %d 项：%s）" % [
        missing.size(), " | ".join(missing.slice(0, 4))])
    _ok(bad_swap.is_empty(), "replaces 指向的白模规格都真实存在（错 %d 项：%s）" % [
        bad_swap.size(), " | ".join(bad_swap.slice(0, 4))])
    # 每件成品必须有场景归属（实验场按 venue 自动分翼陈列，没有"不知道算哪类"的件）
    var no_venue: Array = []
    for k in keys:
        var v := Props.venue_of(String(k))
        if not Props.VENUE_ORDER.has(v):
            no_venue.append("%s→%s" % [k, v])
    _ok(no_venue.is_empty(), "每件成品的 venue 都在八类场景之内（异常 %s）" % [no_venue])
    var empty_wing: Array = []
    for v in Props.venues():
        if Props.of_venue(String(v)).is_empty():
            empty_wing.append(String(v))
    # 各场景件数：这里**不能**用数组推导式 —— GDScript 4.7 的解析器看到
    # `[ "…" % [a, b] for x in y ]` 会在第二个 `[` 之后要求闭合，直接 parse error
    # （"Expected closing \"]\" after array elements"）。老老实实写循环，别再回来踩。
    var per_venue: Array = []
    for v in Props.venues():
        per_venue.append("%s %d" % [String(v), Props.of_venue(String(v)).size()])
    print("  —— 各场景件数：", ", ".join(per_venue))
# ============================================================
#  2. 噪声与贴图
# ============================================================

func _noise_and_tex() -> void:
    var seam := absf(Tex.vnoise(0.0, 0.37, 8, 5) - Tex.vnoise(1.0, 0.37, 8, 5))
    _ok(seam < 0.0001, "值噪声在 x=0 与 x=1 处无缝（差 %.7f）" % seam)
    var lo := 1.0
    var hi := 0.0
    for i in 200:
        var v: float = Tex.fbm(float(i) / 200.0, 0.31, 6, 4, 9)
        lo = minf(lo, v)
        hi = maxf(hi, v)
        if v < 0.0 or v > 1.0:
            break
    # fbm 是多octave 加权平均，天生向中间收缩（实测 0.20~0.77），
    # 判据应该是"在 0..1 内且有足够动态"，不是"贴到两端"（那是单层 vnoise 的性质）。
    _ok(lo >= 0.0 and hi <= 1.0 and (hi - lo) > 0.4,
        "fbm 在 0..1 内且动态够宽（min %.3f max %.3f）" % [lo, hi])
    # 确定性：清掉缓存重造一次，抽样像素必须逐字节一样
    var before: Image = (Tex.wood(Color(0.48, 0.34, 0.22), 77, 3, 128)["albedo"]
        as Texture2D).get_image()
    var sig_a := _sig(before)
    Tex.clear_cache()
    var after: Image = (Tex.wood(Color(0.48, 0.34, 0.22), 77, 3, 128)["albedo"]
        as Texture2D).get_image()
    var sig_b := _sig(after)
    _ok(sig_a == sig_b and sig_a != "", "同种子重造木纹逐字节一致（签名 %s）" % sig_a)
    Tex.clear_cache()
    _ok(Tex.cached_count() == 0, "clear_cache 把贴图缓存清空")
    var warm := Tex.kelvin_to_rgb(2700.0)
    _ok(warm.r > warm.g and warm.g > warm.b and warm.r > 0.95,
        "2700K 是暖色（r>g>b，实测 %s）" % warm)
    var cool := Tex.kelvin_to_rgb(5600.0)
    _ok(cool.b > warm.b, "5600K 比 2700K 蓝（%s vs %s）" % [cool, warm])


func _sig(im: Image) -> String:
    if im == null:
        return ""
    var h := 0
    for i in range(0, im.get_width() * im.get_height(), 97):
        var x := i % im.get_width()
        var y := int(i / im.get_width()) % im.get_height()
        var c := im.get_pixel(x, y)
        h = h * 31 + int(c.r * 255.0) * 1000003 + int(c.g * 255.0) * 97 + int(c.b * 255.0)
    return str(h)


# ============================================================
#  3. 整表能造
# ============================================================

func _build_all() -> void:
    _mats_before = M.mat_count()
    for k in Props.keys():
        var n := Props.make(String(k), {"size": 64})
        if n == null:
            _ok(false, "%s make 返回 null" % k)
            continue
        add_child(n)
        _props_built[String(k)] = n
    _ok(_props_built.size() == Props.keys().size(),
        "整表 %d 件全部造出（实际 %d）" % [Props.keys().size(), _props_built.size()])


func _geometry_audit() -> void:
    var no_mesh: Array = []
    var over: Array = []
    var body_mismatch: Array = []
    var thin_unintended: Array = []
    var lightless: Array = []
    var ungrouped: Array = []
    for k in _props_built.keys():
        var n: Node3D = _props_built[k]
        var d := Props.info(k)
        # 认"有可见网格"要连实例化件一起认：一丛竹子与一条石板路整件就是 3~4 个
        # MultiMeshInstance3D，一个 MeshInstance3D 都没有 —— 用 _all_meshes 会把它们判成空件
        # （与 tri_count / bounds 同一条修正的第三处）。
        var meshes := G._all_visual(n)
        if meshes.is_empty():
            no_mesh.append(k)
        var tris := G.tri_count(n)
        if tris > int(d["tris"]):
            over.append("%s %d>%d" % [k, tris, int(d["tris"])])
        var body := n.get_node_or_null("Body") as StaticBody3D
        if bool(d.get("body", false)):
            if body == null:
                body_mismatch.append("%s 声明有碰撞但没有 Body" % k)
            else:
                var cs: CollisionShape3D = null
                for ch in body.get_children():
                    if ch is CollisionShape3D:
                        cs = ch as CollisionShape3D
                        break
                if cs == null or cs.shape == null:
                    body_mismatch.append("%s 的 Body 里没有 CollisionShape3D" % k)
                    continue
                var sz: Vector3 = (cs.shape as BoxShape3D).size
                var want: Vector3 = d["size"]
                if not sz.is_equal_approx(want):
                    body_mismatch.append("%s 碰撞盒 %s != 声明 %s" % [k, sz, want])
                # thin_wall 会让步枪把这件家具当纸穿过去；只有"故意能穿"的玻璃允许
                var min_edge: float = minf(sz.x, minf(sz.y, sz.z))
                if min_edge <= Props.SOLID_MIN_EDGE and not d.has("pen"):
                    thin_unintended.append("%s 最薄边 %.3f 会被标 thin_wall" % [k, min_edge])
        var lights := Props.lights_in(n)
        if bool(d.get("light", false)) and lights.is_empty():
            lightless.append(k)
        for l in lights:
            if not (l as Node).is_in_group("villa_lights"):
                ungrouped.append("%s 的灯没进组" % k)
    _ok(no_mesh.is_empty(), "每件都有真实网格（空 %s）" % [no_mesh])
    _ok(over.is_empty(), "三角面都在注册表预算内（超 %d 件：%s）" % [
        over.size(), " | ".join(over.slice(0, 3))])
    _ok(body_mismatch.is_empty(), "碰撞盒逐维等于注册表声明（错 %d 件：%s）" % [
        body_mismatch.size(), " | ".join(body_mismatch.slice(0, 3))])
    _ok(thin_unintended.is_empty(),
        "没有'薄到会漏弹'的家具（除登记过 pen 的玻璃）：%s" % [thin_unintended])
    _ok(lightless.is_empty(), "声明 light=true 的件真的有灯（缺 %s）" % [lightless])
    _ok(ungrouped.is_empty(), "所有灯都进了 villa_lights 组（漏 %s）" % [ungrouped])


# ============================================================
#  4. 灯的行为件
# ============================================================

func _lamp_behaviour() -> void:
    var p: Node3D = _props_built.get("lamp_table", null)
    if p == null:
        _ok(false, "lamp_table 存在")
        return
    var fx := _fx(p, "LampFx")
    _ok(fx != null, "台灯挂了 LampFx")
    if fx == null:
        return
    var light: OmniLight3D = fx.get("light")
    _ok(light != null, "台灯里真有一盏 OmniLight3D")
    _ok(fx.call("brightness") > 0.9, "开灯态亮度接近 1（实测 %.3f）" % fx.call("brightness"))
    # 关灯 → 能量掉到 0；再开 → 预热从 0 爬回来（这正是"像电器"的那一段）
    fx.call("set_on", false)
    for i in 20:
        fx._process(1.0 / 60.0)
    _ok(light.light_energy < 0.05, "关灯后 0.33 秒内能量掉到 0（实测 %.3f）" % light.light_energy)
    fx.call("set_on", true)
    var first := light.light_energy
    for i in 40:
        fx._process(1.0 / 60.0)
    _ok(light.light_energy > first + 0.15,
        "开灯是爬上来的，不是瞬间到位（%.3f → %.3f）" % [first, light.light_energy])
    _ok(fx.call("brightness") > 0.9, "预热完成后回到满亮度")
    # 微闪：连续两帧不该完全一样（白炽灯 100Hz 的痕迹）
    var a0 := light.light_energy
    fx._process(1.0 / 240.0)
    var a1 := light.light_energy
    _ok(absf(a0 - a1) > 0.0001, "灯能量逐帧在动（%.4f vs %.4f）" % [a0, a1])
    # 荧光灯的启动闪
    var t: Node3D = _props_built.get("tube_fluorescent", null)
    if t != null:
        var tfx := _fx(t, "LampFx")
        if tfx != null:
            tfx.call("set_on", false)
            tfx.set("mode", 1)                # Mode.FLUORESCENT
            tfx.call("set_on", true)
            var seen: Array = []
            for i in 40:
                tfx._process(1.0 / 60.0)
                var tl: OmniLight3D = tfx.get("light")
                seen.append(snappedf(tl.light_energy, 0.01))
            var uniq := {}
            for v in seen:
                uniq[v] = true
            _ok(uniq.size() >= 4, "荧光灯启动过程有闪（40 帧里出现 %d 种能量）" % uniq.size())


# ============================================================
#  5. 电视
# ============================================================

func _tv_behaviour() -> void:
    var p: Node3D = _props_built.get("tv_flat", null)
    if p == null:
        _ok(false, "tv_flat 存在")
        return
    var fx := _fx(p, "TvFx")
    _ok(fx != null, "电视挂了 TvFx")
    if fx == null:
        return
    var sm: MeshInstance3D = fx.get("screen_mi")
    var m0: Material = sm.material_override
    for i in 20:
        fx._process(1.0 / 60.0)
    _ok(sm.material_override != m0, "屏幕材质按帧在换（画面在放）")
    var e0: float = fx.call("screen_energy")
    _ok(e0 > 0.05, "新闻台时屏幕光能量 > 0（实测 %.3f）" % e0)
    fx.call("set_channel", "off")
    fx._process(0.2)
    _ok(fx.call("screen_energy") < 0.001, "关机后屏幕光为 0（实测 %.4f）" % fx.call("screen_energy"))
    var standby: MeshInstance3D = fx.get("standby")
    _ok(standby != null and standby.visible, "关机时 standby 红点亮着")
    # 不同通道的画面平均亮度不一样 —— 屏幕光跟着画面走，不是常量。
    # 挑哪一对要先量：实测六通道内容亮度 off 0.023 / news 0.304 / slate 0.338 /
    # ad 0.339 / static 0.447 / cartoon 0.462。第一版挑的是"广告 vs 灰板"，
    # 那两通道本来就只差 0.001，再叠上屏幕 ±14% 的闪烁，判据必然假红
    # （红灯号：实测 0.185 vs 0.180）。现在改挑差得最大的一对，
    # 并且**先比内容亮度**（frame_luma 不含闪烁），再比一次真实灯能量。
    fx.call("set_channel", "cartoon")
    for i in 24:
        fx._process(1.0 / 60.0)          # 换台那 0.22 秒的雪花得先过完，否则读到的是插帧
    var l_toon: float = fx.call("frame_luma")
    var e_toon: float = fx.call("screen_energy")
    fx.call("set_channel", "news")
    for i in 24:
        fx._process(1.0 / 60.0)
    var l_news: float = fx.call("frame_luma")
    var e_news: float = fx.call("screen_energy")
    _ok(absf(l_toon - l_news) > 0.05, "屏幕光按画面内容跳（内容亮度 卡通 %.3f vs 新闻 %.3f）" % [
        l_toon, l_news])
    _ok(e_toon > e_news * 1.05, "亮画面把房间照得更亮（灯能量 卡通 %.3f > 新闻 %.3f）" % [
        e_toon, e_news])


# ============================================================
#  6. 植物
# ============================================================

func _plant_behaviour() -> void:
    var p: Node3D = _props_built.get("plant_monstera", null)
    if p == null:
        _ok(false, "plant_monstera 存在")
        return
    var fx := _fx(p, "PlantFx")
    _ok(fx != null, "龟背竹挂了 PlantFx")
    if fx == null:
        return
    var pivots: Array = fx.get("pivots")
    _ok(pivots.size() >= 5, "叶柄转轴数 %d ≥ 5" % pivots.size())
    var first: Node3D = pivots[0]
    var base_z := float(first.get_meta("base_z", 0.0))
    var e0: float = fx.call("sway_energy")
    # 窗口要开够长，而且要取峰值：风有两层正弦 —— 叶的 1.9rad/s 与阵风的 0.37rad/s。
    # 只看 1.5 秒会撞上阵风最低点（实测 0.0056 = 0.05 × 0.99 × 0.11），那不是风没接上，
    # 是抽样窗口刚好落在 gust≈0.11 的那 10 秒里。开 12 秒（阵风走完 4.4rad）才是这层的真幅度。
    var moved := 0.0
    var moved_any := 0.0
    for i in 720:
        fx._process(1.0 / 60.0)
        moved = maxf(moved, absf(float(first.rotation.z) - base_z))
        for q in pivots:
            moved_any = maxf(moved_any,
                absf(float((q as Node3D).rotation.z) - float((q as Node3D).get_meta("base_z", 0.0))))
    _ok(moved > 0.02, "推 12 秒第一片叶峰值摆过 %.4f rad（amp %.3f）" % [
        moved, float(fx.get("amp"))])
    _ok(moved_any > float(fx.get("amp")) * 0.6,
        "至少一片叶接近满幅 %.4f（amp %.3f 的 0.6 倍为线）" % [
        moved_any, float(fx.get("amp"))])
    _ok(fx.call("sway_energy") > e0, "累计摆动量在涨（风件不是空转）")
    # 反证：把幅度关掉，就必须一动不动
    var q: Node3D = _props_built.get("plant_broadleaf", null)
    if q != null:
        var qfx := _fx(q, "PlantFx")
        if qfx != null:
            qfx.set("amp", 0.0)
            var r0: Node3D = (qfx.get("pivots") as Array)[0]
            var z0 := r0.rotation.z
            for i in 30:
                qfx._process(1.0 / 60.0)
            _ok(is_equal_approx(r0.rotation.z, z0), "amp=0 时叶子完全不动（反证）")


# ============================================================
#  7. 挂钟
# ============================================================

func _clock_behaviour() -> void:
    var p: Node3D = _props_built.get("clock_wall", null)
    if p == null:
        _ok(false, "clock_wall 存在")
        return
    var fx := _fx(p, "ClockFx")
    _ok(fx != null, "挂钟挂了 ClockFx")
    if fx == null:
        return
    var h: Node3D = fx.get("hour")
    var m: Node3D = fx.get("minute")
    var s: Node3D = fx.get("second")
    _ok(h != null and m != null and s != null, "三根针都在")
    var t0: int = fx.call("second_tick")
    fx.set("rate", 600.0)              # 10 倍速推进，秒针必须走
    var moved := 0
    for i in 600:
        fx._process(1.0 / 60.0)
        if int(fx.call("second_tick")) != t0:
            moved += 1
    _ok(moved > 0, "秒针随时间在走（10 倍速下 %d 帧读数变了）" % moved)
    _ok(not is_equal_approx(s.rotation.z, 0.0), "秒针角度真的被写进了节点（%.3f）" % s.rotation.z)
    _ok(not is_equal_approx(h.rotation.z, m.rotation.z), "时针与分针不同角度")


# ============================================================
#  8. 玻璃破碎
# ============================================================

func _glass_behaviour() -> void:
    _ok(Glass.panes_in(_props_built["glass_pane"]).size() == 1, "窗玻璃上挂着 1 个 GlassFx")
    # 字面量必须与总线常量同源，否则 AI 听见的是另一种声音
    var sb := get_node_or_null("/root/SoundBus")
    if sb != null:
        _ok(String(sb.get("GLASS")) == "glass", "SoundBus.GLASS 仍是 glass（碎片件用字面量）")
        if not sb.heard.is_connected(_on_heard):
            sb.heard.connect(_on_heard)
    var pane: Node3D = _props_built["glass_pane"]
    var fx := _fx(pane, "GlassFx")
    _ok(not bool(fx.get("broken")), "初始未碎")
    _heard.clear()
    var body := pane.get_node("Body") as StaticBody3D
    _ok(body.collision_layer == 1, "碎之前玻璃挡子弹（层 1）")
    var made_before := Glass.GlassFxScript.alive_shards()
    var ok_first: bool = fx.call("shatter", pane.global_position + Vector3(0, 0, 1), Vector3(0, 0, 1))
    _ok(ok_first, "shatter 第一次返回 true")
    _ok(bool(fx.get("broken")), "broken 标记置上")
    _ok(body.collision_layer == 0, "碎后洞口打开（碰撞层归 0，子弹与人能过去）")
    _ok(Glass.GlassFxScript.alive_shards() > made_before,
        "碎片进了物理（%d → %d）" % [made_before, Glass.GlassFxScript.alive_shards()])
    var saw_glass := false
    for h in _heard:
        if String(h["kind"]) == "glass":
            saw_glass = true
    _ok(saw_glass, "SoundBus 收到 glass 事件（AI 听得见破窗，GLASS 这条死常量有了第一个发出者）")
    _ok(not bool(fx.call("shatter")), "第二次 shatter 返回 false（幂等，不重复发声音）")
    # 展示柜的可碎面也一样
    var case: Node3D = _props_built["glass_case"]
    var cfx := _fx(case, "GlassFx")
    _ok(cfx != null and bool(cfx.call("shatter")), "展示柜玻璃也能碎")
    # 爆炸触发：整块玻璃必须在几米内响应，远处不响应
    var fresh := Props.make("glass_pane", {"size": 64})
    add_child(fresh)
    fresh.global_position = Vector3(40.0, 1.4, 0.0)
    var ffx := _fx(fresh, "GlassFx")
    var bus := get_node_or_null("/root/EventBus")
    if bus != null:
        bus.emit_signal("explosion", Vector3(44.0, 1.4, 0.0), false)   # 4m 外 → 该碎
        _ok(bool(ffx.get("broken")), "爆炸波及 4m 内的玻璃会碎（订阅现成 EventBus）")
        var far := Props.make("glass_pane", {"size": 64})
        add_child(far)
        far.global_position = Vector3(60.0, 1.4, 0.0)
        var farfx := _fx(far, "GlassFx")
        bus.emit_signal("explosion", Vector3(52.0, 1.4, 0.0), false)   # 8m 外 → 不该碎
        _ok(not bool(farfx.get("broken")), "8m 外的玻璃不被这次爆炸打碎（半径确实是有限的）")
        far.queue_free()
    fresh.queue_free()


func _on_heard(pos: Vector3, radius: float, kind: StringName, _src: Node) -> void:
    _heard.append({"kind": String(kind), "pos": pos, "radius": radius})


# ============================================================
#  9. 场景批次：实例账、灯账、锚点账（图书馆 / 博物馆 / 电视台 / 四合院）
# ============================================================

## 递归数一种类型的节点（MultiMeshInstance3D 不是 MeshInstance3D 的子类，
## 早先 tri_count/bounds 就是因为只认后者才把实例化件当成 0 面 0 体积）
func _count_type(root: Node, cls: StringName, acc: Array = []) -> int:
    if root.is_class(String(cls)):
        acc.append(root)
    for c in root.get_children():
        _count_type(c, cls, acc)
    return acc.size()


func _library_checks() -> void:
    var bay: Node3D = _props_built.get("stacks_bay", null)
    _ok(bay != null, "注册表里有双面书库架")
    if bay == null:
        return
    var mms := _count_type(bay, &"MultiMeshInstance3D")
    _ok(mms >= 8, "书阵是实例化的（%d 个 MultiMesh 节点，不是几百个书本节点）" % mms)
    var tris := G.tri_count(bay)
    _ok(tris >= 900, "三角面账把实例算进去了（实测 %d；旧口径只数 MeshInstance3D 会漏掉书）" % tris)
    # 包围盒同样要把实例乘进去。这条就是防那次回归的：旧口径下"档案盒一排"量出来
    # 只有那只斜靠的盖子（0.20m），而它真实横跨 1.18m。
    var boxes: Node3D = _props_built.get("archive_boxes", null)
    if boxes != null:
        var bb := G.bounds(boxes)
        _ok(bb.size.x > 1.0, "bounds() 认得实例化件（档案盒一排宽 %.2f，旧口径是 0.20）" % bb.size.x)
    # 书脊贴图：整排书不能糊成一整块色 —— 沿中线数颜色跳变
    var sp: StandardMaterial3D = M.surface("spines", {"seed": 1601, "size": 256})
    var sim: Image = sp.albedo_texture.get_image()
    var mid := sim.get_height() / 2
    var jumps := 0
    var prev := sim.get_pixel(0, mid)
    for x in range(1, sim.get_width()):
        var c := sim.get_pixel(x, mid)
        if absf(c.r - prev.r) + absf(c.g - prev.g) + absf(c.b - prev.b) > 0.16:
            jumps += 1
        prev = c
    _ok(jumps >= 6, "书脊图是一排书不是一块色（中线上 %d 次色差跳变）" % jumps)
    # 世界地图：分得出海和陆，且比例在"像地图"的带里
    var gm: StandardMaterial3D = M.surface("globe", {"seed": 1761, "size": 128})
    var gim: Image = gm.albedo_texture.get_image()
    var land := 0
    for y in range(0, gim.get_height(), 2):
        for x in range(0, gim.get_width(), 2):
            var px := gim.get_pixel(x, y)
            if px.r > px.b + 0.02:
                land += 1
    var lr := float(land) / float(maxi(gim.get_height() / 2, 1) * maxi(gim.get_width() / 2, 1))
    _ok(lr > 0.14 and lr < 0.56, "地球仪分得出海陆（陆地占比 %.2f，真实地球 0.29）" % lr)
    # 地球仪真的在自转（BeaconFx 的 SPIN 写的是球自己的 rotation.y）
    var globe: Node3D = _props_built.get("globe_stand", null)
    if globe != null:
        var gfx := _fx(globe, "BeaconFx")
        var sphere := globe.find_child("Globe", true, false) as Node3D
        var axis := globe.find_child("Axis", true, false) as Node3D
        if gfx != null and sphere != null:
            var y0 := sphere.rotation.y
            var z0 := axis.rotation.z if axis != null else 0.0
            var rate := float(gfx.get("speed"))
            for i in 120:
                gfx._process(1.0 / 60.0)
            var turned := absf(sphere.rotation.y - y0)
            # 第一版这里写的是"> 0.2"，而 0.055rad/s 的慢转 40 帧本来只有 0.037rad ——
            # 判据把"转得慢"当成了"没转"。改成对表：转过的角度要等于 speed×时间。
            # （另外这里别再叫 sp：同一个函数里上面已经有一个 sp 是书脊材质，
            # GDScript 4.7 的内层块变量是**整个函数作用域**的，重名直接 parse error。）
            _ok(absf(turned - rate * 2.0) < 0.006,
                "地球仪按标称速率自转（2 秒转 %.3f rad，标称 %.3f）" % [turned, rate * 2.0])
            _ok(absf(axis.rotation.z - z0) < 0.0005,
                "自转不吃掉 23.5° 斜轴（斜的是父节点 Axis，球只管绕自己转）")
        else:
            _ok(false, "地球仪挂了 BeaconFx 且有 Globe 节点（fx=%s globe=%s）" % [
                gfx != null, sphere != null])
    # 阅读灯的透罩是接上的：绿玻璃要能被 LampFx 一起驱动
    var lamp: Node3D = _props_built.get("reading_lamp", null)
    if lamp != null:
        var lfx := _fx(lamp, "LampFx")
        _ok(lfx != null and lfx.get("shade") != null,
            "绿罩阅读灯的 LampFx 接到了灯罩（透光的绿玻璃跟着预热）")
    # ---- 博物馆 ----
    # 展柜前面那块玻璃必须真的可碎（碎完碰撞层归 0，手能伸进去拿东西）
    var vit: Node3D = _props_built.get("display_vitrine", null)
    if vit != null:
        var vfx := _fx(vit, "GlassFx")
        _ok(vfx != null and bool(vfx.call("shatter", vit.global_position
            + Vector3(0, 1.2, 1.0), Vector3(0, 0, -1))), "落地展柜前面那块玻璃能砸碎")
        var vbody := vit.get_node_or_null("Body") as StaticBody3D
        _ok(vbody != null and vbody.collision_layer == 0,
            "砸碎之后洞口打开（整只柜子的碰撞层归 0，能伸手进去）")
    # 射灯轨道：三个灯头只挂一盏光 —— 这是刻意的账（文件头写了原因），所以钉成断言
    var track: Node3D = _props_built.get("spotlight_track", null)
    if track != null:
        var n_l := Props.lights_in(track).size()
        _ok(n_l == 1, "轨道射灯一件只挂 1 盏真光源（实测 %d 盏；另外两个头是自发光网格）" % n_l)
    # ---- 电视台 ----
    var mw: Node3D = _props_built.get("monitor_wall", null)
    if mw != null:
        var n_mw := Props.lights_in(mw).size()
        _ok(n_mw == 1, "监视墙九块屏只挂 1 盏光（实测 %d 盏，灯账同射灯轨道）" % n_mw)
        var pics := {}
        var stack: Array = [mw]
        while not stack.is_empty():
            var nd: Node = stack.pop_back()
            var mi := nd as MeshInstance3D
            if mi != null and mi.material_override is StandardMaterial3D:
                var sm := mi.material_override as StandardMaterial3D
                if sm.emission_enabled and sm.albedo_texture != null:
                    pics[sm.albedo_texture.get_instance_id()] = true
            for ch in nd.get_children():
                stack.append(ch)
        _ok(pics.size() >= 4, "九块屏放的是不同画面（%d 种画面贴图，不是复制同一张）" % pics.size())
    var cam: Node3D = _props_built.get("camera_studio", null)
    if cam != null:
        var cfx := _fx(cam, "BeaconFx")
        if cfx != null:
            var rec: MeshInstance3D = (cfx.get("targets") as Array)[0]
            var e0 := (rec.material_override as StandardMaterial3D).emission_energy_multiplier
            for i in 30:
                cfx._process(1.0 / 60.0)
            var e1 := (rec.material_override as StandardMaterial3D).emission_energy_multiplier
            _ok(absf(e1 - e0) > 0.5, "摄像机 REC 灯真的在闪（%.2f → %.2f）" % [e0, e1])
        else:
            _ok(false, "摄像机上挂了 BeaconFx（REC 灯）")
    var gs: Node3D = _props_built.get("green_screen", null)
    if gs != null:
        var zb := G.bounds(gs).size.z
        _ok(zb > 0.10, "绿幕是绷出来的布、有折（深度 %.2fm），不是贴一张墙纸" % zb)
    var rig: Node3D = _props_built.get("studio_light_rig", null)
    if rig != null:
        var n_r := Props.lights_in(rig).size()
        _ok(n_r == 2, "灯架两盏菲涅尔都是真光源（实测 %d 盏：key 与 back）" % n_r)
    # ---- 类四合院 ----
    # 锚点账：floor 的件不许往地下长（竹子与格栅门都错过一次，错过就是下半截埋进地里）
    for pair in [["bamboo_cluster", "竹丛"], ["lattice_door", "格栅门"]]:
        var nd: Node3D = _props_built.get(String(pair[0]), null)
        if nd != null:
            var bb := G.bounds(nd)
            _ok(bb.position.y > -0.02 and bb.size.y > 1.5,
                "%s 从地面长起来（底 %.3f，高 %.2f）" % [String(pair[1]), bb.position.y, bb.size.y])
    # ceiling 的灯笼要整个挂在挂点**下面**，不然它会穿过天花板
    var lant: Node3D = _props_built.get("lantern_red", null)
    if lant != null:
        var lb := G.bounds(lant)
        _ok(lb.end.y <= 0.02, "红灯笼整件挂在天花板挂点之下（最高 %.3f）" % lb.end.y)
        var pfx := _fx(lant, "PlantFx")
        if pfx != null:
            var sway := lant.find_child("Sway", true, false) as Node3D
            var z0 := sway.rotation.z if sway != null else 0.0
            for i in 90:
                pfx._process(1.0 / 60.0)
            _ok(sway != null and absf(sway.rotation.z - z0) > 0.005,
                "灯笼真的在随风轻摆（1.5 秒转过 %.4f rad）" % absf(sway.rotation.z - z0))
        else:
            _ok(false, "灯笼挂了 PlantFx（借植物的风件）")
    # 月亮门是洞口：不挂碰撞，碰撞留给院墙自己
    var gate: Node3D = _props_built.get("moon_gate", null)
    if gate != null:
        _ok(gate.get_node_or_null("Body") == null,
            "月亮门不挂碰撞（走的是洞口，挡路的应该是院墙不是门）")


# ============================================================
#  10. 材质纪律
# ============================================================

func _material_discipline() -> void:
    var c1 := M.mat_count()
    Props.make("sofa_3seat", {"size": 64})
    Props.make("sofa_3seat", {"size": 64})
    var c2 := M.mat_count()
    _ok(c2 == c1, "重复造同一件不再新增材质（%d → %d）" % [c1, c2])
    # 被行为件驱动的材质必须是副本：改一盏灯不能把全屋的灯一起改
    var a: Node3D = _props_built["lamp_table"]
    var b: Node3D = Props.make("lamp_table", {"size": 64})
    add_child(b)
    var fa := _fx(a, "LampFx")
    var fb := _fx(b, "LampFx")
    if fa != null and fb != null:
        var ma: Material = (fa.get("filament") as MeshInstance3D).material_override
        var mb: Material = (fb.get("filament") as MeshInstance3D).material_override
        _ok(ma != mb, "两盏台灯的灯丝材质是两个对象（duplicate 生效）")
        var before: float = (mb as StandardMaterial3D).emission_energy_multiplier
        fa.call("set_on", false)
        for i in 40:
            fa._process(1.0 / 60.0)
        _ok(is_equal_approx((mb as StandardMaterial3D).emission_energy_multiplier, before),
            "关掉 A 灯不影响 B 灯的灯丝（%.2f 不变）" % before)
    b.queue_free()


# ============================================================
#  11. 实验场场景
# ============================================================

func _lab_start() -> void:
    var sc := load("res://scenes/prop_lab.tscn")
    _ok(sc != null, "prop_lab.tscn 能加载")
    if sc == null:
        _stage = 12
        return
    _lab_node = sc.instantiate()
    add_child(_lab_node)
    _lab_wait_ticks = 0


## 实验场是逐帧生成的（贴图首次生成很慢），所以这里只等它跑一段、断言"队列真的在推进"；
## 整表重建在阶段 3 已经做过，这里再来一遍要多花 3~4 分钟，不值。
func _lab_assert() -> void:
    _ok(_lab_node != null, "实验场实例化成功")
    if _lab_node == null:
        return
    var props: Array = []
    _collect_props(_lab_node, props)
    _ok(props.size() > 0, "实验场逐帧队列在出货（%d 帧里摆了 %d 件）" % [_lab_wait_ticks, props.size()])
    _ok(_lab_node.get_node_or_null("CamPivot/Camera3D") != null, "实验场有相机")
    var boxes := 0
    var br := _lab_node.get_node_or_null("WhiteboxCompare")
    if br != null:
        boxes = br.get_child_count()
    _ok(boxes > 0, "白模对照盒按注册表建了 %d 个" % boxes)
    var spots := {}
    var dup := 0
    var who := ""
    for n in props:
        var p3 := n as Node3D
        if not p3.has_meta("lab_slot"):
            continue           # 样板间里"台灯站在床头柜上"是演示，不参与查重
        var k := String(p3.get_meta("prop"))
        # 位置取实验场写在节点上的槽位，而不是 global_position 四舍五入：
        # 挂墙件会被往里挪 85mm，用取整后的坐标比会把"同一槽位的两种锚点"误判成撞位。
        var sp: Vector2 = p3.get_meta("lab_slot")
        var key2 := "%.2f|%.2f" % [sp.x, sp.y]
        if spots.has(key2):
            dup += 1
            if who == "":
                who = "%s 与 %s @ (%.1f, %.1f)" % [String(spots[key2]), k, sp.x, sp.y]
        spots[key2] = k
    # 不写成一行三元：`"a" % x if c else "b" % y` 在 GDScript 里的结合顺序不好读，
    # 这个文件的判据消息就是要人一眼看懂，不值得为此再省两行。
    var tail := ""
    if dup > 0:
        tail = "：%s" % who
    else:
        tail = "，共 %d 个槽位" % spots.size()
    _ok(dup == 0, "实验场没有两件成品站在同一个槽位（重叠 %d 处%s）" % [dup, tail])
    var has_env := false
    for c in _lab_node.get_children():
        if c is WorldEnvironment:
            has_env = true
    _ok(has_env, "实验场自带 WorldEnvironment（不靠 main.tscn 的环境）")
    _ok(_lab_node.get_node("Sun") != null, "实验场有方向光")


func _collect_props(n: Node, out: Array) -> void:
    if n.has_meta("prop"):
        out.append(n)
    for c in n.get_children():
        _collect_props(c, out)


# ============================================================
#  helper
# ============================================================

func _fx(n: Node, target: String) -> Node:
    if n.name == target:
        return n
    for c in n.get_children():
        var r := _fx(c, target)
        if r != null:
            return r
    return null


func _ok(cond: bool, label: String) -> void:
    _checks += 1
    if cond:
        print("  OK   ", label)
    else:
        _errors += 1
        print("[FAIL] ", label)


func _finish() -> void:
    if _finished:
        return
    _finished = true
    var total_tri := 0
    for k in _props_built.keys():
        total_tri += G.tri_count(_props_built[k] as Node3D)
    print("整表三角面合计 %d ｜ 材质 %d ｜ 贴图 %d" % [
        total_tri, M.mat_count(), Tex.cached_count()])
    print("断言 %d 项，失败 %d 项" % [_checks, _errors])
    get_tree().quit(_errors)
