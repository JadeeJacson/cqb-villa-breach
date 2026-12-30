extends RefCounted
## A true output switch. Never rewrites an existing gain slider.
const Ui:=preload("res://scripts/ui/ui_kit.gd")
const Focus:=preload("res://scripts/ui/graphics_focus.gd")

class OutputSwitch extends Button:
    func sync(muted:bool)->void:
        set_pressed_no_signal(muted)
        text="声音：静音" if muted else "声音：开启"
        tooltip_text="恢复声音，保留之前的音量。" if muted else "静音所有游戏声音，不改变主音量、语音或环境音量。"

    func choose(value:bool)->void:
        if GameState.set_master_muted(value)!=OK:
            tooltip_text="声音已在本次游戏切换，但未能保存到设置文件。"

static func add_to(root:Control,previous:BaseButton)->Button:
    var button:=OutputSwitch.new()
    button.name="MasterMute"
    button.toggle_mode=true
    button.add_theme_font_size_override("font_size",Ui.S_BODY)
    root.add_child(button)
    button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
    button.offset_left=-180
    button.offset_right=-34
    button.offset_top=28
    button.offset_bottom=68
    Focus.enable(button)
    # Keep the established first Tab entry. Thereafter the two settings
    # controls are reachable in order; never install a gameplay hotkey.
    if previous!=null:
        previous.focus_next=previous.get_path_to(button)
        button.focus_previous=button.get_path_to(previous)
    button.toggled.connect(button.choose)
    # The receiver owns this connection: each active menu updates, and a
    # destroyed menu cannot survive as a bound argument on an autoload.
    GameState.master_mute_changed.connect(button.sync)
    button.sync(GameState.master_muted)
    return button
