extends Control
## In-game entry to the rebuilt motel. Transient choices, no save/progression writes.
const MISSION="res://scenes/dev/motel_ring_mission.tscn"
var actions:Array[Button]=[]
var team:CheckBox
var config:Label
var error_label:Label
func _ready()->void:
    Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var bg:=ColorRect.new();bg.color=Color("172b2b");bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);add_child(bg)
    var center:=CenterContainer.new();center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);add_child(center)
    var panel:=PanelContainer.new();panel.custom_minimum_size=Vector2(680,0)
    var style:=StyleBoxFlat.new();style.bg_color=Color("223a38");style.border_color=Color("718474");style.set_border_width_all(1);style.content_margin_left=32;style.content_margin_right=32;style.content_margin_top=24;style.content_margin_bottom=24
    panel.add_theme_stylebox_override("panel",style);center.add_child(panel)
    var col:=VBoxContainer.new();col.add_theme_constant_override("separation",12);panel.add_child(col)
    line(col,"NIGHTFALL LODGE  /  COURTYARD RING",16,Color("c5b89a"))
    line(col,"夜栖旅馆 · 双环行动",32,Color("eee7d7"))
    line(col,"两层围合 · 16 间客房 · 双楼梯 · 内外廊换位",18,Color("c5d2c6"))
    for i in 4:
        var operation:=i
        var b:=button(col,["清剿｜控制嫌犯，收集物证并撤离","解救｜释放两名人质，护送至前场","守点｜守住办公室，阻止三路增援","突袭｜找到二层装置，拆除后撤离"][i])
        b.pressed.connect(func()->void:launch(operation));actions.append(b)
    team=CheckBox.new();team.text="携带 AI 队友";team.button_pressed=GameState.with_buddy;team.custom_minimum_size.y=42;team.add_theme_font_size_override("font_size",18);col.add_child(team)
    var row:=HBoxContainer.new();row.add_theme_constant_override("separation",12);col.add_child(row)
    var difficulty:=button(row,"切换难度");difficulty.pressed.connect(func()->void:GameState.difficulty=(GameState.difficulty+1)%GameState.DIFF_NAMES.size();refresh())
    var variant:=button(row,"切换时段");variant.pressed.connect(func()->void:GameState.level_variant=(GameState.level_variant+1)%3;refresh())
    config=line(col,"",18,Color("c5d2c6"));refresh()
    line(col,"独立重制地图；本入口不写入旧生涯、解锁或排行榜。",16,Color("c5b89a"))
    error_label=line(col,"",16,Color("ffbe9d"));error_label.visible=false
    var back:=button(col,"返回游戏主菜单");back.pressed.connect(back_to_game)
    actions[0].grab_focus()
func line(parent:Node,text:String,size:int,color:Color)->Label:
    var label:=Label.new();label.text=text;label.add_theme_font_size_override("font_size",size);label.add_theme_color_override("font_color",color);parent.add_child(label);return label
func button(parent:Node,text:String)->Button:
    var b:=Button.new();b.text=text;b.custom_minimum_size=Vector2(0,44);b.add_theme_font_size_override("font_size",18);b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;parent.add_child(b);return b
func refresh()->void:
    config.text="难度：%s　/　时段：%s"%[GameState.DIFF_NAMES[GameState.difficulty],["夜间","白天","阴雨"][GameState.level_variant]]
func launch(operation:int)->void:
    GameState.op=clampi(operation,0,3);GameState.with_buddy=team.button_pressed;GameState.daily_mode=false;GameState.pending_seed=0
    var error:=get_tree().change_scene_to_file(MISSION)
    if error!=OK:error_label.text="无法载入地图，请检查资源完整性："+str(error);error_label.visible=true
func back_to_game()->void:
    GameState.auto_start=false;GameState.daily_mode=false
    get_tree().change_scene_to_file("res://scenes/main.tscn")
func _unhandled_key_input(event:InputEvent)->void:
    if event.is_action_pressed("ui_cancel"):back_to_game()
