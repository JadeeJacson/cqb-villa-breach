extends Node3D
const View=preload("res://scripts/fps/ak/fps_ak_reload_view.gd")
## Stage 03 isolated lab: refined hands + tactical reload. Isolated demo inventory only.
var camera: Camera3D
var vm_camera: Camera3D
var view: Node3D
var state_label: Label
var capture_mode=false
var held_ads=false
var yaw=0.0
var pitch=0.0
var origin=Vector3(0,1.62,3.0)
func material(color: Color,metal=0.0) -> StandardMaterial3D:
    var mat=StandardMaterial3D.new();mat.albedo_color=color;mat.roughness=.78;mat.metallic=metal;return mat
func cube(at: Vector3,size: Vector3,mat: Material) -> void:
    var m=MeshInstance3D.new();var b=BoxMesh.new();b.size=size;m.mesh=b;m.material_override=mat;m.position=at;add_child(m)
func _ready() -> void:
    capture_mode=not OS.get_environment("CQB_RELOAD_CAPTURE_DIR").is_empty()
    var environment=WorldEnvironment.new();var env=Environment.new();env.background_mode=Environment.BG_COLOR;env.background_color=Color("81909a");env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color("bccbd2");env.ambient_light_energy=.25;env.tonemap_mode=Environment.TONE_MAPPER_ACES;environment.environment=env;add_child(environment)
    var key=DirectionalLight3D.new();key.rotation_degrees=Vector3(-40,-25,0);key.light_energy=.7;key.shadow_enabled=true;key.layers=513;key.light_cull_mask=513;add_child(key)
    var fill=OmniLight3D.new();fill.position=Vector3(1.5,3,4);fill.light_energy=.35;fill.omni_range=10;fill.layers=513;fill.light_cull_mask=513;add_child(fill)
    var vm_fill=OmniLight3D.new();vm_fill.position=Vector3(-.7,2.5,4.5);vm_fill.light_energy=1.3;vm_fill.omni_range=5;vm_fill.layers=512;vm_fill.light_cull_mask=512;add_child(vm_fill) # controlled lab fill, not production world lighting
    cube(Vector3(0,-.10,-2),Vector3(10,.20,20),material(Color("677a82")))
    cube(Vector3(0,2,-9),Vector3(10,4,.20),material(Color("b5b8b0")))
    cube(Vector3(-4.5,2,-2),Vector3(.20,4,14),material(Color("8b9897")))
    cube(Vector3(4.5,2,-2),Vector3(.20,4,14),material(Color("8b9897")))
    for x in [-3.0,-1.5,0.0,1.5,3.0]:
        cube(Vector3(x,.005,-3.0),Vector3(.025,.01,11),material(Color("afbab2")))
    # Physical training target, deliberately blue/white so red-pixel audit is unambiguous.
    cube(Vector3(0,1.62,-6.9),Vector3(.80,1.10,.04),material(Color("e0e5df")))
    cube(Vector3(0,.6,-6.95),Vector3(.07,1.2,.07),material(Color("343f44")))
    for r in [.29,.22,.15,.075]:
        var m=MeshInstance3D.new();var disc=CylinderMesh.new();disc.top_radius=r;disc.bottom_radius=r;disc.height=.002;m.mesh=disc;m.position=Vector3(0,1.62,-6.86+(.30-r)*.02);m.rotation.x=PI/2;m.material_override=material(Color("253d4b") if r==.29 or r==.15 else Color("d2dfdc"));add_child(m)
    camera=Camera3D.new();camera.position=origin;camera.fov=75;camera.near=.03;camera.cull_mask=1;add_child(camera);camera.make_current()
    view=View.new();view.automatic=false;camera.add_child(view)
    var vp=SubViewport.new();vp.name="FPSViewViewport";vp.transparent_bg=true;vp.size=Vector2i(1280,720);vp.world_3d=get_world_3d();vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS;add_child(vp)
    vm_camera=Camera3D.new();vm_camera.fov=camera.fov;vm_camera.near=.01;vm_camera.far=6;vm_camera.cull_mask=512;vp.add_child(vm_camera);vm_camera.make_current();view.camera=vm_camera
    var layer=CanvasLayer.new();layer.layer=5;add_child(layer)
    var rect=TextureRect.new();rect.set_anchors_preset(Control.PRESET_FULL_RECT);rect.texture=vp.get_texture();rect.stretch_mode=TextureRect.STRETCH_SCALE;rect.mouse_filter=Control.MOUSE_FILTER_IGNORE;layer.add_child(rect)
    var hud=CanvasLayer.new();hud.layer=10;add_child(hud)
    var header_bg=ColorRect.new();header_bg.position=Vector2.ZERO;header_bg.size=Vector2(1280,100);header_bg.color=Color(.025,.045,.055,.84);header_bg.mouse_filter=Control.MOUSE_FILTER_IGNORE;hud.add_child(header_bg)
    var footer_bg=ColorRect.new();footer_bg.position=Vector2(0,676);footer_bg.size=Vector2(1280,44);footer_bg.color=Color(.025,.045,.055,.90);footer_bg.mouse_filter=Control.MOUSE_FILTER_IGNORE;hud.add_child(footer_bg)
    var title=Label.new();title.position=Vector2(28,20);title.text="AK / PALM HEEL CONTACT + REFERENCE FRAMING";title.add_theme_font_size_override("font_size",24);hud.add_child(title)
    state_label=Label.new();state_label.position=Vector2(28,57);state_label.add_theme_font_size_override("font_size",18);hud.add_child(state_label)
    var footer=Label.new();footer.position=Vector2(28,684);footer.text="Stage 03 isolated lab (demo inventory only)  |  RMB ADS  R reload  X cancel  P pause  Backspace reset  F -1 round  |  [ / ] intensity  0 off  9 preview";footer.add_theme_font_size_override("font_size",16);hud.add_child(footer)
    get_viewport().size_changed.connect(func(): vp.size=Vector2i(get_viewport().get_visible_rect().size))
    if capture_mode:call_deferred("capture")
    else:Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
func _unhandled_input(event: InputEvent) -> void:
    if capture_mode:return
    if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT:held_ads=event.pressed
    if event is InputEventKey and event.pressed and event.keycode==KEY_TAB:Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if Input.mouse_mode==Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode==KEY_1:view.set_optic_variant(0)
        elif event.keycode==KEY_2:view.set_optic_variant(1)
        elif event.keycode==KEY_R:view.request_reload()
        elif event.keycode==KEY_X:view.cancel_reload()
        elif event.keycode==KEY_P:view.paused=not view.paused
        elif event.keycode==KEY_BACKSPACE:view.reset_demo()
        elif event.keycode==KEY_F:view.rules.debug_consume_round()
        elif event.keycode==KEY_BRACKETLEFT:view.motion_strength=maxf(0.0,view.motion_strength-0.1)
        elif event.keycode==KEY_BRACKETRIGHT:view.motion_strength=minf(2.0,view.motion_strength+0.1)
        elif event.keycode==KEY_0:view.motion_strength=0.0
        elif event.keycode==KEY_9:view.motion_strength=1.0
    if event is InputEventMouseMotion and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
        yaw-=event.relative.x*.002;pitch=clampf(pitch-event.relative.y*.002,-1.1,1.1)
func _process(delta: float) -> void:
    if capture_mode:return
    camera.rotation=Vector3(pitch,yaw,0);view.wants_ads=held_ads;view.advance(delta)
    sync_camera(Vector3(.035 if Input.is_key_pressed(KEY_F1) else 0,0,0))
    state_label.text=status_text()
func sync_camera(eye_offset: Vector3) -> void:
    vm_camera.global_transform=camera.global_transform
    vm_camera.global_position+=camera.global_basis*eye_offset
    vm_camera.fov=camera.fov
    view.update_optic()
func status_text() -> String:
    var r=view.rules
    var where=[]
    for id in ["A","B","C"]:where.append("%s:%d@%s"%[id,int(r.rounds[id]),str(r.location[id])])
    var note=""
    var h=r.history.back() if not r.history.is_empty() else {}
    note="  |  motion %.1fx"%view.motion_strength
    if not h.is_empty() and (not h.ok or h.event in ["cancel","reload_abort"]):note+="  |  rules: %s %s"%[h.event,"REFUSED "+str(h.detail) if not h.ok else "ok"]
    return "%s | t=%.2fs | chamber %d | %s | total %d%s"%[view.last_phase.to_upper(),view.reload_t,r.chamber,"  ".join(where),r.total_rounds(),note]
## Deterministic continuous capture: every frame is a real Godot render at a fixed 1/30 s step.
## Script: ready -> tactical reload -> ADS check -> second request rejected (full) -> demo -1 round
## -> reload cancelled mid-carry (reverses, inventory restored) -> reset.
func capture() -> void:
    var directory=OS.get_environment("CQB_RELOAD_CAPTURE_DIR");DirAccess.make_dir_recursive_absolute(directory)
    var fps=int(OS.get_environment("CQB_RELOAD_CAPTURE_FPS")) if not OS.get_environment("CQB_RELOAD_CAPTURE_FPS").is_empty() else 30
    var feel_preview=OS.get_environment("CQB_RELOAD_CAPTURE_SCRIPT")=="feel"
    var only_reload=OS.get_environment("CQB_RELOAD_CAPTURE_SCRIPT")=="reload"
    await get_tree().process_frame
    var dt=1.0/fps
    var actions={}
    if only_reload:actions={int(0.3*fps):"reload"}
    else:actions={int(0.5*fps):"reload",int(4.2*fps):"ads_on",int(5.4*fps):"ads_off",int(6.2*fps):"reload",int(6.6*fps):"consume",int(7.0*fps):"reload",int(8.2*fps):"cancel",int(10.4*fps):"reset"}
    if feel_preview:actions={int(3.0*fps):"reload",int(7.0*fps):"ads_on",int(8.5*fps):"ads_off",int(10.0*fps):"consume",int(10.4*fps):"reload",int(11.6*fps):"cancel"}
    var total=int((15.0 if feel_preview else (3.6 if only_reload else 11.0))*fps)
    var report={"fps":fps,"frames":total,"scope":"continuous actual Godot render at fixed step; isolated lab, not production gameplay or target-hardware fps","frame_states":[],"actions":{}}
    for i in range(total):
        if actions.has(i):
            var a=actions[i];var r={}
            match a:
                "reload":r=view.request_reload()
                "cancel":r=view.cancel_reload()
                "reset":view.reset_demo();r={"ok":true}
                "consume":r={"ok":view.rules.debug_consume_round()}
                "ads_on":view.wants_ads=true;r={"ok":true}
                "ads_off":view.wants_ads=false;r={"ok":true}
            report.actions[str(i)]={"action":a,"result":r}
        view.advance(0.0 if i==0 else dt);sync_camera(Vector3.ZERO)
        state_label.text=status_text()
        await RenderingServer.frame_post_draw
        # Measured: skinned arms reach the screen one engine frame after the pose write, while
        # rigid weapon/magazine nodes are immediate. Render one settle frame of the *same*
        # state before saving so every saved frame is internally consistent (no interpolation).
        await RenderingServer.frame_post_draw
        var image=get_viewport().get_texture().get_image();var error=image.save_png(directory+"/frame-%04d.png"%i)
        if error!=OK:push_error("frame save failed");get_tree().quit(1);return
        var mags={}
        for id in view.mags:mags[id]=[view.mags[id].global_position.x,view.mags[id].global_position.y,view.mags[id].global_position.z]
        report.frame_states.append({"frame":i,"time":float(i)/fps,"reload_t":view.reload_t,"motion_clock":view.motion_clock,"motion_strength":view.motion_strength,"phase":view.last_phase,"amount":view.amount,"rules":view.rules.snapshot(),"mag_world":mags,"support_goal_error_m":view.support_goal_error,"contact_error":view.contact_error.duplicate()})
    report.solver_failures=view.solver_failures;report.request_failures=view.request_failures;report.events=view.event_log;report.reparent=view.reparent_log;report.rules_history=view.rules.history
    var file=FileAccess.open(directory+"/capture.json",FileAccess.WRITE);file.store_string(JSON.stringify(report))
    print("FPS_RELOAD_CAPTURE_DONE frames=",total," solver_failures=",view.solver_failures.size()," request_failures=",view.request_failures.size())
    get_tree().quit(0 if view.solver_failures.is_empty() and view.request_failures.is_empty() else 1)
