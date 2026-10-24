extends Node3D
## File-backed library; opening never instantiates a mission or simulation actor.
const Ui = preload("res://scripts/ui/ui_kit.gd")
const Live = preload("res://scripts/replay/live_replay.gd")
var replay: Node
var status: Label
var entries: VBoxContainer
var ui: CanvasLayer

func _ready() -> void:
    get_tree().paused = false
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
    replay = Live.new(); add_child(replay)
    ui = CanvasLayer.new(); ui.layer = 20; add_child(ui)
    var backdrop := ColorRect.new(); backdrop.color = Color(0.025, 0.035, 0.05)
    backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); ui.add_child(backdrop)
    Ui.label(ui, "战局回放库", 32, Ui.GOLD, Vector2(48,32), Vector2(1184,50))
    Ui.label(ui, "整局视觉记录 · 不运行 AI / 伤害 / 计分 · 无音频 · 需要相同游戏资产版本", 18, Ui.MUTED, Vector2(48,90), Vector2(1184,40))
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
    var dir := DirAccess.open("user://replays")
    if dir == null:
        status.text = "暂无已完成回放；开局前启用录制，结算时自动保存。"
        return
    var names: Array[String] = []
    for name in dir.get_directories():
        if FileAccess.file_exists("user://replays".path_join(name).path_join("session.cqbs")): names.append(name)
    names.sort(); names.reverse()
    for name in names:
        var path := "user://replays".path_join(name).path_join("session.cqbs")
        var button := Ui.button(entries, "播放 · " + name, 20)
        button.custom_minimum_size = Vector2(1100,48)
        button.pressed.connect(func() -> void:
            status.text = "正在验证全部分段与视觉存档……"
            if not replay.open_file(path): status.text = "无法打开：" + replay.last_error)
    status.text = "%d 份完整回放。未完成/写入失败的临时目录不会冒充已完成战局。" % names.size()
