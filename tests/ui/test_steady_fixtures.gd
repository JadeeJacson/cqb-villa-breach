extends Node3D
## Exercise the production display controls and the real prop-lamp controllers.
const Lights := preload("res://scripts/props/prop_light.gd")
const Fx := preload("res://scripts/props/prop_lamp_fx.gd")
const Pause := preload("res://scripts/ui/pause_menu.gd")
const Gfx := preload("res://scripts/core/graphics_settings.gd")
var checks := 0
var failed := 0

func ck(ok: bool, desc: String) -> void:
    checks+=1
    if not ok:
        failed+=1
        print("STEADY_FIXTURE_FAIL ",desc)

func _ready() -> void:
    process_mode=Node.PROCESS_MODE_ALWAYS
    run.call_deferred()

func frames(n: int) -> void:
    for i in n: await get_tree().process_frame

func press(key: Key) -> void:
    var e:=InputEventKey.new()
    e.keycode=key;e.physical_keycode=key;e.pressed=true
    get_viewport().push_input(e)
    var up:=e.duplicate() as InputEventKey
    up.pressed=false;get_viewport().push_input(up)
    await get_tree().process_frame

func brightnesses(fx: Fx, count: int, delta: float) -> PackedFloat32Array:
    var trace:=PackedFloat32Array()
    for i in count:
        fx._process(delta)
        trace.append(fx.brightness())
    return trace

func span(values: PackedFloat32Array) -> float:
    var low:=INF
    var high:=-INF
    for v in values:
        low=minf(low,v);high=maxf(high,v)
    return high-low

func nondecreasing(values: PackedFloat32Array) -> bool:
    for i in range(1,values.size()):
        if values[i]+.00001<values[i-1]:return false
    return true

func fixture(mode: int, powered: bool) -> Fx:
    var node: Node3D=Lights.lamp_table({"on":powered}) if mode==Fx.Mode.INCANDESCENT else Lights.tube_fluorescent({"on":powered})
    var fx:=node.find_child("LampFx",true,false) as Fx
    fx.mode=mode
    add_child(node)
    fx.set_process(false)
    return fx

func run() -> void:
    var has_pref:=GameState.has_signal("steady_fixture_lights_changed")
    ck(has_pref,"independent decorative lamp preference")
    GameState.auto_start=false
    var main: Node=(load(String(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene).instantiate()
    add_child(main);await frames(24)
    var menu: Node=main.get("menu")
    var panel: CanvasLayer=menu.get_node("画质与性能")
    panel.call("open_panel");await frames(6)
    var button:=panel.find_child("SteadyFixtureLights",true,false) as Button
    ck(button!=null,"main menu > graphics > display has steady decorative lights")
    var traces: Dictionary={}
    var model:=fixture(Fx.Mode.FAULTY,true)
    model._seed_i=0;model._t=2.12;model._process(0.0)
    traces["faulty_standard"]=Array(brightnesses(model,210,1.0/30.0))
    var tubes:=fixture(Fx.Mode.FLUORESCENT,false)
    tubes.set_on(true)
    var original:=brightnesses(tubes,72,1.0/120.0)
    traces["tube_standard"]=Array(original)
    ck(not nondecreasing(original) and span(original)>.8,"default production tube retains authored strike")
    if not has_pref or button==null:finish();return
    ck(not GameState.get("steady_fixture_lights"),"default does not change the original style")
    ck(button.focus_mode==Control.FOCUS_ALL and button.tooltip_text.contains("其他"),"keyboard reachable, scoped explanation")
    var previous:=panel.find_child("UiReducedMotion",true,false) as Button
    previous.grab_focus()
    await press(KEY_TAB)
    ck(get_viewport().gui_get_focus_owner()==button,"actual Tab order reaches the new control from existing display row")
    ck(get_viewport().get_visible_rect().encloses(button.get_global_rect()) and
        not button.get_global_rect().intersects((panel.get("_footer") as Control).get_global_rect()),"comfort control is visible and clear of footer")
    await press(KEY_ENTER)
    ck(GameState.get("steady_fixture_lights")==true and button.text=="稳定","keyboard changes the actual comfort option")
    ck(get_viewport().gui_get_focus_owner()==button,"focus stays on this row")
    var cfg:=ConfigFile.new()
    ck(cfg.load(GameState.SETTINGS_PATH)==OK and cfg.get_value("video","steady_fixture_lights",false),"stored in player config")
    GameState.set("steady_fixture_lights",false)
    GameState.call("_load_settings")
    ck(GameState.get("steady_fixture_lights")==true,"survives settings reload")
    Gfx.apply_preset("low");Gfx.reset_to_defaults()
    ck(GameState.get("steady_fixture_lights")==true and GameState.ui_reduced_motion==false,"quality presets/reset do not change comfort; interface motion stays independent")
    # Deterministic existing fixture in its off lobe: switching to the steady
    # preference must not jump from black to full in the next update.
    GameState.set("steady_fixture_lights",false)
    model._t=2.12;model._process(0.0)
    ck(is_zero_approx(model.brightness()),"the existing original faulty fixture is actually at a dark interval")
    GameState.set("steady_fixture_lights",true)
    var from_dark:=brightnesses(model,210,1.0/30.0)
    ck(from_dark[0]<.1 and nondecreasing(from_dark) and is_equal_approx(from_dark[-1],1),"transition from an already dark running fixture is a single bounded recovery")
    traces["faulty_steady"]=Array(from_dark)
    var modes: Array=[Fx.Mode.INCANDESCENT,Fx.Mode.FLUORESCENT,Fx.Mode.FAULTY,Fx.Mode.LED]
    for mode: int in modes:
        var fx:=fixture(mode,false)
        ck(is_zero_approx(fx.brightness()),"powered-off fixture remains dark %s"%mode)
        var before_state:=fx.light.visible
        fx.set_on(true)
        var rising:=brightnesses(fx,100,1.0/120.0)
        ck(rising[0]<.15 and is_equal_approx(rising[-1],1.0) and nondecreasing(rising),"cold-start rises once %s"%mode)
        if mode==Fx.Mode.FLUORESCENT:traces["tube_steady"]=Array(rising.slice(0,72))
        var glow: StandardMaterial3D=fx.filament.material_override
        var steady:=brightnesses(fx,480,1.0/60.0)
        ck(span(steady)<.000001 and is_equal_approx(steady[-1],1.0),"8 s long steady fixture energy %s"%mode)
        ck(glow.emission_enabled and is_equal_approx(glow.emission_energy_multiplier,fx.base_filament),"emissive bulb follows stable light %s"%mode)
        fx.light.visible=false
        fx._process(.016)
        ck(before_state and not fx.light.visible,"budget can still hide the light %s"%mode)
        fx.set_on(false);fx._process(.016)
        ck(not fx.is_on() and is_zero_approx(fx.brightness()) and is_zero_approx(glow.emission_energy_multiplier),"power switch controls bulb and energy %s"%mode)
    # A hidden Light3D and independently powered sibling keep their state.
    var first:=fixture(Fx.Mode.FLUORESCENT,false)
    var second:=fixture(Fx.Mode.FLUORESCENT,true)
    first.set_on(true);first._process(.07)
    var value:=first.brightness()
    ck(is_equal_approx(value,.07/.45) and is_equal_approx(second.brightness(),1.0),"different fixture instances and a long frame remain independent")
    var args:=OS.get_cmdline_user_args()
    if args.size()==1:
        var stream:=FileAccess.open(args[0],FileAccess.WRITE)
        ck(stream!=null,"capture output is writable")
        if stream!=null:
            stream.store_string(JSON.stringify(traces))
            stream.close()
    panel.call("close_panel");menu.visible=false
    var pause:=Pause.new()
    add_child(pause);get_tree().paused=true;pause.visible=true
    var pp:=pause.get("_graphics_panel") as CanvasLayer
    pp.call("open_panel");await frames(5)
    var pbutton:=pp.find_child("SteadyFixtureLights",true,false) as Button
    ck(pbutton!=null and pbutton.text=="稳定","real paused graphics panel reflects preference")
    if pbutton:
        pbutton.grab_focus();await press(KEY_ENTER)
    ck(GameState.get("steady_fixture_lights")==false,"paused Enter restores standard style")
    ck(not GameState.get("ui_reduced_motion"),"decorative lamp setting does not change unrelated preferences")
    get_tree().paused=false
    var normal_again:=brightnesses(tubes,150,1.0/120.0)
    ck(span(normal_again)>.025,"already-mounted tube resumes original behaviour")
    pp.call("close_panel")
    print("STEADY_FIXTURES samples=4 modes x (100 ramp + 480 hold), saved and toggled through main/pause menus")
    finish()

func finish() -> void:
    print("[STEADY-FIXTURES] checks=%d failed=%d"%[checks,failed])
    get_tree().quit(int(failed>0))
