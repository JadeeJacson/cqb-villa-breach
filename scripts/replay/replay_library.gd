extends Node3D
## File-backed library; opening never instantiates a mission or simulation actor.
const Ui = preload("res://scripts/ui/ui_kit.gd")
const Live = preload("res://scripts/replay/live_replay.gd")
const Session = preload("res://scripts/replay/replay_session.gd")
var replay: Node
var status: Label
var entries: VBoxContainer
var ui: CanvasLayer
var _armed_delete := ""

func _ready() -> void:
    get_tree().paused = false
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
    replay = Live.new(); add_child(replay)
    ui = CanvasLayer.new(); ui.layer = 20; add_child(ui)
    var backdrop := ColorRect.new(); backdrop.color = Color(0.025, 0.035, 0.05)
    backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); ui.add_child(backdrop)
    Ui.label(ui, "战局回放库", 32, Ui.GOLD, Vector2(48,32), Vector2(1184,50))
    Ui.label(ui, "整局战术复盘 · 默认第三人称自由飞行 · 不运行AI/伤害/计分 · 无音频", 18, Ui.MUTED, Vector2(48,90), Vector2(1184,40))
    var scroll := ScrollContainer.new(); scroll.position = Vector2(48,150); scroll.size = Vector2(1184,430)
    ui.add_child(scroll)
    entries = VBoxContainer.new(); entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    entries.add_theme_constant_override("separation", 12); scroll.add_child(entries)
    status = Ui.label(ui, "", 18, Ui.MUTED, Vector2(48,590), Vector2(1184,44))
    var refresh := Ui.button(ui,"刷新列表",20); refresh.position=Vector2(48,650);refresh.size=Vector2(300,44);refresh.pressed.connect(refresh_list)
    var back := Ui.button(ui,"返回主菜单",20); back.position=Vector2(932,650);back.size=Vector2(300,44)
    back.pressed.connect(func() -> void:
        get_tree().paused = false
        get_tree().change_scene_to_file("res://scenes/main.tscn"))
    refresh_list()

func refresh_list() -> void:
    for child in entries.get_children():
        entries.remove_child(child); child.queue_free()
    _armed_delete = ""
    var names := Session.library_names()
    if names.is_empty():
        status.text = "暂无已完成回放；开局前启用录制，结算时自动保存。"
        return
    for name in names:
        var path := Session.LIBRARY_ROOT.path_join(name).path_join("session.cqbs")
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 8)
        entries.add_child(row)
        var button := Ui.button(row, "播放 · " + _label_for(name, Session.read_meta(path)), 20)
        button.custom_minimum_size = Vector2(920,48)
        button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        button.pressed.connect(func() -> void:
            status.text = "正在验证全部分段与视觉存档……"
            if not replay.open_file(path): status.text = "无法打开：" + replay.last_error)
        var del := Ui.button(row, "删除", 20)
        del.custom_minimum_size = Vector2(150,48)
        del.pressed.connect(func() -> void: _delete_pressed(name, del))
    status.text = "%d 份完整回放（上限 %d 份，超出自动清最旧）。未完成/写入失败的临时目录不会冒充已完成战局。" % [names.size(), Session.MAX_SAVED]


## 行标签：有身份账（P4-4 起的新存档）显示「图 · 玩法 · 难度 · 结果 · 评级」，
## 老存档没有身份账，回退到时间戳目录名。
func _label_for(name: String, meta: Dictionary) -> String:
    if not meta.has("mission"):
        return name
    var s := "%s · %s · %s" % [String(meta["mission"]), String(meta["op"]), String(meta["difficulty"])]
    if meta.has("result"):
        s += " · " + String(meta["result"])
    if meta.has("rank") and not String(meta["rank"]).is_empty():
        s += " · 评级 " + String(meta["rank"])
    return s


## 删除是两步确认：第一次点只武装本行按钮，第二次才真删（删完刷新列表）。
func _delete_pressed(name: String, button: Button) -> void:
    if _armed_delete != name:
        _armed_delete = name
        button.text = "确认删除？"
        status.text = "再点一次「确认删除？」将永久删除这一份回放（清单与全部分片）。"
        return
    if Session.delete_library_entry(name):
        refresh_list()
    else:
        status.text = "删除失败：" + name
