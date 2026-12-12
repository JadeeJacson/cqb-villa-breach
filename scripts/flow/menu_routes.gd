extends RefCounted
## 主菜单与商场内嵌菜单共用的换景逻辑。行动的建图和重试仍归各场景。
const Settings := preload("res://scripts/tdm/tdm_settings.gd")
const Maps := preload("res://scripts/tdm/tdm_maps.gd")
const Modes := preload("res://scripts/tdm/mode_rules.gd")
const LINKS := {
    &"replay_library_requested": ["res://scenes/replay/replay_library.tscn", "回放档案"],
    &"channel_zero_requested": ["res://scenes/horror/channel_zero.tscn", "零号频道 · 深夜电视台"],
    &"training_requested": ["res://scenes/flow/training.tscn", "行动前训练"],
    &"environment_requested": ["res://scenes/dev/villa_art_slice.tscn", "别墅 · 旧切片预览"],
    &"motel_requested": ["res://scenes/dev/motel_ring_select.tscn", "夜栖旅馆 · 双环行动"],
    &"legacy_maps_requested": ["res://scenes/dev/legacy_maps.tscn", "经典地图"],
    &"labs_requested": ["res://scenes/labs/lab_hub.tscn", "内容与实验室"],
}


static func bind_menu(menu: MainMenu, start: Callable) -> void:
    menu.start_requested.connect(start)
    menu.quit_requested.connect(AudioManager.request_quit)
    menu.tdm_requested.connect(open_tdm, CONNECT_DEFERRED)
    for event: StringName in LINKS:
        menu.connect(event, _open_link.bind(event), CONNECT_DEFERRED)


static func _open_link(event: StringName) -> void:
    var link: Array = LINKS[event]
    if event == &"labs_requested":
        Engine.set_meta("lab_hub_from_game", true)
    if _transition(link[0], link[1]) != OK and event == &"labs_requested":
        Engine.remove_meta("lab_hub_from_game")


static func tdm_title(config: Dictionary, training: bool) -> String:
    var mode := "爆破训练" if training else Modes.display_name(config.mode)
    var arena := Maps.display_name("freight" if training else config.map)
    return "%s · %s" % [mode, arena]


static func open_tdm() -> Error:
    var title := tdm_title(Settings.read(), Settings.training_requested)
    var err := _transition("res://scenes/tdm/match.tscn", title)
    if err != OK:
        Settings.cancel_training_request()
    return err


static func _transition(path: String, title: String) -> Error:
    LoadingGate.get_tree().paused = false
    var err := LoadingGate.transition(path, title)
    if err != OK:
        LoadingGate.finish()
        push_error("Cannot open %s: %s" % [path, error_string(err)])
    return err
