extends Node3D
## Studio inspection only. Does not claim villa lighting or production AI integration.
const HoldActor=preload("res://scripts/characters/hold/hold_study.gd")
const BaselineActor=preload("res://scripts/characters/wardrobe/character_wardrobe_study.gd")
var actor:Node3D
var camera:Camera3D
var status:Label
var paused:=false
var baseline:=false
func _ready() -> void:
    call_deferred("start")
func start() -> void:
    var environment:=WorldEnvironment.new()
    environment.environment=Environment.new()
    environment.environment.background_mode=Environment.BG_COLOR
    environment.environment.background_color=Color(.075,.085,.105)
    environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    environment.environment.ambient_light_color=Color(.75,.8,.9)
    environment.environment.ambient_light_energy=.45
    add_child(environment)
    for item:Array in [[Vector3(-35,145,0),Color(1,.94,.85),1.6],[Vector3(-20,-45,0),Color(.72,.82,1),.65]]:
        var light:=DirectionalLight3D.new()
        light.rotation_degrees=item[0];light.light_color=item[1];light.light_energy=item[2]
        light.shadow_enabled=true;add_child(light)
    var floor_mesh:=MeshInstance3D.new()
    var plane:=PlaneMesh.new();plane.size=Vector2(12,12);floor_mesh.mesh=plane
    var material:=StandardMaterial3D.new();material.albedo_color=Color(.13,.15,.18);material.roughness=1
    floor_mesh.material_override=material;add_child(floor_mesh)
    baseline=OS.get_environment("M3_HOLD_BASELINE")=="1"
    actor=BaselineActor.new() if baseline else HoldActor.new();add_child(actor)
    if not actor.load_failure.is_empty():get_tree().quit(1);return
    camera=Camera3D.new();camera.current=true;add_child(camera)
    camera.fov=34;camera.position=Vector3(.95,1.55,-2.6)
    var target:=Vector3(0,1.25,0)
    match OS.get_environment("M3_HOLD_VIEW"):
        "right":camera.position=Vector3(-2,1.5,-.65)
        "front":camera.position=Vector3(.15,1.5,-2.5)
        "back":camera.position=Vector3(-1.8,1.5,1.7)
        "full":camera.position=Vector3(-2.2,1.25,-3.4);target=Vector3(0,.95,0)
        "crouch":camera.position=Vector3(-1.6,1.1,-2.5);target=Vector3(0,.85,0)
    camera.look_at(target)
    var canvas:=CanvasLayer.new();add_child(canvas)
    status=Label.new();status.position=Vector2(20,16);status.add_theme_font_size_override("font_size",17)
    canvas.add_child(status)
    var clip:=OS.get_environment("M3_HOLD_CLIP")
    if clip.is_empty():clip="aim_idle"
    if not actor.play_study_clip(clip,0.0):get_tree().quit(2);return
    actor.animation_player.advance(.25);actor.animation_player.pause()
    if OS.get_environment("M3_HOLD_TRANSITION")=="1" and not baseline:
        actor.play_study_clip("ready_idle",0.0)
        if not actor.request_armed_state("aim_idle",.32):get_tree().quit(3);return
        actor.animation_player.advance(.16);actor.animation_player.pause()
    update_label()
    for i in 12:await get_tree().process_frame
    var output:=OS.get_environment("M3_HOLD_CAPTURE")
    if not output.is_empty():
        await RenderingServer.frame_post_draw
        var result:=get_viewport().get_texture().get_image().save_png(output)
        print("HOLD_CAPTURE_DONE baseline=",baseline," result=",result)
        get_tree().quit(0 if result==OK else 4);return
    actor.play_study_clip("ready_idle",0.0)
    if OS.get_environment("M3_HOLD_SMOKE")=="1":
        for code in [KEY_2,KEY_3,KEY_7,KEY_4,KEY_1,KEY_5,KEY_6,KEY_1,KEY_A,KEY_D,KEY_SPACE,KEY_SPACE]:
            var event:=InputEventKey.new();event.pressed=true;event.keycode=code
            _unhandled_input(event)
            for i in 28:await get_tree().process_frame
        if actor.load_failure.is_empty() and actor.current_clip=="ready_idle" and not actor.transitioning:
            update_label()
            var path:=OS.get_environment("M3_HOLD_UI_CAPTURE")
            if not path.is_empty():
                await RenderingServer.frame_post_draw
                if get_viewport().get_texture().get_image().save_png(path)!=OK:get_tree().quit(5);return
            print("HOLD_INTERACTIVE_DONE actions=12 failures=0");get_tree().quit(0)
        else:print("HOLD_INTERACTIVE_DONE actions=12 failures=1");get_tree().quit(6)
func update_label() -> void:
    status.text=("BASELINE" if baseline else "M3 HOLD STUDY")+" | studio lighting / software renderer / not production AI\n"
    status.text+="1 Ready  2 Aim  3 Crouch  4 Crouch walk  7 Crouch aim\n5 Kneel (cut)  6 Cuffed (cut)  A/D Rotate  Space Pause  Esc Exit\n"
    status.text+="State: "+actor.current_clip
func _unhandled_input(event:InputEvent) -> void:
    if actor==null or not event is InputEventKey or not event.pressed or event.echo:return
    var clips:Dictionary={KEY_1:"ready_idle",KEY_2:"aim_idle",KEY_3:"crouch_ready",KEY_4:"crouch_walk",KEY_5:"kneel_hands_up",KEY_6:"cuffed_idle",KEY_7:"crouch_aim"}
    if clips.has(event.keycode):
        var clip:String=clips[event.keycode]
        var blend:=.32 if not baseline and actor.current_clip in HoldActor.ARMED and clip in HoldActor.ARMED else 0.0
        if not actor.play_study_clip(clip,blend):push_error("Rejected requested studio state: "+clip)
    elif event.keycode==KEY_A:actor.rotate_y(deg_to_rad(15))
    elif event.keycode==KEY_D:actor.rotate_y(deg_to_rad(-15))
    elif event.keycode==KEY_SPACE:
        paused=not paused
        if paused:actor.animation_player.pause()
        else:actor.animation_player.play()
    elif event.keycode==KEY_ESCAPE:get_tree().quit()
    update_label()