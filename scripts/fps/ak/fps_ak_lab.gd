extends Node3D
const View=preload("res://scripts/fps/ak/fps_ak_view.gd")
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
    capture_mode=not OS.get_environment("CQB_FPS_CAPTURE_DIR").is_empty()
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
    var footer_bg=ColorRect.new();footer_bg.position=Vector2(0,632);footer_bg.size=Vector2(1280,88);footer_bg.color=Color(.025,.045,.055,.90);footer_bg.mouse_filter=Control.MOUSE_FILTER_IGNORE;hud.add_child(footer_bg)
    var title=Label.new();title.position=Vector2(28,20);title.text="AK / RED DOT — FIRST PERSON";title.add_theme_font_size_override("font_size",24);hud.add_child(title)
    state_label=Label.new();state_label.position=Vector2(28,57);state_label.add_theme_font_size_override("font_size",18);hud.add_child(state_label)
    var footer=Label.new();footer.position=Vector2(28,646);footer.text="RMB: ADS   |   Mouse: look   |   Tab: cursor   |   F1: eye-box test\nStage 01 isolated lab — no firing, reload or production player integration";footer.add_theme_font_size_override("font_size",17);hud.add_child(footer)
    get_viewport().size_changed.connect(func(): vp.size=Vector2i(get_viewport().get_visible_rect().size))
    if capture_mode:call_deferred("capture")
    else:Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
func _unhandled_input(event: InputEvent) -> void:
    if capture_mode:return
    if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT:held_ads=event.pressed
    if event is InputEventKey and event.pressed and event.keycode==KEY_TAB:Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if Input.mouse_mode==Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
    if event is InputEventMouseMotion and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
        yaw-=event.relative.x*.002;pitch=clampf(pitch-event.relative.y*.002,-1.1,1.1)
func _process(delta: float) -> void:
    if capture_mode:return
    camera.rotation=Vector3(pitch,yaw,0);view.wants_ads=held_ads;view.advance(delta)
    sync_camera(Vector3(.035 if Input.is_key_pressed(KEY_F1) else 0,0,0))
    state_label.text=("ADS" if view.amount>.99 else "READY / RAISING")+"   |   authored keyframes + contact IK"
func sync_camera(eye_offset: Vector3) -> void:
    vm_camera.global_transform=camera.global_transform
    vm_camera.global_position+=camera.global_basis*eye_offset
    vm_camera.fov=camera.fov
    view.update_optic()
func capture() -> void:
    var directory=OS.get_environment("CQB_FPS_CAPTURE_DIR");DirAccess.make_dir_recursive_absolute(directory)
    await get_tree().process_frame
    var report={"fps":30,"frames":240,"scope":"continuous actual Godot render, isolated first-person ADS only","frame_states":[]}
    for i in range(240):
        var t=float(i)/30.0
        var amount=0.0
        if t>=.8 and t<1.2:amount=(t-.8)/.4
        elif t>=1.2 and t<3.6:amount=1
        elif t>=3.6 and t<4.0:amount=1-(t-3.6)/.4
        elif t>=4.8 and t<5.2:amount=(t-4.8)/.4
        elif t>=5.2:amount=1
        var offset=Vector3.ZERO
        if t>=2.5 and t<3.0:offset.x=.035*smoothstep(2.5,3.0,t)
        elif t>=3.0 and t<3.3:offset.x=.035
        elif t>=3.3 and t<3.6:offset.x=.035*(1-smoothstep(3.3,3.6,t))
        if t>=5.8 and t<6.3:offset.y=.035*smoothstep(5.8,6.3,t)
        elif t>=6.3 and t<6.6:offset.y=.035
        elif t>=6.6 and t<6.9:offset.y=.035*(1-smoothstep(6.6,6.9,t))
        view.sample(amount);sync_camera(offset)
        var note="HIP / ready"
        if amount>0 and amount<1:note="RAISE / LOWER"
        elif amount==1:note="ADS / aligned" if offset.length()<.001 else "EYE-BOX / dot clips with optic aperture"
        state_label.text="%s   |   t=%.2fs   |   isolated stage 01"%[note,t]
        await RenderingServer.frame_post_draw
        var image=get_viewport().get_texture().get_image();var error=image.save_png(directory+"/frame-%04d.png"%i)
        if error!=OK:push_error("frame save failed");get_tree().quit(1);return
        var hit=view.optical_hit(vm_camera.global_position)
        report.frame_states.append({"frame":i,"time":t,"amount":amount,"eye_offset":[offset.x,offset.y,offset.z],"dot_expected":hit.visible,"contact_error":view.contact_error.duplicate()})
    report.solver_failures=view.solver_failures
    var file=FileAccess.open(directory+"/capture.json",FileAccess.WRITE);file.store_string(JSON.stringify(report))
    print("FPS_CAPTURE_DONE frames=240 solver_failures=",view.solver_failures.size())
    get_tree().quit(0 if view.solver_failures.is_empty() else 1)
