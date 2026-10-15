extends Node3D
const Adapter = preload("res://scripts/characters/ak_integration/ak_character_adapter.gd")
var rig: Node3D
var camera: Camera3D
var label: Label
var paused := false
var orbit := -0.45
var elevation := 1.55
var distance := 3.4
var focus := Vector3(0,1.18,-0.12)

func _ready() -> void:
    var environment := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color(0.12,0.16,0.20)
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color(0.72,0.80,0.90)
    env.ambient_light_energy=0.70
    env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
    environment.environment=env
    add_child(environment)
    var key:=DirectionalLight3D.new()
    key.rotation_degrees=Vector3(-45,-35,0)
    key.light_energy=2.0
    key.shadow_enabled=true
    add_child(key)
    var fill:=DirectionalLight3D.new()
    fill.rotation_degrees=Vector3(-15,140,0)
    fill.light_energy=0.7
    add_child(fill)
    var floor:=MeshInstance3D.new()
    var plane:=PlaneMesh.new()
    plane.size=Vector2(8,8)
    floor.mesh=plane
    var material:=StandardMaterial3D.new()
    material.albedo_color=Color(0.24,0.29,0.33)
    material.roughness=0.85
    floor.material_override=material
    floor.position.y=-0.002
    add_child(floor)
    rig=Adapter.new()
    add_child(rig)
    camera=Camera3D.new()
    camera.current=true
    camera.fov=38
    add_child(camera)
    _camera_pose()
    var canvas:=CanvasLayer.new()
    add_child(canvas)
    label=Label.new()
    label.position=Vector2(24,18)
    label.add_theme_font_size_override("font_size",20)
    canvas.add_child(label)
    var help:=Label.new()
    help.position=Vector2(24,628)
    help.add_theme_font_size_override("font_size",16)
    help.text="A raise/lower AK | R reload | C cancel before detach | Space pause | Backspace reset trial\nDrag orbit | Wheel zoom | 1 full | 2 hands | 3 side | 4 rear\nIsolated action/contact prototype — not production ammo / ADS / Windows FPS"
    canvas.add_child(help)
    if not OS.get_environment("CQB_AK_CAPTURE_DIR").is_empty():
        await _capture()

func _process(_delta:float)->void:
    if rig==null:return
    label.text="CHARACTER V2 × AK / CONTACT + ROCK-IN RELOAD\n%s  t=%.2f | loaded %d / spare %d / retained %d\n%s"%[rig.mode,rig.action_time,rig.loaded_rounds,rig.spare_rounds,rig.stowed_rounds,rig.failure]

func _camera_pose()->void:
    camera.position=focus+Vector3(sin(orbit)*distance,elevation-focus.y,-cos(orbit)*distance)
    camera.look_at(focus)

func _unhandled_input(event:InputEvent)->void:
    if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
        orbit-=event.relative.x*0.006
        elevation=clampf(elevation+event.relative.y*0.006,0.3,3.2)
        _camera_pose()
    if event is InputEventMouseButton and event.pressed:
        if event.button_index==MOUSE_BUTTON_WHEEL_UP:distance=maxf(0.65,distance*0.90)
        if event.button_index==MOUSE_BUTTON_WHEEL_DOWN:distance=minf(5.0,distance/0.90)
        _camera_pose()
    if event is InputEventKey and event.pressed and not event.echo:
        match event.physical_keycode:
            KEY_A:rig.set_aim(rig.aim_target<0.5)
            KEY_R:rig.begin_reload()
            KEY_C:rig.cancel_reload()
            KEY_BACKSPACE:
                rig.free()
                rig=Adapter.new()
                add_child(rig)
            KEY_SPACE:
                paused=not paused
                rig.automatic=not paused
            KEY_1:
                focus=Vector3(0,1.18,-0.12)
                orbit=-0.45;distance=3.4;elevation=1.55;_camera_pose()
            KEY_2:
                focus=Vector3(0.02,1.39,-0.42)
                orbit=-0.60;distance=1.35;elevation=1.60;_camera_pose()
            KEY_3:orbit=-PI/2.0;_camera_pose()
            KEY_4:orbit=PI;_camera_pose()

func _capture()->void:
    rig.automatic=false
    var folder:=OS.get_environment("CQB_AK_CAPTURE_DIR")
    DirAccess.make_dir_recursive_absolute(folder)
    await get_tree().process_frame
    await RenderingServer.frame_post_draw
    get_viewport().get_texture().get_image().save_png(folder.path_join("00-low-ready.png"))
    rig.set_aim(true)
    rig.advance_action(1.0)
    focus=Vector3(0.02,1.39,-0.42);orbit=-0.60;distance=1.4;elevation=1.65;_camera_pose()
    await get_tree().process_frame
    await RenderingServer.frame_post_draw
    get_viewport().get_texture().get_image().save_png(folder.path_join("01-shouldered.png"))
    orbit=-PI/2.0;_camera_pose()
    await get_tree().process_frame
    await RenderingServer.frame_post_draw
    get_viewport().get_texture().get_image().save_png(folder.path_join("02-shouldered-side.png"))
    orbit=-0.60;_camera_pose()
    rig.begin_reload()
    for time in [0.55,1.0,1.20,2.10,2.55,3.40,3.55,3.85,4.15,5.10]:
        rig.advance_action((time-rig.action_time)/Adapter.PLAYBACK_RATE)
        await get_tree().process_frame
        await RenderingServer.frame_post_draw
        get_viewport().get_texture().get_image().save_png(folder.path_join("reload-%.2f.png"%time))
    print("AK_CAPTURE_DONE failures=",rig.solver_failures.size())
    get_tree().quit(0 if rig.failure.is_empty() and rig.solver_failures.is_empty() else 1)
