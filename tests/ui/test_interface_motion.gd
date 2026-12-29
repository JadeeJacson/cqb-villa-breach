extends Node3D
## Real menu, pause page and autoload loading transition under a disposable profile.
const MenuCam = preload("res://scripts/ui/menu_cam.gd")
const Pause = preload("res://scripts/ui/pause_menu.gd")
const Results = preload("res://scripts/ui/results.gd")
const Gfx = preload("res://scripts/core/graphics_settings.gd")
var checks:=0
var failed:=0
func ck(ok:bool, desc:String)->void:
    checks+=1
    if not ok:
        failed+=1
        print("MOTION_FAIL ",desc)
func _ready()->void:
    process_mode=Node.PROCESS_MODE_ALWAYS
    run.call_deferred()
func frames(n:int)->void:
    for i in n:await get_tree().process_frame
func key(which:Key)->void:
    var e:=InputEventKey.new()
    e.keycode=which;e.physical_keycode=which;e.pressed=true
    get_viewport().push_input(e)
    var up:=e.duplicate() as InputEventKey;up.pressed=false
    get_viewport().push_input(up)
    await get_tree().process_frame
func button(menu:Node, name:String)->Button:
    return menu.find_child(name,true,false) as Button
func reduced()->bool:
    return GameState.get("ui_reduced_motion")==true
func run()->void:
    GameState.auto_start=false
    ck(GameState.get("ui_reduced_motion")==false,"existing profile keeps original animation default")
    var main:Node=(load(String(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene).instantiate()
    add_child(main)
    await frames(22)
    var cam:=main.get("menu_cam") as MenuCam
    var menu:=main.get("menu") as Node
    var panel:=menu.get_node("画质与性能")
    panel.call("open_panel")
    await frames(4)
    var control:=button(panel,"UiReducedMotion")
    ck(control!=null,"real main-menu graphics display page offers reduced motion")
    if control:
        ck(control.focus_mode==Control.FOCUS_ALL and control.get_global_rect().size.x>=180.0,"keyboard focus and readable control")
        control.grab_focus()
        await key(KEY_ENTER)
        control=button(panel,"UiReducedMotion")
    else:ck(false,"keyboard focus and readable control")
    ck(reduced(),"Enter enables independent comfort preference")
    ck(control!=null and get_viewport().gui_get_focus_owner()==control,"rebuilding preserves current option focus")
    ck(panel.get("_root").modulate.a==1.0,"in-flight graphics fade ends immediately")
    var cfg:=ConfigFile.new()
    ck(cfg.load(GameState.SETTINGS_PATH)==OK and cfg.get_value("video","ui_reduced_motion",false),"preference is written to player settings")
    GameState.set("ui_reduced_motion",false)
    GameState.call("_load_settings")
    ck(reduced(),"preference survives the original settings-load path")
    Gfx.apply_preset("low")
    panel.call("refresh")
    ck(reduced() and GameState.menu_background_motion,"quality presets do not overwrite comfort or stored background choice")
    Gfx.reset_to_defaults()
    panel.call("refresh")
    ck(reduced() and GameState.menu_background_motion,"quality reset preserves independent comfort")
    ck(GameState.walk_camera_bob==2,"reduced menu motion does not change actual walking camera preference")
    ck(button(panel,"MenuBackgroundMotion").disabled,"background control explains master override")
    cam.set_process(false)
    cam._t=MenuCam.FADE+1.0
    cam._process(0.0)
    var held:=cam.cam.transform
    cam._process(.7)
    ck(held.is_equal_approx(cam.cam.transform) and cam._fade.color.a==0.0,"preview becomes still despite stored dynamic choice")
    var timer:Timer=menu.get("_tip_timer")
    ck(timer!=null and timer.is_stopped(),"tip timer actually stops")
    var tip:Label=menu.get("_tip_label")
    var previous_tip:=tip.text
    menu.call("_next_tip")
    ck(tip.text==previous_tip and tip.modulate.a==1.0,"no automatic tip transition while reduced")
    menu.call("_play_entrance")
    var full:=true
    for child in menu.get("_root").get_children():
        if child is Control and child.visible:full=full and child.modulate.a==1.0
    ck(full,"main menu immediately legible, no staggered reveal")
    var hover:Button
    for child in menu.find_children("*","Button",true,false):
        if child.has_theme_stylebox_override("hover"):
            hover=child
            break
    ck(hover!=null,"real menu has hover treatment")
    if hover:
        hover.mouse_entered.emit()
        ck((hover.get_theme_stylebox("hover") as StyleBoxFlat).bg_color.a>0.0,"reduced mode retains immediate hover feedback")
    else:ck(false,"reduced mode retains immediate hover feedback")

    panel.call("close_panel")
    menu.visible=false
    var pause:=Pause.new()
    add_child(pause)
    get_tree().paused=true
    pause.visible=true
    pause.call("_play_open")
    ck(pause.get("_root").modulate.a==1.0,"pause UI is immediately legible")
    var pausepanel:=pause.get("_graphics_panel") as CanvasLayer
    pausepanel.call("open_panel")
    ck(button(pausepanel,"UiReducedMotion")!=null,"same preference on pause settings page")
    ck(pausepanel.get("_root").modulate.a==1.0,"reduced graphics panel opens without fade")
    pausepanel.call("close_panel")
    pause.visible=false
    var result_ui:=Results.new()
    add_child(result_ui)
    result_ui.call("_stamp_rank")
    ck(result_ui.get("_rank").modulate.a==1.0 and result_ui.get("_rank_rule").scale.is_equal_approx(Vector2.ONE),"result grade immediately visible and still")
    var label:=Label.new()
    result_ui.add_child(label)
    result_ui.call("_reveal",[label],.15)
    ck(label.modulate.a==1.0,"result item has no delayed reveal")
    result_ui.free()

    var gate:=get_tree().root.get_node("LoadingGate")
    gate.call("begin","准备场景")
    gate.call("hold","请稍候")
    ck(gate.visible and gate.get("_root").modulate.a==1.0 and gate.get("_content").modulate.a==1.0,"loading gate remains opaque but text is instant")
    ck(not gate.get("_sweep").visible and not gate.get("_bar_bg").visible,"no misleading frozen indeterminate bar")
    gate.call("_process",.3)
    ck(gate.get("_reticle").rotation_degrees==0.0,"no spinning loading ornament")
    gate.call("step","仍在加载")
    ck(gate.get("_status").text=="仍在加载","actual progress message still updates")
    gate.call("finish")
    ck(not gate.visible and not gate.is_processing(),"explicit finish releases static overlay")

    # Returning to the ordinary interface restores original independent choice.
    pause.visible=true
    pausepanel.call("open_panel")
    await frames(4)
    control=button(pausepanel,"UiReducedMotion")
    if control:
        control.grab_focus()
        await key(KEY_ENTER)
    ck(not reduced() and not button(pausepanel,"MenuBackgroundMotion").disabled,"turning off restores stored camera choice")
    cam._process(.6)
    ck(not held.is_equal_approx(cam.cam.transform),"original preview motion resumes")
    ck(timer!=null and not timer.is_stopped(),"original tip cycling resumes")
    # Still-camera preference is distinct; turning this setting off does not rewrite it.
    GameState.menu_background_motion=false
    if GameState.get("ui_reduced_motion")!=null:
        GameState.set("ui_reduced_motion",true)
        GameState.set("ui_reduced_motion",false)
    ck(not GameState.menu_background_motion,"master toggle retains a previously still background choice")
    pause.call("_play_open")
    ck(pause.get("_root").modulate.a==0.0,"normal pause opens with original fade")
    GameState.set("ui_reduced_motion",true)
    ck(pause.get("_root").modulate.a==1.0,"switching preference while pause fade active settles it")
    GameState.set("ui_reduced_motion",false)
    gate.call("begin","普通加载")
    gate.call("hold")
    gate.call("_process",.25)
    ck(gate.get("_reticle").rotation_degrees>1.0 and gate.get("_sweep").visible,"original animated loading works again")
    gate.call("finish")
    gate.call("_process",1.0)
    ck(not gate.visible,"normal fade still closes")
    pause.free()
    get_tree().paused=false
    main.free()
    print("[INTERFACE-MOTION] checks=%d failed=%d" % [checks,failed])
    get_tree().quit(int(failed>0))
