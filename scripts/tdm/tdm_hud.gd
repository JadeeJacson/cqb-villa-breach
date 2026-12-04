extends CanvasLayer
## 独立死斗的只读表现层。Tab 调 set_scoreboard；Esc/暂停、复活与结算由 match 处理。
## 坐标遵循 Ui.FRAME；沿用项目 canvas_items + keep，不再按物理窗口二次缩放。

signal restart_requested
signal menu_requested
signal resume_requested

const Ui := preload("res://scripts/ui/ui_kit.gd")
const TdmCareer = preload("res://scripts/tdm/tdm_career.gd")
const TdmRank = preload("res://scripts/tdm/tdm_rank.gd")
const CombatStyle = preload("res://scripts/tdm/combat_style.gd")
const EffectCover = preload("res://scripts/tactics/effect_occlusion.gd")
const BLUE := Color("68b9f0")
const ORANGE := Color("f5a064")
const CX := Ui.FRAME.x * 0.5
const FEED_MAX := 5

var _match_node: Node
var _setup_called := false
var _snapshot: Dictionary = {}
var _phase := ""
var _scoreboard_requested := false
var _player_row: Dictionary = {}
var _hit_left := 0.0
var _kill_left := 0.0
var _hit_killed := false

var _root: Control
var _top: Control
var _combat: Control
var _overlay: Control
var _board: Panel
var _board_note: Label
var _flash_white: ColorRect
var _dialog: PanelContainer
var _result: Control
var _scores: Array[Label] = []
var _score_bars: Array[ColorRect] = []
var _score_heads: Array[Label] = []
## 个人战（FFA）十人排名榜：与团队双列 5+5 并存，按快照 mode 切换可见性。
var _ffa_rows: Array[Dictionary] = []
var _ffa_heads: Array[Label] = []
var _team_col_heads: Array[Label] = []
var _clock: Label
var _limit: Label
var _hp: Label
var _hp_fill: ColorRect
var _ammo: Label
var _reserve: Label
var _weapon: Label
var _protection: Panel
var _protection_text: Label
var _death: Panel
var _respawn: Label
var _death_hint: Label
var _reticle: Control
var _kill_text: Label
var _feed_rows: Array[Dictionary] = []
var _team_heads: Array[Label] = []
var _board_rows: Array[Dictionary] = []
var _personal: Label
var _top_title: Label
var _style_label: Label
var _control_hint: Label
var _result_foot: Label
var _announce_label: Label
var _announce_left := 0.0
var _death_info: Label
var _death_left := 0.0
var _zone_label: Label
var _round_label: Label
var _objective_label: Label
var _interaction_label: Label
var _result_title: Label
var _result_subtitle: Label
var _result_restart: Button
var _dialog_title: Label
var _dialog_message: RichTextLabel
var _resume_button: Button
var _restart_button: Button
var _menu_button: Button


func setup(match_node: Node) -> void:
    _match_node = match_node
    _setup_called = true
    _hit_left = 0.0
    _kill_left = 0.0
    _scoreboard_requested = false
    if is_node_ready():
        _refresh()


func set_scoreboard(show: bool) -> void:
    _scoreboard_requested = show
    if is_node_ready():
        _sync_visibility()
        if _board.visible:
            _update_board()


func _ready() -> void:
    layer = 30
    process_mode = Node.PROCESS_MODE_ALWAYS
    _build()
    EventBus.hit_confirmed.connect(_on_hit_confirmed)
    EventBus.explosion.connect(_on_flash_explosion)
    _refresh()


func _exit_tree() -> void:
    if EventBus.hit_confirmed.is_connected(_on_hit_confirmed):
        EventBus.hit_confirmed.disconnect(_on_hit_confirmed)
    if EventBus.explosion.is_connected(_on_flash_explosion):
        EventBus.explosion.disconnect(_on_flash_explosion)


func _process(delta: float) -> void:
    var was_hit := _hit_left > 0.0
    _hit_left = maxf(0.0, _hit_left - delta)
    _kill_left = maxf(0.0, _kill_left - delta)
    if _flash_white != null and _flash_white.modulate.a > 0.0:
        # 致盲白屏自然衰减（峰值 0.72 ≈ 0.8 秒可视，与主 HUD 口径一致）
        _flash_white.modulate.a = maxf(0.0, _flash_white.modulate.a - delta * 0.9)
    _refresh()
    _kill_text.visible = _kill_left > 0.0 and bool(_player_row.get("alive", false))
    _kill_text.modulate.a = minf(1.0, _kill_left / 0.18)
    if _death_left > 0.0:
        _death_left = maxf(0.0, _death_left - delta)
    if _announce_left > 0.0:
        _announce_left = maxf(0.0, _announce_left - delta)
        _announce_label.visible = _announce_left > 0.0
        _announce_label.modulate.a = minf(1.0, _announce_left / 0.45)
        _announce_label.position.y = 128.0 - (1.0 - minf(1.0, _announce_left / 1.5)) * 14.0
    if was_hit:
        _reticle.queue_redraw()


func _read_snapshot() -> Dictionary:
    if not _setup_called:
        return {"phase": "loading"}
    if not is_instance_valid(_match_node) or _match_node.is_queued_for_deletion():
        return {"phase": "error", "error": "比赛节点已不可用，请重开或返回主菜单。"}
    if not _match_node.has_method("get_snapshot"):
        return {"phase": "error", "error": "比赛未提供 get_snapshot() 接口。"}
    var value: Variant = _match_node.call("get_snapshot")
    if not value is Dictionary:
        return {"phase": "error", "error": "无法读取比赛快照：返回值不是 Dictionary。"}
    var data: Dictionary = value
    if String(data.get("phase", "")) not in ["loading", "running", "paused", "finished", "error"]:
        return {"phase": "error", "error": "比赛快照缺少有效 phase。"}
    return data


func _refresh() -> void:
    _snapshot = _read_snapshot()
    _player_row = {}
    for entry in _array_field("roster"):
        if entry is Dictionary and bool(entry.get("player", false)):
            _player_row = entry
            break
    var next_phase := String(_snapshot.get("phase", "loading"))
    var phase_changed := next_phase != _phase
    if phase_changed:
        _phase = next_phase
        if _phase != "running":
            _scoreboard_requested = false
            _hit_left = 0.0
            _kill_left = 0.0
            _reticle.queue_redraw()
            # 即使 match 出错或已经释放，返回菜单的按钮仍能点击。
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    _sync_visibility()
    _update_top()
    if _combat.visible:
        _update_combat()
        _update_feed()
    if _board.visible:
        _update_board()
    if _result.visible:
        _update_result()
    if _dialog.visible:
        _update_dialog()
    if phase_changed:
        if _phase == "paused":
            _resume_button.grab_focus()
        elif _phase in ["loading", "error"]:
            _menu_button.grab_focus()
        elif _phase == "finished":
            _result_restart.grab_focus()


func _sync_visibility() -> void:
    var playing := _phase == "running"
    var scoreboard := playing and _scoreboard_requested
    var modal := _phase in ["loading", "paused", "finished", "error"]
    _top.visible = playing
    _combat.visible = playing and not scoreboard
    _overlay.visible = modal or scoreboard
    _overlay.mouse_filter = Control.MOUSE_FILTER_STOP if modal else Control.MOUSE_FILTER_IGNORE
    _board.visible = scoreboard or _phase == "finished"
    _dialog.visible = _phase in ["loading", "paused", "error"]
    _result.visible = _phase == "finished"


func _array_field(key: String) -> Array:
    var value: Variant = _snapshot.get(key, [])
    return value if value is Array else []


func _score(team: int) -> int:
    var values := _array_field("scores")
    return maxi(0, int(values[team])) if team < values.size() else 0


func _combat_style() -> String:
    return CombatStyle.validated(_snapshot.get("style", CombatStyle.DEFAULT))


func _update_top() -> void:
    _top_title.text = "%s / %s" % [String(_snapshot.get("map_name", "")),
        String(_snapshot.get("mode_name", "团队死斗"))]
    _top_title.tooltip_text = _top_title.text
    _style_label.text = "%s · 单机 5v5" % CombatStyle.display_name(_combat_style())
    _style_label.tooltip_text = CombatStyle.description(_combat_style())
    var demolition := String(_snapshot.get("mode", "")) == "demolition"
    var ffa := String(_snapshot.get("mode", "")) == "ffa"
    if demolition:
        _style_label.text = "%s · %s" % [String(_snapshot.get("role", "")), CombatStyle.display_name(_combat_style())]
        if bool(_snapshot.get("training", false)):
            _style_label.text += " · 训练"
    elif ffa:
        _style_label.text = "%s · 单机 10 人混战" % CombatStyle.display_name(_combat_style())
    var mobile := _combat_style() == CombatStyle.MOBILE
    var hints: Array[String] = ["WASD 移动"]
    if mobile:
        hints.append("Shift 冲刺")
    hints.append("C 蹲下" + ("（冲刺中再按＝滑铲）" if mobile else ""))
    hints.append("左键 开火")
    if mobile:
        hints.append("右键 ADS")
        hints.append("G 闪光 · B 破片")
    hints.append("R 换弹")
    hints.append("1/2/3 换武器")
    if demolition:
        hints.append("F 安放 / 拆除 / 拾取")
        hints.append("V 队友观战")
    else:
        hints.append("F 开门 / 关门")
    hints.append("Tab 战绩 · Esc 暂停")
    _control_hint.text = " · ".join(hints)
    if _board_note != null:
        _board_note.text = "3 秒复活 · 2 秒保护（开火取消） · %s · 独立生涯" % [
            "无友伤 / 逮捕 / 救援 · G 闪光 · B 破片" if mobile else "无友伤 / 逮捕 / 投降 / 救援 · 无投掷"]
        if demolition:
            _board_note.text = "先赢 5 回合 · 第 5 回合换边 · 阵亡后 V 切换队友 · 爆破禁用自由观战"
            if bool(_snapshot.get("training", false)):
                _board_note.text = "爆破训练 · 第 2 回合换边 · 先赢 2 回合 · 不计生涯 · V 队友观战"
        elif ffa:
            _board_note.text = "十人混战各自为战 · 3 秒复活 · 2 秒保护（开火取消） · 率先达标或时限最高分者胜 · 独立生涯"
    _limit.text = String(_snapshot.get("limit_text", "100 杀获胜"))
    var zone: Variant = _snapshot.get("zone", {})
    if zone is Dictionary and not (zone as Dictionary).is_empty():
        var center: Vector3 = (zone as Dictionary).get("center", Vector3.ZERO)
        var near := "无人"
        for team in 2:
            if int(_score(team)) >= 0 and _zone_holds(team):
                near = "蓝队" if team == 0 else "橙队"
        _zone_label.text = "占点 %s · 轮换 %ds" % [near, ceili(float((zone as Dictionary).get("left", 0.0)))]
        _zone_label.visible = true
    else:
        _zone_label.visible = false
    _round_label.visible = demolition
    _objective_label.visible = demolition
    if demolition:
        var bomb: Dictionary = _snapshot.get("bomb", {}) if _snapshot.get("bomb", {}) is Dictionary else {}
        var phase := String(bomb.get("phase", ""))
        var site := String(bomb.get("site", ""))
        _round_label.text = "第 %d 回合 · %s%s" % [int(bomb.get("round", 0)),
            String(bomb.get("phase_label", phase)), " · %s 包点" % site if not site.is_empty() else ""]
        _objective_label.text = _bomb_objective(bomb, phase)

    var limit := maxi(1, int(_snapshot.get("limit", 100)))
    _score_heads[0].text = "本人" if ffa else "蓝队"
    _score_heads[1].text = "全场最高" if ffa else "橙队"
    if ffa:
        # 个人战：左＝本人击杀，右＝全场最高（含本人）；条长按达标进度。
        var values := _array_field("scores")
        var top := 0
        for v in values:
            top = maxi(top, int(v))
        _scores[0].text = str(_score(0))
        _scores[1].text = str(top)
        _score_bars[0].size.x = 144.0 * clampf(float(_score(0)) / float(limit), 0.0, 1.0)
        _score_bars[1].size.x = 144.0 * clampf(float(top) / float(limit), 0.0, 1.0)
    else:
        for team in 2:
            _scores[team].text = str(_score(team))
            _score_bars[team].size.x = 144.0 * clampf(float(_score(team)) / float(limit), 0.0, 1.0)
    var seconds := maxi(0, ceili(float(_snapshot.get("remaining", 0.0))))
    _clock.text = "%02d:%02d" % [floori(float(seconds) / 60.0), seconds % 60]
    _clock.add_theme_color_override("font_color", Ui.WARN if seconds <= 60 else Ui.INK)


## 硬点占方：占点模式下 zone_hold 由 match 写进快照。
func _zone_holds(team: int) -> bool:
    return bool(_snapshot.get("zone_hold_%d" % team, false))


func _bomb_objective(bomb: Dictionary, phase: String) -> String:
    var role := String(_snapshot.get("role", ""))
    var state := String(bomb.get("bomb_state", "none"))
    var site := String(bomb.get("site", ""))
    match phase:
        "prepare":
            return "准备阶段 · %d 秒后交火" % maxi(0, ceili(float(bomb.get("remaining", 0.0))))
        "round_end":
            return "%s · %d 秒后下一回合" % [String(bomb.get("reason_label", "回合结束")),
                maxi(0, ceili(float(bomb.get("remaining", 0.0))))]
        "match_end":
            return "比赛结束"
        "planted":
            if role == "防守方":
                return "炸弹已安放 %s · 前往拆除" % site
            return "守住 %s 包点 · 等待引爆" % site
        "live":
            if role == "进攻方":
                if state == "carried":
                    return "携带炸弹 · 前往 A / B 包点"
                if state == "dropped":
                    return "炸弹已掉落 · 立即回收"
            return "阻止进攻方安放炸弹"
    return ""


func _update_combat() -> void:
    var alive := not _player_row.is_empty() and bool(_player_row.get("alive", false))
    var hp := maxf(0.0, float(_snapshot.get("hp", 0.0)))
    _hp.text = str(ceili(hp))
    _hp.add_theme_color_override("font_color", Ui.DANGER if hp <= 25.0 else Ui.INK)
    _hp_fill.size.x = 196.0 * clampf(hp / 100.0, 0.0, 1.0)
    _hp_fill.color = Ui.DANGER if hp <= 25.0 else BLUE
    _ammo.text = str(maxi(0, int(_snapshot.get("ammo", 0))))
    _ammo.add_theme_color_override("font_color", Ui.WARN if int(_snapshot.get("ammo", 0)) == 0 else Ui.INK)
    _reserve.text = "/ %d" % maxi(0, int(_snapshot.get("reserve", 0)))
    _weapon.text = _one_line(String(_snapshot.get("weapon", "")))
    var protection := maxf(0.0, float(_snapshot.get("protection", 0.0)))
    _protection.visible = alive and protection > 0.0
    _protection_text.text = "复活保护 %.1f 秒 · 开火即取消" % protection
    _death.visible = not _player_row.is_empty() and not alive
    _respawn.text = "重返战场 · %d 秒" % maxi(0, ceili(float(_player_row.get("respawn", 0.0))))
    if String(_snapshot.get("mode", "")) == "demolition":
        _respawn.text = "回合结束自动归队"
        _death_hint.text = "Tab 查看战绩 · V 切换队友"
        _death_info.text = "观战 %s · V 切换 · 禁自由飞行" % String(_snapshot.get("spectate_name", "等待队友"))
        _death_info.visible = true
    else:
        _death_hint.text = "自动复活 · Tab 查看战绩"
    _death_info.visible = _death_info.visible and (_death_left > 0.0 or String(_snapshot.get("mode", "")) == "demolition")
    var interaction := String(_snapshot.get("interaction_text", ""))
    _interaction_label.text = interaction
    _interaction_label.visible = not interaction.is_empty()
    _reticle.visible = alive


func _update_feed() -> void:
    # feed 按时间从旧到新；只显示末五条，并把最近的一条放在最上面。
    var feed := _array_field("feed")
    for i in FEED_MAX:
        var row: Dictionary = _feed_rows[i]
        var index := feed.size() - 1 - i
        var valid := index >= 0 and feed[index] is Dictionary
        (row["root"] as Control).visible = valid
        if not valid:
            continue
        var entry: Dictionary = feed[index]
        var team := int(entry.get("team", 0))
        var head := bool(entry.get("head", false))
        (row["killer"] as Label).text = _one_line(String(entry.get("killer", "")))
        (row["killer"] as Label).add_theme_color_override("font_color", _team_color(team))
        (row["victim"] as Label).text = _one_line(String(entry.get("victim", "")))
        (row["victim"] as Label).add_theme_color_override("font_color", _team_color(1 - team))
        var pen := bool(entry.get("pen", false))
        var kind_text := String(entry.get("kind", ""))
        if kind_text.is_empty():
            kind_text = ("爆头" if head else "击杀") if team in [0, 1] else "阵亡"
        (row["kind"] as Label).text = ("穿透" if pen else "") + kind_text
        (row["kind"] as Label).add_theme_color_override("font_color", Ui.GOLD if head else Ui.MUTED)


func _update_board() -> void:
    var roster := _array_field("roster")
    var ffa := String(_snapshot.get("mode", "")) == "ffa"
    for head in _ffa_heads:
        head.visible = ffa
    for head in _team_col_heads:
        head.visible = not ffa
    if ffa:
        _update_ffa_board(roster)
        return
    for row in _ffa_rows:
        (row["root"] as Panel).visible = false
    for team in 2:
        _team_heads[team].visible = true
        _team_heads[team].text = "%s  ·  %d" % ["蓝队" if team == 0 else "橙队", _score(team)]
        var members: Array[Dictionary] = []
        for entry in roster:
            if entry is Dictionary and int(entry.get("team", -1)) == team:
                members.append(entry)
        members.sort_custom(_rank_before)
        for index in 5:
            var row: Dictionary = _board_rows[team * 5 + index]
            var panel := row["root"] as Panel
            panel.visible = index < members.size()
            if not panel.visible:
                continue
            var member: Dictionary = members[index]
            var own := bool(member.get("player", false))
            var alive := bool(member.get("alive", false))
            if own != bool(row["own"]):
                panel.add_theme_stylebox_override("panel", row["self_style"] if own else row["normal_style"])
                row["own"] = own
            (row["slot"] as Label).text = "你" if own else "%02d" % int(member.get("slot", 0))
            (row["name"] as Label).text = _one_line(String(member.get("name", "")))
            (row["name"] as Label).add_theme_color_override("font_color", Ui.INK if alive else Ui.MUTED)
            (row["kills"] as Label).text = str(int(member.get("kills", 0)))
            (row["deaths"] as Label).text = str(int(member.get("deaths", 0)))
            var status := "存活" if alive else "阵亡"
            if not alive and _phase != "finished":
                status += " · %ds" % maxi(0, ceili(float(member.get("respawn", 0.0))))
            (row["state"] as Label).text = status
            (row["state"] as Label).add_theme_color_override("font_color", _team_color(team) if alive else Ui.MUTED)
    _personal.text = "本人 · 击杀 %d / 死亡 %d" % [int(_player_row.get("kills", 0)), int(_player_row.get("deaths", 0))] \
        if not _player_row.is_empty() else "等待参赛名单"


## 个人战排名榜：十人单列按击杀降序（同分少死者前），本人行高亮。
func _update_ffa_board(roster: Array) -> void:
    for head in _team_heads:
        head.visible = false
    for row in _board_rows:
        (row["root"] as Panel).visible = false
    var members: Array[Dictionary] = []
    for entry in roster:
        if entry is Dictionary:
            members.append(entry)
    members.sort_custom(_rank_before)
    for index in _ffa_rows.size():
        var row: Dictionary = _ffa_rows[index]
        var panel := row["root"] as Panel
        panel.visible = index < members.size()
        if not panel.visible:
            continue
        var member: Dictionary = members[index]
        var own := bool(member.get("player", false))
        var alive := bool(member.get("alive", false))
        if own != bool(row["own"]):
            panel.add_theme_stylebox_override("panel", row["self_style"] if own else row["normal_style"])
            row["own"] = own
        (row["rank"] as Label).text = "%02d" % (index + 1)
        (row["name"] as Label).text = _one_line(String(member.get("name", "")))
        (row["name"] as Label).add_theme_color_override("font_color", Ui.INK if alive else Ui.MUTED)
        (row["kills"] as Label).text = str(int(member.get("kills", 0)))
        (row["deaths"] as Label).text = str(int(member.get("deaths", 0)))
        var status := "存活" if alive else "阵亡"
        if not alive and _phase != "finished":
            status += " · %ds" % maxi(0, ceili(float(member.get("respawn", 0.0))))
        (row["state"] as Label).text = status
        (row["state"] as Label).add_theme_color_override("font_color", BLUE if alive else Ui.MUTED)
    _personal.text = "本人 · 击杀 %d / 死亡 %d" % [int(_player_row.get("kills", 0)), int(_player_row.get("deaths", 0))] \
        if not _player_row.is_empty() else "等待参赛名单"


func _rank_before(a: Dictionary, b: Dictionary) -> bool:
    if int(a.get("kills", 0)) != int(b.get("kills", 0)):
        return int(a.get("kills", 0)) > int(b.get("kills", 0))
    if int(a.get("deaths", 0)) != int(b.get("deaths", 0)):
        return int(a.get("deaths", 0)) < int(b.get("deaths", 0))
    return int(a.get("slot", 0)) < int(b.get("slot", 0))


func _update_result() -> void:
    var winner := int(_snapshot.get("winner", -1))
    var player_team := int(_player_row.get("team", -1))
    var ffa := String(_snapshot.get("mode", "")) == "ffa"
    var title := "平局"
    var color := Ui.INK
    if ffa:
        # 个人战：winner=夺魁 slot（-1 并列）；本人夺魁＝胜利，他人＝惜败。
        if winner >= 0:
            title = "胜利" if winner == 0 else "惜败"
            color = BLUE if winner == 0 else ORANGE
    elif winner in [0, 1]:
        title = ("胜利" if winner == player_team else "惜败") if player_team in [0, 1] \
            else ("蓝队获胜" if winner == 0 else "橙队获胜")
        color = _team_color(winner)
    _result_title.text = title
    _result_title.add_theme_color_override("font_color", color)
    if ffa:
        var winner_name := "并列"
        var top := 0
        for entry in _array_field("roster"):
            if entry is Dictionary:
                top = maxi(top, int(entry.get("kills", 0)))
                if int(entry.get("slot", -1)) == winner:
                    winner_name = String(entry.get("name", ""))
        _result_subtitle.text = "%s · %s · %s   |   夺魁 %s · %d 杀   |   本局结束" % [
            CombatStyle.display_name(_combat_style()), String(_snapshot.get("map_name", "")),
            String(_snapshot.get("mode_name", "个人战")), winner_name, top]
    else:
        _result_subtitle.text = "%s · %s · %s   |   蓝队 %d : %d 橙队   |   本局结束" % [
            CombatStyle.display_name(_combat_style()), String(_snapshot.get("map_name", "")),
            String(_snapshot.get("mode_name", "团队死斗")), _score(0), _score(1)]
    _result_subtitle.tooltip_text = _result_subtitle.text
    # 独立生涯落账（finish_match 已记）：本局个人数据 + 生涯总账一行。
    var career: Dictionary = _snapshot.get("career", {}) if _snapshot.get("career", {}) is Dictionary else {}
    var streak := int(career.get("best_streak", 0))
    var line := "本人本局 · 击杀 %d / 死亡 %d" % [int(_player_row.get("kills", 0)), int(_player_row.get("deaths", 0))]
    if String(_snapshot.get("mode", "")) == "demolition":
        line += " · 安放 %d / 拆除 %d" % [int(_snapshot.get("bomb_plants", 0)), int(_snapshot.get("bomb_defuses", 0))]
        if bool(_snapshot.get("training", false)):
            line += " · 训练不计生涯"
    if streak > 0:
        line += " · 生涯最佳连杀 %d" % streak
    var summary := String(TdmCareer.summary_line(career))
    if not summary.is_empty():
        line += "　|　" + summary
    # 段位行（P2-3）：段内进度直接可见，结算页不只有「再开一局」的理由。
    var rank_line := TdmRank.summary_line(career)
    if not rank_line.is_empty():
        line += "　|　" + rank_line
    _result_foot.text = line


func _update_dialog() -> void:
    _resume_button.visible = _phase == "paused"
    _restart_button.visible = _phase != "loading"
    match _phase:
        "paused":
            _dialog_title.text = "对局已暂停"
            _dialog_message.text = "%s · %s\n比赛计时与复活倒计时已暂停。\n%s · 独立生涯，不计主游戏档案。" % [
                CombatStyle.display_name(_combat_style()), String(_snapshot.get("mode_name", "团队死斗")),
                "单机 10 人混战" if String(_snapshot.get("mode", "")) == "ffa" else "单机 5v5"]
        "error":
            _dialog_title.text = "对局暂不可用"
            var error := String(_snapshot.get("error", ""))
            _dialog_message.text = error if not error.is_empty() else "比赛未能继续，请重开或返回主菜单。"
        _:
            _dialog_title.text = "%s · 准备对局" % String(_snapshot.get("map_name", ""))
            _dialog_message.text = "%s · %s\n正在等待地图与参赛队员就绪。\n%s · %s · %d 分钟。\n可随时返回主菜单。" % [
                CombatStyle.display_name(_combat_style()), String(_snapshot.get("mode_name", "团队死斗")),
                "10 人混战 · 各自为战" if String(_snapshot.get("mode", "")) == "ffa" else "本人 + 4 AI 对 5 AI",
                String(_snapshot.get("limit_text", "100 杀获胜")),
                int(round(float(_snapshot.get("remaining", 600.0)) / 60.0))]


func _on_hit_confirmed(killed: bool) -> void:
    if _phase != "running" or not bool(_player_row.get("alive", false)):
        return
    # 击杀标记的短暂显示不被随后一发普通命中覆盖。
    if killed or not (_hit_killed and _hit_left > 0.0):
        _hit_killed = killed
        _hit_left = 0.32 if killed else 0.16
    if killed:
        _kill_left = 0.75
    _reticle.queue_redraw()


func _draw_reticle() -> void:
    var center := _reticle.size * 0.5
    for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
        _reticle.draw_line(center + direction * 5.0, center + direction * 11.0, Ui.SHADOW, 4.0, true)
        _reticle.draw_line(center + direction * 5.0, center + direction * 11.0, Ui.INK, 1.5, true)
    if _hit_left <= 0.0:
        return
    var color := Color(ORANGE if _hit_killed else Color.WHITE, minf(1.0, _hit_left / 0.08))
    for direction in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
        _reticle.draw_line(center + direction * 7.0, center + direction * 12.0, Ui.SHADOW, 4.0, true)
        _reticle.draw_line(center + direction * 7.0, center + direction * 12.0, color, 2.0, true)


func _build() -> void:
    _root = _surface(self, "TdmHUD")
    _top = _surface(_root, "顶部比分")
    _top.z_index = 1  # Tab 战绩遮罩压暗世界，不压暗比赛比分。
    _combat = _surface(_root, "战斗读数")
    _build_top()
    _build_combat()
    _overlay = _surface(_root, "模态遮罩")
    _rect(_overlay, Vector2.ZERO, Ui.FRAME, Color(0.015, 0.025, 0.04, 0.80))
    _build_board()
    _zone_label = _label(_top, "", Ui.S_TINY, Ui.GOLD, Vector2(24, 84), Vector2(330, 24))
    _zone_label.visible = false
    _round_label = _label(_top, "", Ui.S_TINY, Ui.GOLD, Vector2(24, 108), Vector2(330, 24))
    _objective_label = _label(_top, "", Ui.S_BODY, Ui.INK, Vector2(370, 108), Vector2(540, 28), true)
    _round_label.visible = false
    _objective_label.visible = false
    _interaction_label = _label(_combat, "", Ui.S_LEAD, Ui.GOLD,
        Vector2(440, 516), Vector2(400, 38), true)
    _interaction_label.visible = false
    _death_info = _label(_death, "", Ui.S_TINY, Ui.GOLD, Vector2(12, 92), Vector2(376, 22))
    _death_info.visible = false
    _announce_label = _label(_overlay, "", Ui.S_NUM, Ui.GOLD,
        Vector2(CX - 300, 128), Vector2(600, 76), true, true)
    _announce_label.visible = false
    _build_result()
    _build_dialog()
    # 闪光白屏（最顶层）：alpha 由 _process 自然衰减，_on_flash_explosion 只抬峰。
    _flash_white = ColorRect.new()
    _flash_white.name = "闪光白屏"
    _flash_white.color = Color(1, 1, 1, 1)
    _flash_white.modulate.a = 0.0
    _flash_white.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _flash_white.set_anchors_preset(Control.PRESET_FULL_RECT)
    add_child(_flash_white)


func _on_flash_explosion(pos: Vector3, is_flash: bool) -> void:
    # 闪光致盲口径与主 HUD 一致：半径/近距必盲/面向点积 + EffectCover 遮蔽采样。
    if not is_flash or not _setup_called:
        return
    if not is_instance_valid(_match_node) or _match_node.player == null:
        return
    var p: Player = _match_node.player
    if p.is_dead:
        return
    var fs := ThrowableData.spec("flash")
    var d := p.global_position.distance_to(pos)
    if d >= float(fs["player_radius"]) and d >= float(fs["player_close"]):
        return
    if d >= float(fs["player_close"]) \
            and p.eye_forward().dot((pos - p.eye_position()).normalized()) <= float(fs["player_dot"]):
        return
    var cover := EffectCover.sample(p.get_world_3d().direct_space_state, pos,
        PackedVector3Array([p.eye_position()]), [], EffectCover.SOLID_MASK, true)
    if not cover.ok or float(cover.exposure) <= 0.0:
        return
    _flash_white.modulate.a = maxf(_flash_white.modulate.a, 0.72)
    AudioManager.play_2d("flash_ring", -4.0)


## 死亡信息（P0 killcam 配套）：被谁击杀 / 爆头 / 穿透。
func show_death_info(killer_name: String, head: bool, pen: bool) -> void:
    _death_info.text = "被 %s 击杀%s%s" % [killer_name,
        " · 爆头" if head else "", " · 穿透" if pen else ""]
    _death_left = 6.0
    _death_info.visible = true


## 连杀播报（P0）：中央大字 + 音效升调（tier 越高音越高）。
func announce(text: String, tier: int) -> void:
    _announce_label.text = text
    _announce_left = 1.5
    _announce_label.visible = true
    AudioManager.play_2d("kill_confirm", -4.0, 1.0 + clampf(float(tier), 0.0, 5.0) * 0.09)


func _build_top() -> void:
    _top_title = _label(_top, "运输船 / 团队死斗", Ui.S_BODY, Ui.INK, Vector2(24, 26), Vector2(330, 28), false, true)
    _style_label = _label(_top, "", Ui.S_TINY, Ui.GOLD, Vector2(24, 56), Vector2(330, 24))
    _style_label.name = "当前风格"
    for team in 2:
        var x := 416.0 if team == 0 else 720.0
        var plate := _plate(_top, "队伍比分%d" % team, Vector2(x, 24), Vector2(144, 76), _team_color(team))
        _score_heads.append(_label(plate, "蓝队" if team == 0 else "橙队", Ui.S_TINY, _team_color(team), Vector2(8, 2), Vector2(128, 24), true))
        _scores.append(_label(plate, "0", Ui.S_TITLE, Ui.INK, Vector2(8, 26), Vector2(128, 44), true, true))
        _score_bars.append(_rect(plate, Vector2(0, 73), Vector2(0, 3), _team_color(team)))
    var clock_plate := _plate(_top, "比赛计时", Vector2(568, 24), Vector2(144, 76))
    _clock = _label(clock_plate, "10:00", Ui.S_TITLE, Ui.INK, Vector2(4, 2), Vector2(136, 40), true, true)
    _limit = _label(clock_plate, "100 杀获胜", Ui.S_TINY, Ui.MUTED, Vector2(4, 44), Vector2(136, 26), true)


func _build_combat() -> void:
    var health := _plate(_combat, "生命", Vector2(24, 574), Vector2(228, 96), BLUE)
    _label(health, "HP", Ui.S_BODY, Ui.MUTED, Vector2(16, 16), Vector2(48, 36), false, true)
    _hp = _label(health, "0", Ui.S_NUM, Ui.INK, Vector2(72, 3), Vector2(140, 68), false, true)
    _rect(health, Vector2(16, 78), Vector2(196, 4), Color(1, 1, 1, 0.10))
    _hp_fill = _rect(health, Vector2(16, 78), Vector2(196, 4), BLUE)
    var ammo_plate := _plate(_combat, "武器弹药", Vector2(948, 560), Vector2(308, 110))
    _weapon = _label(ammo_plate, "", Ui.S_BODY, Ui.MUTED, Vector2(16, 6), Vector2(276, 28))
    _ammo = _label(ammo_plate, "0", Ui.S_NUM, Ui.INK, Vector2(16, 34), Vector2(146, 68), false, true)
    _reserve = _label(ammo_plate, "/ 0", Ui.S_TITLE, Ui.MUTED, Vector2(172, 48), Vector2(120, 46))
    _protection = _plate(_combat, "复活保护", Vector2(458, 580), Vector2(364, 42), BLUE)
    _protection_text = _label(_protection, "", Ui.S_BODY, BLUE, Vector2(8, 4), Vector2(348, 34), true)
    _death = _plate(_combat, "阵亡倒计时", Vector2(440, 278), Vector2(400, 152), ORANGE)
    _label(_death, "你已阵亡", Ui.S_TITLE, ORANGE, Vector2(16, 6), Vector2(368, 34), true, true)
    _respawn = _label(_death, "", Ui.S_TITLE, Ui.INK, Vector2(16, 49), Vector2(368, 32), true, true)
    _death_hint = _label(_death, "自动复活 · Tab 查看战绩", Ui.S_TINY, Ui.MUTED, Vector2(16, 119), Vector2(368, 20), true)
    _reticle = Control.new()
    _reticle.name = "准星与命中标记"
    _reticle.position = Ui.FRAME * 0.5 - Vector2(24, 24)
    _reticle.size = Vector2(48, 48)
    _reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _combat.add_child(_reticle)
    _reticle.draw.connect(_draw_reticle)
    _kill_text = _label(_combat, "击杀确认", Ui.S_BODY, ORANGE, Vector2(CX - 100, 396), Vector2(200, 30), true, true)
    _kill_text.hide()
    for i in FEED_MAX:
        var plate := _plate(_combat, "击杀播报%d" % i, Vector2(908, 124 + i * 38), Vector2(348, 34))
        _feed_rows.append({
            "root": plate,
            "killer": _label(plate, "", Ui.S_TINY, BLUE, Vector2(10, 2), Vector2(138, 30)),
            "kind": _label(plate, "", Ui.S_TINY, Ui.MUTED, Vector2(150, 2), Vector2(44, 30), true),
            "victim": _label(plate, "", Ui.S_TINY, ORANGE, Vector2(200, 2), Vector2(138, 30)),
        })
    _control_hint = _label(_combat, "", Ui.S_TINY, Ui.MUTED,
        Vector2(24, 684), Vector2(1232, 26), true)
    _control_hint.name = "风格操作提示"


func _build_board() -> void:
    _board = _plate(_overlay, "十人战绩表", Vector2(96, 178), Vector2(1088, 370))
    _label(_board, "对局战绩", Ui.S_TITLE, Ui.INK, Vector2(24, 10), Vector2(340, 40), false, true)
    _personal = _label(_board, "", Ui.S_BODY, Ui.INK, Vector2(640, 16), Vector2(424, 30))
    _personal.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    for team in 2:
        var x := 24.0 + team * 532.0
        _team_heads.append(_label(_board, "", Ui.S_LEAD, _team_color(team), Vector2(x, 52), Vector2(508, 32), false, true))
        for spec in [["位", 8, 28], ["队员", 44, 220], ["击杀", 272, 46], ["死亡", 326, 46], ["状态", 382, 114]]:
            _team_col_heads.append(_label(_board, String(spec[0]), Ui.S_TINY, Ui.MUTED, Vector2(x + float(spec[1]), 88), Vector2(float(spec[2]), 26)))
        for i in 5:
            var plate := _plate(_board, "战绩%d-%d" % [team, i], Vector2(x, 120 + i * 44), Vector2(508, 40))
            _board_rows.append({
                "root": plate, "own": false,
                "normal_style": plate.get_theme_stylebox("panel"),
                "self_style": Ui.panel_style(Color(_team_color(team), 0.15), _team_color(team), 2, 0.0),
                "slot": _label(plate, "", Ui.S_TINY, _team_color(team), Vector2(8, 4), Vector2(28, 32), false, true),
                "name": _label(plate, "", Ui.S_BODY, Ui.INK, Vector2(44, 4), Vector2(220, 32)),
                "kills": _label(plate, "", Ui.S_BODY, Ui.INK, Vector2(272, 4), Vector2(46, 32)),
                "deaths": _label(plate, "", Ui.S_BODY, Ui.MUTED, Vector2(326, 4), Vector2(46, 32)),
                "state": _label(plate, "", Ui.S_TINY, Ui.MUTED, Vector2(382, 4), Vector2(114, 32)),
            })
    # 个人战（FFA）十人排名榜：单列按击杀排序，与团队双列并存、按 mode 切换。
    for spec in [["名次", 8, 44], ["参战者", 60, 300], ["击杀", 380, 60], ["死亡", 460, 60], ["状态", 540, 160]]:
        var head := _label(_board, String(spec[0]), Ui.S_TINY, Ui.MUTED, Vector2(24 + float(spec[1]), 88), Vector2(float(spec[2]), 26))
        head.visible = false
        _ffa_heads.append(head)
    for i in 10:
        var plate := _plate(_board, "个人战绩%d" % i, Vector2(24, 116 + i * 22), Vector2(1040, 20))
        plate.visible = false
        _ffa_rows.append({
            "root": plate, "own": false,
            "normal_style": plate.get_theme_stylebox("panel"),
            "self_style": Ui.panel_style(Color(BLUE, 0.15), BLUE, 2, 0.0),
            "rank": _label(plate, "", Ui.S_TINY, Ui.MUTED, Vector2(8, 0), Vector2(44, 20), false, true),
            "name": _label(plate, "", Ui.S_TINY, Ui.INK, Vector2(60, 0), Vector2(300, 20)),
            "kills": _label(plate, "", Ui.S_TINY, Ui.INK, Vector2(380, 0), Vector2(60, 20)),
            "deaths": _label(plate, "", Ui.S_TINY, Ui.MUTED, Vector2(460, 0), Vector2(60, 20)),
            "state": _label(plate, "", Ui.S_TINY, Ui.MUTED, Vector2(540, 0), Vector2(160, 20)),
        })
    _board_note = _label(_board, "3 秒复活 · 2 秒保护（开火取消） · 无友伤 / 逮捕 / 投降 / 救援 · 独立生涯",
        Ui.S_TINY, Ui.MUTED, Vector2(24, 340), Vector2(1040, 26), true)


func _build_result() -> void:
    _result = _surface(_overlay, "对局结束")
    _result_title = _label(_result, "", Ui.S_NUM, Ui.INK, Vector2(240, 60), Vector2(800, 70), true, true)
    _result_subtitle = _label(_result, "", Ui.S_BODY, Ui.MUTED, Vector2(160, 130), Vector2(960, 30), true)
    var buttons := HBoxContainer.new()
    buttons.position = Vector2(400, 580)
    buttons.size = Vector2(480, 50)
    buttons.add_theme_constant_override("separation", 16)
    _result.add_child(buttons)
    _result_restart = _button(buttons, "再来一局", func() -> void: restart_requested.emit())
    _button(buttons, "返回主菜单", func() -> void: menu_requested.emit())
    _result_foot = _label(_result, "", Ui.S_TINY, Ui.MUTED,
        Vector2(80, 638), Vector2(1120, 72), true)
    _result_foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _result_foot.max_lines_visible = -1
    _result_foot.clip_text = false
    _result_foot.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING


func _build_dialog() -> void:
    _dialog = PanelContainer.new()
    _dialog.name = "对局模态"
    _dialog.position = Vector2(380, 176)
    _dialog.size = Vector2(520, 368)
    _dialog.add_theme_stylebox_override("panel", Ui.panel_style(Ui.PANEL_BG, Ui.PANEL_EDGE, 3, 24.0))
    _overlay.add_child(_dialog)
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 12)
    _dialog.add_child(column)
    _dialog_title = _label(column, "", Ui.S_TITLE, Ui.INK, Vector2.ZERO, Vector2(472, 40), true, true)
    _dialog_title.set_meta("cx", CX)
    _dialog_title.custom_minimum_size.y = 40
    _dialog_message = RichTextLabel.new()
    _dialog_message.name = "状态详情"
    _dialog_message.bbcode_enabled = false
    _dialog_message.custom_minimum_size = Vector2(0, 92)
    _dialog_message.size_flags_vertical = Control.SIZE_EXPAND_FILL
    _dialog_message.add_theme_font_override("normal_font", Ui.FONT_REG)
    _dialog_message.add_theme_font_size_override("normal_font_size", Ui.S_BODY)
    _dialog_message.add_theme_color_override("default_color", Ui.MUTED)
    column.add_child(_dialog_message)
    _resume_button = _button(column, "继续对局", func() -> void: resume_requested.emit())
    _restart_button = _button(column, "重开本局", func() -> void: restart_requested.emit())
    _menu_button = _button(column, "返回主菜单", func() -> void: menu_requested.emit())


func _surface(parent: Node, title: String) -> Control:
    var control := Control.new()
    control.name = title
    control.mouse_filter = Control.MOUSE_FILTER_IGNORE
    control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    parent.add_child(control)
    return control


func _plate(parent: Node, title: String, pos: Vector2, box: Vector2, edge := Ui.PANEL_EDGE) -> Panel:
    var panel := Panel.new()
    panel.name = title
    panel.position = pos
    panel.size = box
    panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    panel.add_theme_stylebox_override("panel", Ui.panel_style(Color(Ui.PANEL_BG, 0.91), edge, 2, 0.0))
    parent.add_child(panel)
    return panel


func _label(parent: Node, text: String, font_size: int, color: Color, pos: Vector2,
        box: Vector2, centered := false, bold := false) -> Label:
    var label: Label
    if centered:
        label = Ui.label_c(parent, text, font_size, color, pos.x + box.x * 0.5, pos.y, box.x, box.y, bold, 2)
        # Ui.audit 使用设计帧全局坐标；嵌套面板下的文字也声明真实屏心。
        if parent is Control:
            label.set_meta("cx", (parent as Control).global_position.x + pos.x + box.x * 0.5)
    else:
        label = Ui.label(parent, text, font_size, color, pos, box, HORIZONTAL_ALIGNMENT_LEFT, bold, 2)
    label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    label.clip_text = true
    label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
    label.max_lines_visible = 1
    return label


func _rect(parent: Node, pos: Vector2, box: Vector2, color: Color) -> ColorRect:
    var rect := ColorRect.new()
    rect.position = pos
    rect.size = box
    rect.color = color
    rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
    parent.add_child(rect)
    return rect


func _button(parent: Control, title: String, callback: Callable) -> Button:
    var button := Ui.button(parent, title, Ui.S_LEAD, 6.0)
    button.custom_minimum_size = Vector2(0, 46)
    button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    button.focus_mode = Control.FOCUS_ALL
    button.add_theme_stylebox_override("focus", Ui.panel_style(Color(0, 0, 0, 0), BLUE, 2, 0.0))
    button.pressed.connect(callback)
    return button


func _team_color(team: int) -> Color:
    if team == 0:
        return BLUE
    return ORANGE if team == 1 else Ui.MUTED


func _one_line(text: String) -> String:
    return text.replace("\n", " ").replace("\r", " ").replace("\t", " ")
