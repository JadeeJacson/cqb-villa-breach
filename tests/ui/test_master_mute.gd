extends Node
## Exercise actual pre-game and paused controls, native audio bus and saved config.
const Main:=preload("res://scripts/ui/main_menu.gd")
const Pause:=preload("res://scripts/ui/pause_menu.gd")
var checks:=0
var failed:=0
var saved:=PackedByteArray()
var had_file:=false
var prior:={}
var listener_count:=-1
var menu:CanvasLayer
var pause:CanvasLayer
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:failed+=1;print("MASTER_MUTE_FAIL ",label)
func _ready()->void:
    process_mode=Node.PROCESS_MODE_ALWAYS
    run.call_deferred()
func push_key(key:Key)->void:
    var event:=InputEventKey.new();event.keycode=key;event.physical_keycode=key;event.pressed=true
    get_viewport().push_input(event)
    var up:=event.duplicate() as InputEventKey;up.pressed=false;get_viewport().push_input(up)
    await get_tree().process_frame
func config()->ConfigFile:
    var c:=ConfigFile.new();c.load(GameState.SETTINGS_PATH);return c
func master()->int:return AudioServer.get_bus_index("Master")
func mute()->bool:return AudioServer.is_bus_mute(master())
func actual_mix(gain:float,voice:float,ambience:float)->bool:
    for track in [["Master",gain],["Voice",voice],["Ambience",ambience]]:
        var index:=AudioServer.get_bus_index(track[0])
        if index<0 or not is_equal_approx(AudioServer.get_bus_volume_db(index),float(track[1])):return false
    return true
func on_screen(button:Button)->bool:
    if not get_viewport().get_visible_rect().encloses(button.get_global_rect()):return false
    # Ignore fullscreen hit surfaces and ancestors; ensure the new button does
    # not cover another visible text/interactive control in this menu.
    for control in button.get_parent().find_children("*","Control",true,false):
        if control==button or not control.is_visible_in_tree():continue
        if control is BaseButton or control is Label or control is Slider:
            if button.get_global_rect().intersects(control.get_global_rect()):return false
    return true
func finish()->void:
    get_tree().paused=false
    if is_instance_valid(menu):menu.free()
    if is_instance_valid(pause):pause.free()
    if listener_count>=0:
        ck(GameState.get_signal_connection_list("master_mute_changed").size()==listener_count,"destroyed menus leave no autoload listener")
    if had_file:
        var f:=FileAccess.open(GameState.SETTINGS_PATH,FileAccess.WRITE)
        if f:f.store_buffer(saved);f.close()
    elif FileAccess.file_exists(GameState.SETTINGS_PATH):
        DirAccess.remove_absolute(GameState.SETTINGS_PATH)
    GameState._load_settings()
    GameState.volume_db=prior.master
    GameState.voice_volume_db=prior.voice
    GameState.ambience_volume_db=prior.ambience
    if prior.has("mute_flag"):GameState.set("master_muted",prior.mute_flag)
    GameState._apply_volume()
    AudioServer.set_bus_mute(master(),prior.mute)
    print("[MASTER-MUTE] checks=%d failed=%d"%[checks,failed]);get_tree().quit(int(failed>0))
# These modes are only for the independent fresh-process runner. Refuse to
# write a fixture anywhere except its deliberately isolated marked directory.
func profile_run(mode:String)->void:
    var base:=OS.get_environment("CQB_MUTE_TEST_PROFILE").simplify_path()
    var active:=ProjectSettings.globalize_path("user://").simplify_path()
    if base.is_empty() or not active.begins_with(base+"/") or not FileAccess.file_exists(base.path_join(".isolated-mute-profile")):
        printerr("Refusing mute fixture outside an isolated fresh-process profile")
        get_tree().quit(2);return
    if mode=="write-muted":
        ck(not mute(),"fresh profile begins audible")
        GameState.volume_db=-16;GameState.voice_volume_db=-7;GameState.ambience_volume_db=-11
        GameState.save_settings()
        ck(GameState.call("set_master_muted",true)==OK and mute(),"write native mute and original mix")
    elif mode in ["reopen-muted","reopen-audible"]:
        var want:=mode=="reopen-muted"
        ck(mute()==want and bool(GameState.get("master_muted"))==want,"autoload restored persisted bus state in a fresh process")
        ck(actual_mix(-16,-7,-11),"non-default mix survives process exit")
        var start:=Main.new();add_child(start)
        var button:=start.find_child("MasterMute",true,false) as Button
        ck(button!=null and button.button_pressed==want,"fresh main menu announces restored state")
        if want:
            button.grab_focus();await push_key(KEY_ENTER)
            ck(not mute() and not button.button_pressed,"restore sound from real menu before any play")
        start.free()
    else:ck(false,"unknown restart stage")
    print("[MUTE-RESTART] mode=%s checks=%d failed=%d"%[mode,checks,failed]);get_tree().quit(int(failed>0))

func run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()>0:
        await profile_run(args[0]);return
    had_file=FileAccess.file_exists(GameState.SETTINGS_PATH)
    if had_file:saved=FileAccess.get_file_as_bytes(GameState.SETTINGS_PATH)
    prior={"master":GameState.volume_db,"voice":GameState.voice_volume_db,"ambience":GameState.ambience_volume_db,"mute":mute()}
    if GameState.has_method("set_master_muted"):prior["mute_flag"]=bool(GameState.get("master_muted"))
    var fixture:=ConfigFile.new()
    fixture.set_value("audio","volume_db",-13.0);fixture.set_value("audio","voice_volume_db",-6.0)
    fixture.set_value("audio","ambience_volume_db",-9.0);fixture.set_value("unrelated_qa","keep","independent field")
    ck(fixture.save(GameState.SETTINGS_PATH)==OK,"isolated old profile without a mute key")
    GameState._load_settings()
    if GameState.has_signal("master_mute_changed"):
        listener_count=GameState.get_signal_connection_list("master_mute_changed").size()
    menu=Main.new();add_child(menu)
    pause=Pause.new();add_child(pause)
    await get_tree().process_frame
    var mb:=menu.find_child("MasterMute",true,false) as Button
    var pb:=pause.find_child("MasterMute",true,false) as Button
    ck(GameState.has_method("set_master_muted"),"master mute preference separate from gain")
    ck(mb!=null and pb!=null,"available before playing and in the real pause UI")
    if mb==null or pb==null or not GameState.has_method("set_master_muted"):finish();return
    ck(not bool(GameState.get("master_muted")) and not mute(),"old profiles default to audible")
    ck(mb.focus_mode==Control.FOCUS_ALL and pb.focus_mode==Control.FOCUS_ALL and mb.toggle_mode and pb.toggle_mode,"both real toggle buttons support keyboard")
    ck(on_screen(mb) and mb.is_visible_in_tree(),"main entry in empty visible canvas")
    menu._help_panel.visible=true;await get_tree().process_frame
    ck(not mb.is_visible_in_tree(),"main drawer hides underlying mute control")
    menu._help_panel.visible=false;menu._graphics_panel.open_panel();await get_tree().process_frame
    ck(not mb.is_visible_in_tree(),"main graphics overlay also removes underlying mute from focus order")
    menu._graphics_panel.close_panel();await get_tree().process_frame
    ck(mb.is_visible_in_tree(),"main mute returns after closing overlays")
    var current:=get_viewport().gui_get_focus_owner()
    if current:current.release_focus()
    for i in 32:
        await push_key(KEY_TAB)
        if mb.has_focus():break
    ck(mb.has_focus(),"real main-menu Tab navigation reaches mute")
    await push_key(KEY_ENTER)
    ck(mute() and bool(GameState.get("master_muted")),"real Enter immediately mutes native master output")
    ck(mb.button_pressed and pb.button_pressed and mb.text.contains("静音") and pb.text.contains("静音"),"two open menu instances synchronize their labels and checked state")
    ck(actual_mix(-13,-6,-9),"muting keeps the three existing gains")
    var persisted:=config()
    ck(persisted.get_value("audio","master_muted",null)==true and persisted.get_value("unrelated_qa","keep",null)=="independent field","toggle persists only its field without clobbering other settings")
    # Restore a saved muted state after deliberately changing the session.
    AudioServer.set_bus_mute(master(),false)
    GameState._load_settings()
    ck(mute() and mb.button_pressed,"loading saved preference synchronizes the actual master bus")
    menu.visible=false;pause.visible=true;get_tree().paused=true
    await get_tree().process_frame
    ck(on_screen(pb) and pb.is_visible_in_tree(),"pause control is visible, does not overlap a slider/label")
    pause._bind_panel.visible=true;await get_tree().process_frame
    ck(not pb.is_visible_in_tree(),"keybinding dialog hides the underlying pause mute")
    pause._bind_panel.visible=false;pause._graphics_panel.open_panel();await get_tree().process_frame
    ck(not pb.is_visible_in_tree(),"paused graphics overlay owns its keyboard focus")
    pause._graphics_panel.close_panel();await get_tree().process_frame
    ck(pb.is_visible_in_tree(),"pause mute returns when dialogs close")
    var slider:HSlider
    for s:HSlider in pause.find_children("*","HSlider",true,false):
        if s.min_value==-30 and s.max_value==6 and is_equal_approx(s.position.x,660):
            slider=s;break
    ck(slider!=null,"actual existing main volume slider")
    if slider:
        slider.value=-17
        ck(mute() and is_equal_approx(GameState.volume_db,-17) and is_equal_approx(AudioServer.get_bus_volume_db(master()),-17),"changing the gain while muted cannot unmute sound")
    current=get_viewport().gui_get_focus_owner()
    if current:current.release_focus()
    for i in 34:
        await push_key(KEY_TAB)
        if pb.has_focus():break
    ck(pb.has_focus(),"real keyboard focus reaches mute while game is paused")
    await push_key(KEY_ENTER)
    ck(not mute() and not pb.button_pressed and not mb.button_pressed,"pause Enter restores sound and both labels")
    ck(actual_mix(-17,-6,-9),"restores selected mix, does not force maximum volume")
    GameState.save_settings()
    ck(config().get_value("audio","master_muted",null)==false,"ordinary settings save preserves preference")
    # A malformed manual edit must not interpret nonempty 'false' as true.
    persisted=config();persisted.set_value("audio","master_muted","false");persisted.save(GameState.SETTINGS_PATH)
    GameState._load_settings()
    ck(not mute() and not bool(GameState.get("master_muted")),"malformed mute key falls back to audible")
    finish()
