extends Control
## 实验室入口。两种打开方式：
## - 主菜单右侧「实验室 · 接入中」：只列「接入中」，Esc / 返回按钮回主菜单；
## - 双击 start-whitebox-labs.bat（带 --standalone）：列全部三档，Esc 退出。
##
## 每个实验室都用独立进程打开（OS.create_process）：多数实验室按 Esc 直接 get_tree().quit()，
## 同进程切场景会把游戏 / 入口一起关掉。内容全部来自 lab_registry.gd。

const Registry := preload("res://scripts/lab/lab_registry.gd")
const Ui := preload("res://scripts/ui/ui_kit.gd")
const META_FROM_GAME := "lab_hub_from_game"

var _from_game := false
var _status: Label


func _ready() -> void:
    _from_game = bool(Engine.get_meta(META_FROM_GAME, false))
    Engine.set_meta(META_FROM_GAME, false)
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _build()


func _build() -> void:
    var bg := ColorRect.new()
    bg.color = Color(0.03, 0.04, 0.06)
    bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(bg)

    var margin := MarginContainer.new()
    margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    for side in ["left", "right", "top", "bottom"]:
        margin.add_theme_constant_override("margin_" + side, 28)
    add_child(margin)

    var root := VBoxContainer.new()
    root.add_theme_constant_override("separation", 8)
    margin.add_child(root)

    root.add_child(_label("实 验 室", Ui.S_TITLE, Ui.INK, false, true))
    var sub := "接入中：内容已在 main、正要接入主游戏。" if _from_game \
        else "接入中 / 白膜 / 归档 三档；每个实验室在独立窗口打开。"
    root.add_child(_label(sub, Ui.S_TINY, Ui.MUTED, false, false))

    var scroll := ScrollContainer.new()
    scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    root.add_child(scroll)

    var list := VBoxContainer.new()
    list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    list.add_theme_constant_override("separation", 6)
    scroll.add_child(list)

    var tiers: Array = [Registry.TIER_INTEGRATION] if _from_game else Registry.TIER_ORDER
    for tier in tiers:
        _add_tier(list, String(tier))

    var foot := HBoxContainer.new()
    foot.add_theme_constant_override("separation", 14)
    root.add_child(foot)
    _status = _label("", Ui.S_TINY, Ui.GOLD, false, false)
    _status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    foot.add_child(_status)
    var back := Ui.button(foot, "返回主菜单" if _from_game else "退出", Ui.S_BODY)
    back.custom_minimum_size = Vector2(160, 38)
    back.pressed.connect(_leave)


func _add_tier(list: VBoxContainer, tier: String) -> void:
    var rows: Array = Registry.entries(tier)
    if rows.is_empty():
        return
    list.add_child(_label(String(Registry.TIER_TITLES[tier]), Ui.S_LEAD, Ui.GOLD, false, true))
    list.add_child(_label(String(Registry.TIER_NOTES[tier]), Ui.S_TINY, Ui.MUTED, false, true))
    var group := ""
    for entry in rows:
        var g := String(entry.get("group", ""))
        if g != group:
            group = g
            list.add_child(_label("— " + g, Ui.S_BODY, Ui.INK, false, false))
        list.add_child(_row(entry))


func _row(entry: Dictionary) -> Control:
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 14)
    var button := Ui.button(row, String(entry["title"]), Ui.S_BODY)
    button.custom_minimum_size = Vector2(400, 34)
    button.alignment = HORIZONTAL_ALIGNMENT_LEFT
    var scene := String(entry.get("scene", ""))
    var available := scene != "" and not bool(entry.get("pending", false)) \
        and ResourceLoader.exists(scene)
    button.disabled = not available
    if available:
        button.pressed.connect(_open.bind(entry))
    var note := String(entry.get("note", ""))
    if not available:
        note = "【待补】" + note
    var label := _label(note, Ui.S_TINY, Ui.MUTED, false, true)
    label.custom_minimum_size = Vector2(380, 0)
    label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    row.add_child(label)
    return row


func _label(text: String, font_size: int, color: Color, bold: bool, wrap: bool) -> Label:
    var l := Label.new()
    l.text = text
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    if wrap:
        l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    Ui.ink(l, font_size, color, bold, 0)
    return l


func _open(entry: Dictionary) -> void:
    var args := PackedStringArray()
    for a in entry.get("engine_args", []):
        args.append(String(a))
    args.append("--path")
    args.append(ProjectSettings.globalize_path("res://"))
    args.append(String(entry["scene"]))
    var user_args: Array = entry.get("user_args", [])
    if not user_args.is_empty():
        args.append("--")
        for a in user_args:
            args.append(String(a))
    var pid := OS.create_process(OS.get_executable_path(), args)
    if pid > 0:
        _status.text = "已在独立窗口打开：%s" % String(entry["title"])
    else:
        _status.text = "无法启动：%s" % String(entry["title"])
        push_error("lab_hub cannot start %s" % String(entry["scene"]))


func _leave() -> void:
    if _from_game:
        get_tree().change_scene_to_file("res://scenes/main.tscn")
    else:
        AudioManager.request_quit()


func _unhandled_key_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo \
            and event.keycode == KEY_ESCAPE:
        _leave()
