extends Node
## 真实设置/HUD 节点 + 可控快照；布局是结构验收，不替代实机截图。

const SetupPanel = preload("res://scripts/ui/tdm_setup_panel.gd")
const Hud = preload("res://scripts/tdm/tdm_hud.gd")
const CombatStyle = preload("res://scripts/tdm/combat_style.gd")
const Settings = preload("res://scripts/tdm/tdm_settings.gd")
const Perks = preload("res://scripts/tdm/tdm_perks.gd")
const Career = preload("res://scripts/tdm/tdm_career.gd")
const Rank = preload("res://scripts/tdm/tdm_rank.gd")
const Maps = preload("res://scripts/tdm/tdm_maps.gd")
const Rules = preload("res://scripts/tdm/mode_rules.gd")
const Ui = preload("res://scripts/ui/ui_kit.gd")

class SnapshotSource extends Node:
    var snapshot: Dictionary = {}

    func get_snapshot() -> Dictionary:
        return snapshot.duplicate(true)

var checks := 0
var failed := 0
var starts := 0
var _panel: CanvasLayer
var _hud: CanvasLayer
var _source: SnapshotSource


func check(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("[FAIL] " + label)


func _ready() -> void:
    run.call_deferred()


func _settle() -> void:
    for frame in 8:
        await get_tree().process_frame


func run() -> void:
    print("[STYLE-UI] user_dir=" + OS.get_user_data_dir())
    var user_dir := OS.get_user_data_dir().replace("\\", "/")
    var project_dir := ProjectSettings.globalize_path("res://").replace("\\", "/").trim_suffix("/")
    if user_dir.begins_with(project_dir + "/") or not user_dir.contains("tdm_style_ui"):
        check(false, "user data must be isolated from the project and named for this suite")
        _complete()
        return
    var main_config := [GameState.mission, GameState.op, GameState.difficulty, GameState.with_buddy]
    var main_settings := _file_state(GameState.SETTINGS_PATH)
    var career_before := _file_state(Career.PATH)
    Settings.write({"style": CombatStyle.MOBILE, "perks": ["quick_reload", "tough", "scavenger"]})
    var stored := _file_state(Settings.PATH)
    _panel = SetupPanel.new()
    add_child(_panel)
    _panel.start_requested.connect(func() -> void: starts += 1)
    _panel.open_panel()
    await _settle()
    check(_panel.visible, "real setup panel opens")
    check(_panel._style_buttons.size() == 2 and _panel._mode_buttons.size() == 6
        and _panel._map_buttons.size() == Maps.catalog().size(),
        "two styles retain six modes and the catalog map set")
    check(_panel._gun_buttons.size() == WeaponData.SLOT_COUNT, "existing weapon button references retained")
    var selected: Array = _panel._cfg.perks.duplicate()
    for style: String in CombatStyle.STYLES:
        _press_style(style)
        await _settle()
        _check_style_options(style)
        for mode_index in Settings.MODES.size():
            _panel._mode_buttons[mode_index].pressed.emit()
            check(String(_panel._cfg.mode) == Settings.MODES[mode_index], "mode selectable: " + style + "/" + Settings.MODES[mode_index])
        for map_index in Maps.catalog().size():
            _panel._map_buttons[map_index].pressed.emit()
            check(String(_panel._cfg.map) == String(Maps.catalog()[map_index].id), "map selectable: " + style + "/" + str(map_index))
    check(_panel._cfg.perks == selected, "mobile perk choices survive classic/mobile roundtrip")
    _panel._select_mode("demolition")
    check(String(_panel._cfg.mode) == "demolition" and String(_panel._cfg.map) == "freight",
        "demolition selects its dual-site arena")
    check(_panel._start_button.text == "开 始 爆 破" and _panel._kill_buttons[0].disabled \
        and _panel._time_buttons[0].disabled and _panel._respawn_buttons[0].disabled,
        "demolition hides deathmatch-only round controls")
    _panel._select_map("cargo")
    check(String(_panel._cfg.map) == "cargo" and String(_panel._cfg.mode) == "tdm",
        "leaving freight returns to a respawn mode")
    _panel._select_mode("ffa")
    check(String(_panel._cfg.mode) == "ffa" and String(_panel._cfg.map) == "motel",
        "ffa selects the motel ring arena")
    check(_panel._start_button.text == "开 始 个 人 战" and _panel._mode_note.text.contains("十人混战"),
        "ffa start button and note name the free-for-all")
    _panel._select_map("depot")
    check(String(_panel._cfg.map) == "depot" and String(_panel._cfg.mode) == "tdm",
        "leaving motel returns ffa to a respawn mode")
    _panel._perk_buttons[0].pressed.emit()
    check(_panel._cfg.perks != selected, "mobile perk button changes selection")
    selected = _panel._cfg.perks.duplicate()
    _press_style(CombatStyle.CLASSIC)
    _panel._perk_buttons[0].pressed.emit()
    check(_panel._cfg.perks == selected, "classic blocks perk cycling even through direct callback")
    check(Settings.validated(_panel._cfg).perks == ["", "", ""], "classic draft validates to no active perks")
    check(_file_state(Settings.PATH) == stored, "style/map/mode/perk changes do not write settings")
    _panel._back_button.pressed.emit()
    check(not _panel.visible and starts == 0 and _file_state(Settings.PATH) == stored, "back closes without save or launch")
    _panel.open_panel()
    _press_style(CombatStyle.CLASSIC)
    _panel._start_button.pressed.emit()
    check(starts == 1 and not _panel.visible, "start signal and close contract retained")
    check(Settings.read().style == CombatStyle.CLASSIC and Settings.read().perks == ["", "", ""], "start writes only validated classic settings")
    _panel.open_panel()
    _press_style(CombatStyle.MOBILE)
    check(_panel._cfg.perks == ["quick_reload", "tough", "scavenger"], "same panel retains mobile choices after starting classic")
    _panel._start_button.pressed.emit()
    check(starts == 2 and Settings.read().style == CombatStyle.MOBILE
        and Settings.read().perks == _panel._cfg.perks, "mobile start persists restored choices")
    _panel.open_panel()
    _panel._training_button.pressed.emit()
    check(starts == 3 and Settings.read().mode == "demolition" and Settings.read().map == "freight",
        "demolition training starts the dual-site mode")
    check(Settings.training_requested and Settings.consume_training_request() \
        and not Settings.training_requested, "training request is one-shot")
    _panel.open_panel()

    _source = SnapshotSource.new()
    add_child(_source)
    _source.snapshot = _snapshot()
    _hud = Hud.new()
    _hud.setup(_source)
    add_child(_hud)
    _hud.set_process(false)
    _hud.visible = false
    for window_size: Vector2i in [Vector2i(1280, 720), Vector2i(960, 540), Vector2i(800, 450)]:
        get_window().size = window_size
        await _settle()
        print("[STYLE-UI] window=%s logical=%s" % [get_window().size, get_viewport().get_visible_rect().size])
        check(get_window().size == window_size, "physical window size applied: " + str(window_size))
        check(get_viewport().get_visible_rect().size.is_equal_approx(Ui.FRAME), "keep stretch retains design coordinates: " + str(window_size))
        _panel.visible = true
        _hud.visible = false
        for style: String in CombatStyle.STYLES:
            _press_style(style)
            await _settle()
            await _check_setup_layout(style + "/" + str(window_size))
        _panel.visible = false
        _hud.visible = true
        for style: String in CombatStyle.STYLES:
            await _check_hud(style, str(window_size))
    await _check_demolition_hud("1280x720")
    _source.snapshot.erase("style")
    _source.snapshot.phase = "running"
    _hud._refresh()
    check(_hud._style_label.text.contains(CombatStyle.display_name(CombatStyle.DEFAULT)), "missing snapshot style uses shared default")
    _source.snapshot.style = "invalid"
    _hud._refresh()
    check(_hud._style_label.text.contains(CombatStyle.display_name(CombatStyle.DEFAULT)), "invalid snapshot style falls back safely")
    check(main_config == [GameState.mission, GameState.op, GameState.difficulty, GameState.with_buddy], "main CQB runtime configuration unchanged")
    check(_file_state(GameState.SETTINGS_PATH) == main_settings, "main CQB save unchanged")
    check(_file_state(Career.PATH) == career_before, "UI does not rewrite independent career")
    _panel.free()
    _hud.free()
    _source.free()
    await _settle()
    _complete()


func _complete() -> void:
    print("[TDM-STYLE-UI] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(1 if failed else 0)


func _file_state(path: String) -> String:
    return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "<absent>"


func _press_style(style: String) -> void:
    _panel._style_buttons[CombatStyle.STYLES.find(style)].pressed.emit()


func _check_style_options(style: String) -> void:
    for index in CombatStyle.STYLES.size():
        var b: Button = _panel._style_buttons[index]
        var chosen: bool = CombatStyle.STYLES[index] == style
        check(b.button_pressed == chosen and b.text.contains("已选") == chosen,
            "style selection has pressed state and explicit text: " + String(CombatStyle.STYLES[index]))
        check(not b.disabled and b.text.contains(CombatStyle.display_name(CombatStyle.STYLES[index])), "style remains selectable with shared name")
        check(b.get_theme_stylebox("pressed").bg_color != b.get_theme_stylebox("normal").bg_color, "selected style is visibly highlighted")
    check(_panel._style_description.text == CombatStyle.description(style), "description reads single source")
    if style == CombatStyle.MOBILE:
        # 滑铲与 G/B 战术道具均已实装（2026-11-18）：描述里不许再挂「制作中」。
        check(not _panel._style_description.text.contains("制作中"), "mobile description lists only shipped features")
    for b: Button in _panel._perk_buttons:
        check(b.disabled == (style == CombatStyle.CLASSIC), "perk availability follows style")
    for b: Button in _panel._gun_buttons:
        check(not b.disabled, "loadout available in both styles")


func _check_setup_layout(tag: String) -> void:
    # 最坏合法数值 + 各槽最长真实武器名，不用短占位串冒充长文测试。
    var career := Career.validated({"matches": 9223372036854775807, "wins": 9223372036854775807,
        "kills": 9223372036854775807, "deaths": 1, "rank_points": 9223372036854775807})
    _panel._career_line.text = Career.summary_line(career)
    _panel._rank_line.text = Rank.summary_line(career)
    _panel._blurb.text = String(Maps.catalog()[0].blurb)
    for slot in WeaponData.SLOT_COUNT:
        var longest := ""
        for id: String in WeaponData.ids_for_slot(slot):
            var text: String = _panel._gun_label(id)
            if Ui.FONT_REG.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, Ui.S_BODY).x > Ui.FONT_REG.get_string_size(longest, HORIZONTAL_ALIGNMENT_LEFT, -1, Ui.S_BODY).x:
                longest = text
        _panel._gun_buttons[slot].text = longest
        _panel._gun_buttons[slot].tooltip_text = longest
    _panel._scroll.scroll_vertical = 0
    await _settle()
    check(_panel._panel.size.is_equal_approx(Vector2(1040, 648)), "content cannot expand fixed panel: " + tag)
    check(Rect2(Vector2.ZERO, Ui.FRAME).encloses(_panel._panel.get_global_rect()), "panel within design frame: " + tag)
    check(_panel._scroll.size.y > 120 and _panel._scroll.size.y < 450, "configuration has bounded usable scroll height: " + tag)
    check(_panel._scroll.get_v_scroll_bar().max_value > _panel._scroll.size.y, "long content is scrollable: " + tag)
    check(not _panel._scroll.get_h_scroll_bar().visible, "no horizontal clipping workaround: " + tag)
    _check_text_layout(_panel, "setup top " + tag)
    for b: Button in [_panel._start_button, _panel._back_button, _panel._training_button]:
        _check_full_button(b, "fixed action " + tag)
        check(b.get_global_rect().position.y >= _panel._scroll.get_global_rect().end.y, "action below scroll viewport: " + tag)
    for b: Button in _panel._style_buttons:
        _check_full_button(b, "style " + tag)
    var before: Rect2 = _panel._actions.get_global_rect()
    _panel._scroll.scroll_vertical = 100000
    await _settle()
    check(_panel._actions.get_global_rect() == before, "start/back do not scroll away: " + tag)
    _check_text_layout(_panel, "setup bottom " + tag)
    for b: Button in _panel._perk_buttons:
        check(_panel._scroll.get_global_rect().encloses(b.get_global_rect()), "last perk row reachable in full: " + tag)
    for label: Label in [_panel._career_line, _panel._rank_line]:
        check(label.get_visible_line_count() == label.get_line_count(), "career/rank retain every wrapped line: " + tag)


func _snapshot() -> Dictionary:
    var rows: Array = []
    for index in 10:
        rows.append({"slot": index, "name": "队员名字很长用于检查战绩栏溢出".repeat(3),
            "team": index / 5, "player": index == 0, "alive": true,
            "kills": 999, "deaths": 999, "respawn": 5.0})
    return {"phase": "running", "style": CombatStyle.MOBILE, "map_name": "夜栖旅舍",
        "mode_name": "击杀确认", "scores": [99, 98], "limit": 100, "limit_text": "100 分获胜",
        "remaining": 600.0, "hp": 100.0, "ammo": 120, "reserve": 720,
        "weapon": "最长武器名称测试".repeat(6), "protection": 2.0, "roster": rows,
        "feed": [{"killer": "超长击杀者".repeat(10), "victim": "超长受害者".repeat(10), "team": 0}],
        "winner": 0, "career": Career.validated({"matches": 9223372036854775807,
            "wins": 9223372036854775807, "kills": 9223372036854775807, "deaths": 1,
            "best_streak": 9223372036854775807, "rank_points": 9223372036854775807})}


func _check_demolition_hud(tag: String) -> void:
    _source.snapshot = _snapshot()
    _source.snapshot.mode = "demolition"
    _source.snapshot.mode_name = Rules.display_name("demolition")
    _source.snapshot.role = "防守方"
    _source.snapshot.limit = 5
    _source.snapshot.limit_text = "先赢 5 回合"
    _source.snapshot.remaining = 39.9
    _source.snapshot.interaction_text = "拆除炸弹 57% · 按住别松手"
    _source.snapshot.camera_mode = "spectate"
    _source.snapshot.spectate_name = "蓝队·侧翼"
    _source.snapshot.roster[0].alive = false
    _source.snapshot.bomb = {"phase": "planted", "phase_label": "已安放", "round": 3,
        "site": "A", "bomb_state": "planted", "remaining": 39.9, "reason_label": "炸弹已拆除"}
    _hud._refresh()
    await _settle()
    check(_hud._top_title.text.contains("爆破") and _hud._style_label.text.contains("防守方"),
        "demolition HUD names mode and role: " + tag)
    check(_hud._round_label.visible and _hud._objective_label.visible,
        "demolition HUD exposes round and objective: " + tag)
    check(_hud._objective_label.text.contains("拆除") and _hud._interaction_label.visible,
        "planted defender sees defuse objective and hold progress: " + tag)
    check(_hud._control_hint.text.contains("F 安放") and _hud._control_hint.text.contains("V 队友观战"),
        "demolition HUD teaches objective and restricted spectate keys: " + tag)
    check(_hud._board_note.text.contains("先赢 5 回合") and _hud._board_note.text.contains("禁用自由观战"),
        "scoreboard explains round and spectate rules: " + tag)
    check(_hud._death_info.visible and _hud._death_info.text.contains("禁自由飞行"),
        "dead demolition player sees restricted spectate status: " + tag)
    _check_full_label(_hud._round_label, "bomb round label " + tag)
    _check_full_label(_hud._objective_label, "bomb objective label " + tag)
    _check_full_label(_hud._interaction_label, "bomb interaction label " + tag)
    _check_full_label(_hud._death_info, "bomb spectate label " + tag)
    _check_text_layout(_hud, "demolition " + tag)


func _check_hud(style: String, tag: String) -> void:
    _source.snapshot = _snapshot()
    _source.snapshot.style = style
    _hud._refresh()
    await _settle()
    check(_hud._style_label.is_visible_in_tree() and _hud._style_label.text.contains(CombatStyle.display_name(style)), "HUD displays snapshot style: " + tag)
    var mobile := style == CombatStyle.MOBILE
    check(_hud._control_hint.text.contains("Shift") == mobile and _hud._control_hint.text.contains("右键") == mobile
        and _hud._control_hint.text.contains("ADS") == mobile, "control hints match actual style: " + tag)
    # 机动提示必须教已实装动作；非爆破快照不提前显示爆破键。
    if mobile:
        check(_hud._control_hint.text.contains("滑铲") and _hud._control_hint.text.contains("G 闪光")
            and _hud._control_hint.text.contains("B 破片"), "mobile hint teaches slide and tactical keys: " + tag)
    else:
        check(not _hud._control_hint.text.contains("滑铲") and not _hud._control_hint.text.contains("闪光")
            and not _hud._control_hint.text.contains("破片"), "classic hint hides mobile-only keys: " + tag)
    check(not _hud._control_hint.text.contains("爆破"), "non-demolition snapshot has no bomb instruction: " + tag)
    if not mobile:
        for c: Control in _text_controls(_hud):
            check(not c.text.contains("支援"), "classic has no visible support placeholder: " + str(c.name))
    _check_full_label(_hud._style_label, "style label " + tag)
    _check_full_label(_hud._control_hint, "control hint " + tag)
    _check_text_layout(_hud, "running " + tag)
    _hud.set_scoreboard(true)
    await _settle()
    check(_hud._board.visible and _hud._style_label.is_visible_in_tree(), "scoreboard preserves current style: " + tag)
    _check_text_layout(_hud, "scoreboard " + tag)
    _hud.set_scoreboard(false)
    for mode: String in Settings.MODES:
        _source.snapshot.mode_name = Rules.display_name(mode)
        _source.snapshot.phase = "paused"
        _hud._refresh()
        await _settle()
        check(_hud._dialog_message.text.contains(CombatStyle.display_name(style))
            and _hud._dialog_message.text.contains(Rules.display_name(mode)), "pause shows style and real mode: " + mode)
    _source.snapshot.phase = "error"
    _source.snapshot.error = "地图加载失败，请返回菜单。\n".repeat(80)
    _hud._refresh()
    await _settle()
    _check_text_layout(_hud, "long error " + tag)
    _check_full_button(_hud._menu_button, "long error return " + tag)
    _source.snapshot.phase = "finished"
    _hud._refresh()
    await _settle()
    check(_hud._result_subtitle.text.contains(CombatStyle.display_name(style)), "result retains style: " + tag)
    check(_hud._result_foot.text.contains(Rank.summary_line(_source.snapshot.career)), "result retains full rank summary: " + tag)
    check(_hud._result_foot.get_visible_line_count() == _hud._result_foot.get_line_count(), "worst career result has no omitted lines: " + tag)
    _check_text_layout(_hud, "result " + tag)
    _check_full_button(_hud._result_restart, "result restart " + tag)


func _text_controls(node: Node) -> Array[Control]:
    var out: Array[Control] = []
    for child in node.get_children():
        if child is CanvasLayer and not child.visible:
            continue
        if child is CanvasItem and not child.is_visible_in_tree():
            continue
        if (child is Label or child is Button or child is RichTextLabel) and not child.text.is_empty():
            out.append(child)
        out.append_array(_text_controls(child))
    return out


func _check_text_layout(node: Node, tag: String) -> void:
    var boxes: Array[Rect2] = []
    var names: Array[String] = []
    for c: Control in _text_controls(node):
        var rect := c.get_global_rect()
        var minimum := c.get_combined_minimum_size()
        check(minimum.x <= rect.size.x + 1 and minimum.y <= rect.size.y + 1, "text fits allocation: " + tag + "/" + str(c.name))
        var ancestor: Node = c.get_parent()
        while ancestor != null:
            if ancestor is ScrollContainer:
                var viewport_rect: Rect2 = ancestor.get_global_rect()
                check(rect.position.x >= viewport_rect.position.x - 1 and rect.end.x <= viewport_rect.end.x + 1, "scroll content fits horizontally: " + tag + "/" + str(c.name))
                rect = rect.intersection(viewport_rect)
                break
            ancestor = ancestor.get_parent()
        if not rect.has_area():
            continue
        check(Rect2(Vector2.ZERO, Ui.FRAME).grow(1).encloses(rect), "visible text inside frame: " + tag + "/" + str(c.name))
        for index in boxes.size():
            check(not rect.grow(-0.5).intersects(boxes[index].grow(-0.5)), "no text overlap: " + tag + "/" + str(c.name) + "/" + names[index])
        boxes.append(rect)
        names.append(str(c.name))


func _check_full_button(b: Button, tag: String) -> void:
    var width := b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
    check(width + b.get_theme_stylebox("normal").get_minimum_size().x <= b.size.x + 1, "button caption uncut: " + tag)
    check(Rect2(Vector2.ZERO, Ui.FRAME).encloses(b.get_global_rect()), "button fully on screen: " + tag)


func _check_full_label(label: Label, tag: String) -> void:
    var width := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
    check(width <= label.size.x + 1, "label caption uncut: " + tag)
