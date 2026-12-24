extends Node
## Real panel/input, with a disposable preferences backend when run in isolation.
const PanelScript=preload("res://scripts/ui/graphics_panel.gd")
var ok:=0
var bad:=0
func ck(v:bool,msg:String):
    if v:ok+=1
    else:bad+=1;print("TAB_FAIL ",msg)
func stroke(code:Key,ctrl:=false,echo:=false,shift:=false)->void:
    var key:=InputEventKey.new();key.keycode=code;key.physical_keycode=code
    key.ctrl_pressed=ctrl;key.echo=echo;key.shift_pressed=shift;key.pressed=true
    get_viewport().push_input(key)
    key=key.duplicate() as InputEventKey;key.echo=false;key.pressed=false;get_viewport().push_input(key)
func verify_page(p:Node,index:int):
    ck(p._active_group==PanelScript.Gfx.GROUPS[index].id,"visible group matches request")
    for i in p._tab_buttons.size():
        var b:Button=p._tab_buttons[i]
        ck(b.toggle_mode and b.button_pressed==(i==index),"native selected state: "+b.name)
        var marker:=b.get_node_or_null("CurrentGroupMark") as ColorRect
        ck(marker!=null and marker.visible==(i==index) and marker.mouse_filter==Control.MOUSE_FILTER_IGNORE and marker.focus_mode==Control.FOCUS_NONE,"non-interactive visible shape: "+b.name)
        ck(marker!=null and b.get_global_rect().encloses(marker.get_global_rect()) and marker.size.y>=2,"within tab bounds")
func _ready():run.call_deferred()
func run():
    if not OS.get_cmdline_user_args().has("--isolated-settings-qa"):
        get_tree().quit(2);return
    var p:=PanelScript.new();var opener:=Button.new();add_child(opener);opener.grab_focus();add_child(p);p.open_panel()
    await get_tree().process_frame
    var n:int=p._tab_buttons.size()
    var before:String=PanelScript.Gfx.preset_id
    verify_page(p,0)
    for i in n:
        stroke(KEY_PAGEDOWN,true)
        await get_tree().process_frame
        verify_page(p,(i+1)%n)
        ck(get_viewport().gui_get_focus_owner()==p._tab_buttons[(i+1)%n],"shortcut places focus on current tab")
    stroke(KEY_PAGEUP,true)
    await get_tree().process_frame
    verify_page(p,n-1)
    stroke(KEY_PAGEDOWN,true,true);stroke(KEY_PAGEDOWN);stroke(KEY_PAGEDOWN,true,false,true)
    ck(p._active_group==PanelScript.Gfx.GROUPS[n-1].id,"ignore repeat, unmodified and competing chords")
    p._tab_buttons[0].grab_focus();stroke(KEY_ENTER);await get_tree().process_frame
    verify_page(p,0)
    stroke(KEY_ENTER);await get_tree().process_frame
    verify_page(p,0)
    var choice:=p._rows.find_children("*","OptionButton",true,false)[0] as OptionButton
    choice.grab_focus()
    stroke(KEY_ENTER);await get_tree().process_frame
    ck(choice.get_popup().visible,"choice popup is open")
    var pg:=InputEventKey.new();pg.keycode=KEY_PAGEDOWN;pg.ctrl_pressed=true;pg.pressed=true
    choice.get_popup().push_input(pg)
    ck(p._active_group==PanelScript.Gfx.GROUPS[0].id,"popup navigation stays in popup")
    choice.get_popup().hide()
    ck(before==PanelScript.Gfx.preset_id,"page navigation does not apply a graphics preset")
    p.close_panel();stroke(KEY_PAGEDOWN,true)
    ck(p._active_group==PanelScript.Gfx.GROUPS[0].id and get_viewport().gui_get_focus_owner()==opener,"closed panel ignores shortcut")
    print("Tab navigation: ",ok," passed, ",bad," failed");get_tree().quit(int(bad>0))
