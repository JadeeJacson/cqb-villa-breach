class_name ResultsScreen
extends CanvasLayer
## 结算屏：评级 + 统计 + 重开/回菜单。
##
## 排版规矩（2026-10-10 体检后立的，判据在 ui_kit.audit）：
## 旧版是一整列居中文字：统计块 17 行装进 240px 的框（竖溢 270px），
## 排行块 6 行装进 26px（竖溢 118px），两块的尾巴直接盖在两颗按钮上 ——
## 体检帧里"★ 解锁 三倍镜…"那行正压在「再来一次」上。
## 现在：评级在左、账目在右，两列各走各的容器；按钮贴底自成一区；
## 统计是真正的两列表格（旧版用空格堆，中文字宽不等，一列对不齐）。

const Ui := preload("res://scripts/ui/ui_kit.gd")
## 行动表：结算那句收尾台词按「图 × 玩法 × 结果」从这儿取（新脚本不进全局类表，只能 preload）
const Scenarios = preload("res://scripts/world/scenarios.gd")

signal restart_requested
signal menu_requested

const CX := Ui.FRAME.x * 0.5
const RANK_X := 225.0           # 左列中心：评级那个大字母 + 本地排行
const RANK_W := 330.0           # 左列宽：排行那行「第1名 S 00:03 命中100% 12杀 2026-10-05」要 330 才不折行
const BODY_X := 430.0           # 右列左边：账目与荣誉都排在这儿
const BODY_W := 630.0

var _root: Control
var _title: Label
var _rank: Label
var _rank_note: Label
var _stats: GridContainer
var _honor: VBoxContainer
var _best: VBoxContainer
var _body: VBoxContainer
var _left: VBoxContainer


func _ready() -> void:
    layer = 30
    _root = Control.new()
    _root.set_anchors_preset(Control.PRESET_FULL_RECT)
    _root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_root)
    _root.visible = false

    var dim := ColorRect.new()
    dim.color = Color(0.02, 0.02, 0.04, 0.86)
    dim.set_anchors_preset(Control.PRESET_FULL_RECT)
    dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _root.add_child(dim)

    _title = Ui.label_c(_root, "", Ui.S_TITLE, Ui.INK, CX, 34, 900, 36, true)

    # 左列：评级 + 本地排行。旧版所有东西挤在一列居中，统计块 17 行装进 240px 的框
    # （竖溢 270px），尾巴直接盖在两颗按钮上 —— 分成两列之后各自都装得下。
    _left = VBoxContainer.new()
    _left.name = "评级列"
    _left.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _left.position = Vector2(RANK_X - RANK_W * 0.5, 108)
    _left.size = Vector2(RANK_W, 420)
    _left.add_theme_constant_override("separation", 6)
    _root.add_child(_left)
    _rank = _center_row(_left, "S", Ui.S_DISPLAY, Ui.GOLD, RANK_W, RANK_X)
    _rank_note = _center_row(_left, "", Ui.S_TINY, Ui.MUTED, RANK_W, RANK_X)
    _spacer(_left, 18)
    _best = VBoxContainer.new()
    _best.name = "本地排行"
    _best.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _best.add_theme_constant_override("separation", 2)
    _left.add_child(_best)

    # 右列：账目（表格）+ 荣誉
    _body = VBoxContainer.new()
    _body.name = "账目列"
    _body.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _body.position = Vector2(BODY_X, 100)
    _body.size = Vector2(BODY_W, 440)
    _body.add_theme_constant_override("separation", 8)
    _root.add_child(_body)
    _stats = Ui.grid(2, Vector2(20, 4))
    _stats.name = "统计表"
    _body.add_child(_stats)
    _honor = VBoxContainer.new()
    _honor.name = "荣誉与解锁"
    _honor.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _honor.add_theme_constant_override("separation", 3)
    _body.add_child(_honor)

    # 按钮自成一区，贴底：再多的字也压不到它们
    var btns := VBoxContainer.new()
    btns.name = "按钮区"
    btns.mouse_filter = Control.MOUSE_FILTER_IGNORE
    btns.position = Vector2(CX - 150, 566)
    btns.size = Vector2(300, 120)
    btns.add_theme_constant_override("separation", 10)
    _root.add_child(btns)
    _mk_btn(btns, "再 来 一 次（R）", func() -> void: restart_requested.emit())
    _mk_btn(btns, "返 回 主 菜 单", func() -> void: menu_requested.emit())


func _center_row(parent: Control, text: String, sz: int, col: Color, w: float,
        cx: float, bold := false) -> Label:
    var l := Label.new()
    l.name = "L:" + text.left(10)
    l.text = text
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    l.custom_minimum_size = Vector2(w, 0)
    Ui.ink(l, sz, col, bold, 0)
    l.set_meta("cx", cx)      # 居中于谁：不声明的话 audit 判不了"到底正不正"
    parent.add_child(l)
    return l


func _spacer(parent: Control, h: float) -> void:
    var s := Control.new()
    s.mouse_filter = Control.MOUSE_FILTER_IGNORE
    s.custom_minimum_size = Vector2(0, h)
    parent.add_child(s)


func _line(parent: Control, text: String, sz: int, col: Color, wrap := true) -> Label:
    var l := Label.new()
    l.name = "L:" + text.left(10)
    l.text = text
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
    Ui.ink(l, sz, col, false, 0)
    parent.add_child(l)
    return l


func _mk_btn(parent: Control, text: String, cb: Callable) -> void:
    var b := Ui.button(parent, text, Ui.S_BODY)
    b.custom_minimum_size = Vector2(300, 44)
    b.pressed.connect(cb)


func show_result(result: Dictionary) -> void:
    _root.visible = true
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

    var won: bool = result["won"]
    var hk: int = int(result.get("hostage_killed", 0))
    var reason: String = String(result.get("reason", ""))
    # 标题一律中文、同一个前缀：旧版 "MISSION COMPLETE" 与 "K.I.A. — 任务失败" 中英混着来
    var fail_why := String({
        "truck_escaped": "卡车开走",
        "charge_detonated": "装置起爆",
        "hostage_died": "人质死亡",
    }.get(reason, "阵亡"))
    _title.text = "任务完成" if won else "任务失败 · %s" % fail_why
    _tint(_title, Ui.INK if won else Ui.DANGER)

    var rk: String = result["rank"]
    _rank.text = rk
    var rank_colors := {
        "S": Color(1.0, 0.85, 0.3),
        "A": Color(0.5, 0.95, 0.55),
        "B": Color(0.5, 0.75, 0.95),
        "C": Color(0.7, 0.72, 0.75),
        "F": Color(0.85, 0.3, 0.25),
    }
    _tint(_rank, rank_colors[rk])
    _rank_note.text = "本图 S 线 %ds" % int(result.get("par_s", 0)) \
        if float(result.get("par_s", 0.0)) > 0.0 else ""

    for c in _stats.get_children():
        c.queue_free()
    var acc: float = result["accuracy"]
    Ui.grid_row(_stats, "用时", GameManager.fmt_time(result["time"]), Ui.S_BODY, Ui.MUTED)
    Ui.grid_row(_stats, "击杀", "%d · 爆头 %d" % [result["kills"], result["headshots"]],
        Ui.S_BODY, Ui.MUTED)
    var sur := "%d" % result["surrenders"]
    if result["executed"] > 0:
        sur += " · 处决投降者 %d（评级封顶 B）" % result["executed"]
    Ui.grid_row(_stats, "投降", sur, Ui.S_BODY, Ui.MUTED,
        Ui.DANGER if result["executed"] > 0 else Ui.INK)
    var roe := int(result.get("roe_violations", 0))
    if roe > 0:
        Ui.grid_row(_stats, "交战违规", "%d 次 · 射击犹豫/举手者（评级封顶 B）" % roe,
            Ui.S_BODY, Ui.MUTED, Ui.DANGER)
    Ui.grid_row(_stats, "逮捕", "%d · 铐走比击毙值钱，过半才够格 S/A" % result["arrests"],
        Ui.S_BODY, Ui.MUTED)
    Ui.grid_row(_stats, "命中率", "%.1f%% · %d / %d 发" % [
        acc * 100.0, result["shots_hit"], result["shots_fired"]], Ui.S_BODY, Ui.MUTED)
    Ui.grid_row(_stats, "受击", "%d 次" % int(result["damage_taken"]), Ui.S_BODY, Ui.MUTED)
    var ht: int = int(result.get("hostage_total", 0))
    if ht > 0:
        Ui.grid_row(_stats, "人质", "%d / %d 救出 · %s" % [
            int(result.get("hostage_rescued", 0)), ht,
            ("伤亡 %d —— 这就是失败的原因" % hk) if hk > 0 else "全救出来才算干净行动"],
            Ui.S_BODY, Ui.MUTED, Ui.DANGER if hk > 0 else Ui.INK)
    var et: int = int(result.get("evidence_total", 0))
    if et > 0:
        var got: int = int(result.get("evidence_taken", 0))
        Ui.grid_row(_stats, "物证", "%d / %d 收走 · %s" % [got, et,
            "铁证如山，这案子办得干净" if got >= et else "人清完了却没带走证据，定罪缺一把抓手"],
            Ui.S_BODY, Ui.MUTED)

    # 荣誉 / 解锁 / 收尾台词 / 生涯：右列下面这一段，一行一件事
    for c in _honor.get_children():
        c.queue_free()
    var badges: Array = result.get("badges", [])
    if not badges.is_empty():
        _line(_honor, "★ " + " · ".join(badges), Ui.S_BODY, Ui.GOLD)
    var dark: Array = result.get("badges_dark", [])
    if not dark.is_empty():
        # 耻辱柱单独一行，且不跟金牌那行混在一起
        _line(_honor, "! 耻辱 · " + " · ".join(dark), Ui.S_BODY, Ui.DANGER)
    var anew: Array = result.get("ach_new", [])
    if not anew.is_empty():
        _line(_honor, "★ 新成就 · %s（在「战功与称号」里看全）" % " · ".join(anew),
            Ui.S_BODY, Ui.GOLD)
    # 记进生涯档案：这一局打出来的解锁当场生效，下一局出发前就能选
    var fresh: Array[String] = GameState.apply_career(result)
    for u in fresh:
        _line(_honor, "解锁 · %s（主菜单「装备」里现在能选了）" % u, Ui.S_TINY, Ui.OK)

    # 行动收尾那句台词：按「这张图 × 这种玩法 × 这一局的结果」从行动表里取。
    # 清剿行在表里故意留空串 —— 制作人验过的那局结算屏一个字不变。
    var debrief := _debrief_line(result, won, reason)
    if debrief != "":
        _line(_honor, "「%s」" % debrief, Ui.S_BODY, Ui.MUTED)
    _line(_honor, GameState.career_text(), Ui.S_TINY, Ui.MUTED)

    for c in _best.get_children():
        c.queue_free()
    var date_str := Time.get_date_string_from_system()
    if result["daily"] and GameState.best_scores.has(date_str):
        _line(_best, "每日挑战 · 今日最佳 %s" % GameState.best_scores[date_str], Ui.S_TINY, Ui.GOLD)
    elif result["daily"]:
        _line(_best, "每日挑战 · 今日首次成绩", Ui.S_TINY, Ui.MUTED)
    else:
        # 普通模式：进 TOP5 榜
        var place: int = GameState.add_record(result)
        if place > 0:
            _line(_best, "★ 新纪录 —— 本地排行第 %d 名" % place, Ui.S_BODY, Ui.GOLD)
        var lb := GameState.records_text(3)
        if lb != "":
            _line(_best, "本地排行", Ui.S_TINY, Ui.MUTED)
            for rline in lb.split("\n"):
                # records_text 用连续空格分栏，中文非等宽 → 在这儿折成「 · 」再排，
                # 省下的宽度刚好让一行不折成两行
                var cols := PackedStringArray(String(rline).split("  ", false))
                _line(_best, " · ".join(cols), Ui.S_TINY, Ui.MUTED)


## 收尾台词的取法与判档：与 objective_director.debrief() 同一套 key，
## 但这里不碰导演（结算屏只读字典与表）。
func _debrief_line(result: Dictionary, won: bool, reason: String) -> String:
    var row: Dictionary = Scenarios.lookup(GameState.mission, GameState.op)
    if typeof(row.get("debrief", "")) != TYPE_DICTIONARY:
        return ""
    var key := "win"
    if not won:
        key = "detonated" if reason == "charge_detonated" \
                else ("hostage" if reason == "hostage_died" else "lose")
    return String((row["debrief"] as Dictionary).get(key, ""))


func _tint(l: Control, col: Color) -> void:
    l.add_theme_color_override("font_color", col)


func _unhandled_input(event: InputEvent) -> void:
    if _root.visible and event.is_action_pressed("restart"):
        restart_requested.emit()
