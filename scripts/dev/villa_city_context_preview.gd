extends Node3D
## Component-only preview: not a replacement for the formal villa or its mission.
const City=preload("res://scripts/world/villa_city_context.gd")
var camera: Camera3D
var context: Dictionary
var yaw:=PI
var pitch:=0.0
var view_index:=0
var daylight:=false
var formal:=false
var world: WorldEnvironment
var sun: DirectionalLight3D
var views: Array=[
    [Vector3(-2,1.62,9.4),Vector3(-2,4,70),"entry-standing"],
    [Vector3(-2,.98,9.4),Vector3(-2,4,70),"entry-crouching"],
    [Vector3(-2,1.62,9.4),Vector3(-50,3,24),"entry-left"],
    [Vector3(-2,1.62,9.4),Vector3(50,3,24),"entry-right"],
    [Vector3(-2,1.62,9.4),Vector3(-2,1.8,6),"entry-reverse"],
    [Vector3(-2,5.02,6.6),Vector3(15,12,160),"upper-view"]]
func _ready() -> void:
    formal=OS.get_environment("VILLA_CONTEXT_FORMAL")=="1"
    if formal:
        var built: Dictionary=load("res://scripts/world/villa_exterior_builder.gd").create(self)
        if not built.ok:
            push_error("formal_villa_failed: "+str(built.error))
            get_tree().quit(1)
            return
        context=built.site_context.city
    elif OS.get_environment("VILLA_CONTEXT_SITE")=="1":
        var site:=preload("res://scripts/world/villa_site_context.gd").apply({"root":self})
        context=site.city if site.get("ok",false) else site
    else:
        context=City.apply(self)
    if not context.ok:
        push_error(str(context.error))
        get_tree().quit(1)
        return
    # This support pad is a marked fixture at the original apron, not new street.
    if not formal:
        City._visual_box(self,"OriginalApronFixture",Vector3(-2,-.12,9.15),Vector3(4,.24,2.3),City._simple(Color("a3a39b")))
    if not formal:
        world=WorldEnvironment.new()
        world.environment=Environment.new()
        world.environment.background_mode=Environment.BG_COLOR
        world.environment.background_color=Color("101b2d")
        world.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
        world.environment.ambient_light_color=Color(.42,.52,.70)
        world.environment.ambient_light_energy=.32
        add_child(world)
        sun=DirectionalLight3D.new()
        sun.rotation_degrees=Vector3(-32,-35,0)
        sun.light_color=Color(.5,.62,.84)
        sun.light_energy=.24
        add_child(sun)
    camera=Camera3D.new()
    camera.fov=75
    camera.far=1500
    camera.current=true
    add_child(camera)
    _view(0)
    var output:=OS.get_environment("VILLA_CONTEXT_CAPTURE")
    if not output.is_empty():
        DirAccess.make_dir_recursive_absolute(output)
        for day in ([false] if formal else [false,true]):
            _day(day)
            for i in views.size():
                var selected:=OS.get_environment("VILLA_CONTEXT_VIEWS")
                if not selected.is_empty() and not str(i) in selected.split(","):continue
                _view(i)
                var settle:=maxi(1,int(OS.get_environment("VILLA_CONTEXT_SETTLE"))) if not OS.get_environment("VILLA_CONTEXT_SETTLE").is_empty() else 4
                for frame in settle: await get_tree().process_frame
                await RenderingServer.frame_post_draw
                var path:=output+"/"+str(views[i][2])+ ("-day.png" if day else "-night.png")
                var image:=get_viewport().get_texture().get_image()
                var err:=image.save_png(path)
                if err!=OK:
                    push_error("capture_failed:"+path)
                    get_tree().quit(1)
                    return
                print("[CITY CAPTURE] "+path.get_file())
        get_tree().quit()
    else:
        var label:=Label.new()
        label.text="外景预览（无 AI / 任务；FORMAL=1 使用正式别墅与原灯光）  1–6 机位 / N 昼夜 / WASD 移动 / 鼠标右键转头 / Esc 退出"
        label.position=Vector2(14,14)
        add_child(label)
func _view(i: int) -> void:
    view_index=i
    camera.position=views[i][0]
    camera.look_at(views[i][1])
    yaw=camera.rotation.y
    pitch=camera.rotation.x
func _day(value: bool) -> void:
    if formal:return
    daylight=value
    world.environment.background_color=Color("92acbc") if value else Color("101b2d")
    world.environment.ambient_light_color=Color("b5c0c7") if value else Color(.42,.52,.70)
    world.environment.ambient_light_energy=.65 if value else .32
    sun.light_color=Color("fff1da") if value else Color(.5,.62,.84)
    sun.light_energy=1.0 if value else .24
    for m in context.materials.values():m.set_shader_parameter("night_amount",0.0 if value else 1.0)
    for light in context.lights:light.visible=not value
func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode>=KEY_1 and event.keycode<=KEY_6:_view(event.keycode-KEY_1)
        if event.keycode==KEY_N:_day(not daylight)
        if event.keycode==KEY_ESCAPE:get_tree().quit()
    if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
        yaw-=event.relative.x*.003
        pitch=clampf(pitch-event.relative.y*.003,-1.3,1.3)
        camera.rotation=Vector3(pitch,yaw,0)
func _process(delta: float) -> void:
    if camera==null:return
    var direction:=Vector3.ZERO
    if Input.is_physical_key_pressed(KEY_W):direction-=camera.basis.z
    if Input.is_physical_key_pressed(KEY_S):direction+=camera.basis.z
    if Input.is_physical_key_pressed(KEY_A):direction-=camera.basis.x
    if Input.is_physical_key_pressed(KEY_D):direction+=camera.basis.x
    camera.position+=direction*delta*4
