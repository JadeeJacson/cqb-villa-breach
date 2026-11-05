extends Node
## 目标导演：把「这一局要干什么」变成运行时的东西 —— 读秒、数人、判收工、给 HUD 说话。
##
## 分工是刻意的：
##   scenarios.gd   静态表（每种玩法在每张图上的锚点、波次、读秒、剧情文案）
##   objectives.gd  判据纯函数（胜负/圈内外/牵引/刷人合格线）
##   本文件         只负责「攒状态 + 报收工」，自己不写任何一条判据
## 于是回归可以直接喂数字给 objectives.gd 验规则，也可以真开一局验接线是不是活的 ——
## 这两件事分开才验得出「判据不是摆设」。
##
## 清剿（SWEEP）这一局里导演基本不做事：`takes_over_clear_rule()` 返回 false，
## GameManager 还是走它原来那条「人人有下场」的判据。这是给制作人 2026-10-06 验过的那一局留的闸门：
## 加四种玩法，不该把那局的收工条件重判一遍。

const Objectives = preload("res://scripts/world/objectives.gd")
const Scenarios = preload("res://scripts/world/scenarios.gd")
const Reinforcements = preload("res://scripts/world/reinforcements.gd")
const Charge = preload("res://scripts/world/charge.gd")
## Bot 学习 P0 遥测（只记账不参与判定）
const Telemetry = preload("res://scripts/telemetry/telemetry_recorder.gd")

var op := Objectives.SWEEP
var row: Dictionary = {}
## gm 故意不写类型：跨脚本属性访问在 GDScript 2 里对已知类型是编译期检查，
## 写死 Node 反而读不到 GameManager 的字段；留成动态类型，用的地方一律 int()/float() 收口，
## 不让 := 去猜一个 Variant 的类型（那会直接 parse error）。
var gm = null
var map_script = null
var host: Node3D = null

var evacuated := 0           # 解救：已经走到撤离点的人数
var rescued := 0             # 已扶起的人质数（不分玩法都记：清剿收工要用人质账）
var held := 0.0              # 守点：累计站圈秒数
var defused := false         # 突袭：装置拆掉了
var _exfil_orders := 0       # 割带后被派去撤离的人质数
var _charge = null
var _rein = null
var _markers: Array[Node3D] = []
var _started := false
var _zone_inside := false
## 场上台本：每个 key 一局只播一次（重播会比没有更烦）
var _beats_seen := {}


## 播一句场上剧情。没有这一栏的行动（清剿）一句都不发 —— 那一局的播报与接系统之前逐字相同。
func _beat(key: String) -> void:
    var b: Dictionary = row.get("beats", {})
    if b.is_empty() or _beats_seen.has(key):
        return
    var text := String(b.get(key, ""))
    if text == "":
        return
    _beats_seen[key] = true
    EventBus.objective_beat.emit(text, key == "fuse30" or key == "last30")
    Telemetry.evt("objective", {"key": key, "op": op})


func setup(host_node: Node3D, game_manager, builder, mission: int, choice: int) -> void:
    host = host_node
    gm = game_manager
    map_script = builder
    op = clampi(choice, 0, Objectives.count() - 1)
    row = Scenarios.lookup(mission, op)
    if builder.has_method("configure_scenario"):
        row = builder.configure_scenario(row, host_node)
    op = int(row.get("op", op))          # 这张图没排这种玩法时，表会把它夹回清剿

func _ready() -> void:
    add_to_group("op_director")
    EventBus.hostage_rescued.connect(_on_hostage_rescued)
    EventBus.hostage_evacuated.connect(_on_hostage_evacuated)
    EventBus.charge_defused.connect(_on_charge_defused)
    EventBus.reinforcement_spawned.connect(_on_reinforcement)
    run_started_hook()


func run_started_hook() -> void:
    EventBus.run_started.connect(_on_run_started)


func _on_run_started() -> void:
    if _started:
        return
    _started = true
    _build_markers()
    if op == Objectives.RAID:
        _spawn_charge()
    if op == Objectives.HOLD:
        _start_reinforcements()


## 只有清剿之外的玩法接管收工判据
func takes_over_clear_rule() -> bool:
    return bool(row.get("villa_extraction",false)) or Objectives.replaces_clear(op)


func snapshot() -> Dictionary:
    return {
        "op": op,
        "handled": _gi("_handled"),
        "enemy_total": _gi("enemy_total"),
        "evacuated": evacuated,
        "rescued": rescued,
        "hostage_total": _gi("hostage_total"),
        "held": held,
        "hold_seconds": float(row.get("hold_seconds", 0.0)),
        "defused": defused,
        "evidence_taken": _gi("evidence_taken"),
        "evidence_need": evidence_need(),
    }


## 问 GameManager 要一个整数字段。`_handled` 是字典，字典的"大小"才是我们要的计数
func _gi(key: String) -> int:
    if gm == null:
        return 0
    var v = gm.get(key)
    if v is Dictionary:
        return (v as Dictionary).size()
    return int(v)


func evidence_need() -> int:
    var n := int(row.get("evidence_need", -1))
    return n if n >= 0 else _gi("evidence_total")


func is_complete() -> bool:
    if bool(row.get("villa_extraction",false)):
        var actor:=get_tree().get_first_node_in_group("player") as Node3D
        var zone: Dictionary=row.exfil
        # 清剿收工（制作人 2026-11-01 口径）：敌人全处理 + 人质全扶起 + 撤离圈站人。
        # 物证不是必要条件 —— 选收的物证仍进结算与解锁，但不再是一道门。
        return actor!=null and Objectives.sweep_done(_gi("_handled"),_gi("enemy_total")) \
                and _hostages_done() \
                and Objectives.inside_zone(actor.global_position,zone.center,zone.radius,GameState.mission)
    return Objectives.is_complete(op, snapshot())


## 这局有人质才参与判定：全部扶起算处理完（死一个这局早就判负了）
func _hostages_done() -> bool:
    var tot := _gi("hostage_total")
    return tot <= 0 or rescued >= tot


# ============================================================
#  每帧：站圈计时 + 收工判定
# ============================================================

func _process(delta: float) -> void:
    if not _started or gm == null or not gm.is_running:
        return
    var player := get_tree().get_first_node_in_group("player") as Node3D
    if op == Objectives.HOLD:
        var z: Dictionary = row.get("hold", {})
        if not z.is_empty() and player != null:
            _zone_inside = Objectives.inside_zone(player.global_position,
                    z["center"] as Vector3, float(z["radius"]), GameState.mission)
            if _zone_inside:
                held += delta
        var need := float(row.get("hold_seconds", 0.0))
        EventBus.hold_timer.emit(maxf(0.0, need - held))
        if held >= need * 0.5:
            _beat("half")
        if need - held <= 30.0:
            _beat("last30")
    elif op == Objectives.RAID and _charge != null and int(_charge.get("phase")) == 1:
        # 只在还读着秒的时候提醒：拆完之后剩余时间停在那个数字上，不守这条会补一句"还剩一分钟"
        var left := float(_charge.get("fuse_left"))
        if left <= 60.0:
            _beat("fuse60")
        if left <= 30.0:
            _beat("fuse30")
    if is_complete():
        _started = false              # 只报一次
        gm.report_objective_win()


# ============================================================
#  解救：割带 → 跟紧你 → 走到撤离点
# ============================================================

func _on_hostage_rescued(hostage: Node) -> void:
    rescued += 1
    if op != Objectives.RESCUE:
        return
    var z: Dictionary = row.get("exfil", {})
    if z.is_empty():
        return
    _exfil_orders += 1
    hostage.order_evac(z["center"] as Vector3, float(z["radius"]))
    _beat("cut_first")


func _on_hostage_evacuated(_hostage: Node) -> void:
    if op == Objectives.RESCUE:
        evacuated += 1
        if evacuated == 1:
            _beat("evac_one")


## 增援到达：第一波与末波各播一句。用"波次编号"而不是"第几个人"，
## 因为一波可能一次进来三个人，播报要跟着指挥台的节奏走、不是每尸体一句
func _on_reinforcement(_pos: Vector3, wave: int) -> void:
    if op != Objectives.HOLD:
        return
    if wave == 0:
        _beat("wave1")
    elif wave >= int(row.get("waves", []).size()) - 1:
        _beat("wavelast")


# ============================================================
#  突袭：装置
# ============================================================

func _spawn_charge() -> void:
    var z: Dictionary = row.get("charge", {})
    if z.is_empty():
        return
    var at: Vector3 = z["center"]
    var c := Charge.new()
    c.name = "Charge"
    host.add_child(c)
    # 盒子摆在锚点之上一点点：锚点是"人站得上的地面点"，装置的中心要在它上面半格
    c.setup(at + Vector3.UP * 0.13, fuse_seconds(), float(row.get("defuse_hold", 3.0)))
    c.arm(fuse_seconds())
    _charge = c


## 引信长度就是行动表里那个数，**不随难度变**：
## 难度改的是来多少人、多疼、多准（与 V3.3「速度类不参与倍率」同一条纪律），
## 而这里还压着一条硬约束 —— B 档分数线必须永远短于引信，否则那条线在任何一档都够不着。
func fuse_seconds() -> float:
    return float(row.get("fuse", 0.0))


func _on_charge_defused(_c: Node) -> void:
    defused = true
    _beat("defused")


## 起爆由 GameManager 接（它才有 is_running / 慢动作那一套），导演只供文案
func detonated_text() -> String:
    return String(row.get("debrief", {}).get("detonated", "装置起了爆"))


# ============================================================
#  守点：增援
# ============================================================

func _start_reinforcements() -> void:
    var z: Dictionary = row.get("hold", {})
    if z.is_empty():
        return
    # 场上活人上限 = 这一档清剿局的总人数（9/12/14）：
    # 不另立一套"增援难度"语义，守点局最挤的时候也就跟那一局一样挤 ——
    # V2.8 那套避让只在 ≤14 人的场面里量过，别把 20 人塞进别墅的门厅
    var cap: int = int(GameState.diff_cfg().get("enemies", 12))
    _rein = Reinforcements.new()
    _rein.name = "Reinforcements"
    add_child(_rein)
    _rein.setup(host, gm, map_script, row.get("ingress", []),
            Scenarios.scaled_waves(row.get("waves", []), GameState.diff_cfg()),
            cap, z["center"] as Vector3)
    _rein.start()


func waves_in() -> int:
    return _rein.spawned if _rein != null else 0


func rein_ref() -> Node:
    return _rein


# ============================================================
#  地标：撤离圈 / 守圈环，玩家得看得见目标在哪，不然目标就是句文案
# ============================================================

func _build_markers() -> void:
    if op == Objectives.RESCUE or bool(row.get("villa_extraction",false)):
        var z: Dictionary = row.get("exfil", {})
        if not z.is_empty():
            _ring(z["center"] as Vector3, float(z["radius"]),
                    Color(0.30, 0.92, 0.55), true)
            _beam(z["center"] as Vector3, Color(0.30, 0.92, 0.55))
    elif op == Objectives.HOLD:
        var z: Dictionary = row.get("hold", {})
        if not z.is_empty():
            _ring(z["center"] as Vector3, float(z["radius"]), Color(0.95, 0.72, 0.20), false)


## 地上的圈：TorusMesh 躺平。这个 4.7 里它能写的四个属性是
## `inner_radius` / `outer_radius` / `rings` / `ring_segments`（用 get_property_list() 问出来的）——
## 写成 3.x 的 `inner` / `outer` / `sides` **不报编译错**，只在运行时打 Invalid assignment，
## 结果是圈根本没画出来：玩家看不见目标在哪，"目标"就退化成一句文案。
func _ring(at: Vector3, radius: float, col: Color, _solid: bool) -> void:
    var mi := MeshInstance3D.new()
    var torus := TorusMesh.new()
    torus.inner_radius = maxf(0.2, radius - 0.22)
    torus.outer_radius = radius
    torus.rings = 24
    torus.ring_segments = 8
    mi.mesh = torus
    mi.material_override = Effects.mat(col, col * 1.6, 0.5, 0.2)
    mi.position = at + Vector3.UP * 0.06
    mi.rotation_degrees = Vector3(90, 0, 0)
    host.add_child(mi)
    _markers.append(mi)


## 光柱：撤离点要在屋里瞄一眼就找得着，靠一圈地上的环在远距离根本看不见
func _beam(at: Vector3, col: Color) -> void:
    var mi := MeshInstance3D.new()
    var cyl := CylinderMesh.new()
    cyl.top_radius = 0.22
    cyl.bottom_radius = 0.22
    cyl.height = 6.0
    mi.mesh = cyl
    var m := StandardMaterial3D.new()
    m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    m.albedo_color = Color(col.r, col.g, col.b, 0.16)
    m.emission_enabled = true
    m.emission = col * 0.9
    m.emission_energy_multiplier = 1.4
    mi.material_override = m
    mi.position = at + Vector3.UP * 3.0
    host.add_child(mi)
    _markers.append(mi)


# ============================================================
#  HUD / 简报 / 结算文案
# ============================================================

## 空字符串＝让 HUD 用它原来那套渲染（清剿局一个字都不变）
## HUD 目标行：分两段送 —— 头一段是"主目标"（大字），其余是子目标（小字）。
## 分段符「　·　」是与 hud.gd:_process 的切法绑定的契约：改这里必须同时改那里。
## （hud 用 split("　·　")，所以这里别换成半角空格，否则整行会挤进主目标那一栏。）
func objective_line() -> String:
    if bool(row.get("villa_extraction",false)):
        var line := "制服 %d/%d" % [_gi("_handled"),_gi("enemy_total")]
        var tot := _gi("hostage_total")
        if tot > 0:
            line += "　·　人质 %d/%d" % [mini(rescued,tot), tot]
        return line + "　·　前院绿圈撤离"
    match op:
        Objectives.RESCUE:
            var tied := _tied_hostages()
            var tot: int = _gi("hostage_total")
            var s := "撤离 %d / %d" % [evacuated, tot]
            if tied > 0:
                s += "　·　%d 人待解救" % tied
            return s + "　·　跟紧他们，8m 外他会停下等你"
        Objectives.HOLD:
            var need := float(row.get("hold_seconds", 0.0))
            return "守住 %s　%.0f / %.0fs　·　%s　·　增援 %d 人已到" % [
                String(row.get("hold_name", "指定区域")), held, need,
                ("圈内" if _zone_inside else "圈外 · 表不走"), waves_in()]
        Objectives.RAID:
            return "拆弹 %s　·　证据 %d / %d　·　按住 F 拆" % [
                ("已拆" if defused else "读秒中"), _gi("evidence_taken"), evidence_need()]
    return ""


func timer_line() -> String:
    match op:
        Objectives.HOLD:
            if _zone_inside:
                return "收工还有 %.0f s" % maxf(0.0, float(row.get("hold_seconds", 0.0)) - held)
            return "站进圈里才开始计时"
        Objectives.RAID:
            if defused:
                return "装置已拆"
            if _charge != null:
                return "装置 %.0f s 后起爆" % float(_charge.get("fuse_left"))
        Objectives.RESCUE:
            return "把 %d 人带到绿圈" % maxi(0, _gi("hostage_total") - evacuated)
    return ""


func _tied_hostages() -> int:
    var n := 0
    for h in get_tree().get_nodes_in_group("hostages"):
        if h != null and h.get("state") != null and int(h.get("state")) == 0:
            n += 1
    return n


func briefing_head() -> String:
    return "%s · %s" % [String(row.get("name", "")), String(row.get("rule", Objectives.rule(op)))]


## 简报里的剧情段：情报、动机、以及"为什么这局不能照上一局那么打"
func story_lines() -> Array:
    var out: Array = []
    for s in row.get("story", []):
        out.append(String(s))
    return out


func debrief(result: Dictionary) -> String:
    var d: Dictionary = row.get("debrief", {})
    if bool(result.get("won", false)):
        return String(d.get("win", ""))
    var reason := String(result.get("reason", ""))
    if reason == "charge_detonated":
        return String(d.get("detonated", ""))
    if reason == "hostage_died":
        return String(d.get("hostage", ""))
    return String(d.get("lose", ""))
