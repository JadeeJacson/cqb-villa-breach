extends "res://tests/character_gameplay/stair_hop_visual.gd"
var camera:Camera3D
var caption:Label
func _ready()->void:
    var environment:=WorldEnvironment.new();var config:=Environment.new()
    config.background_mode=Environment.BG_COLOR;config.background_color=Color("131a23")
    config.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;config.ambient_light_color=Color.WHITE;config.ambient_light_energy=.45
    environment.environment=config;add_child(environment)
    var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-45,-35,0);light.light_energy=.8;light.shadow_enabled=true;add_child(light)
    camera=Camera3D.new();camera.current=true;camera.fov=48.0;add_child(camera)
    var ui:=CanvasLayer.new();add_child(ui);caption=Label.new();caption.position=Vector2(20,16);caption.add_theme_font_size_override("font_size",18);ui.add_child(caption)
    super._ready()
func setup_view(role:int)->void:
    var z:=float(role)*6.0
    camera.position=Vector3(4.1,2.8,z-4.4);camera.look_at(Vector3(.75,.85,z),Vector3.UP)
    caption.text="R3 / ACTUAL STAIR RECOVERY — "+("ENEMY" if role==0 else "BUDDY")+"\nReal motor / takeoff → flight → landing\nPresentation does not write position or velocity"
func box(at:Vector3,size:Vector3)->StaticBody3D:
    var body:=super.box(at,size)
    # Keep both guard rails physically present; transparent on the camera side.
    var mesh:=MeshInstance3D.new();var shape:=BoxMesh.new();shape.size=size;mesh.mesh=shape
    var mat:=StandardMaterial3D.new();mat.albedo_color=Color("526778") if size.x>10.0 else Color("a1b1c2");mat.roughness=.9;mesh.material_override=mat
    if size.y<1.0 or size.x>10.0:body.add_child(mesh)
    else:mesh.free()
    return body

func finish()->void:
    # --disable-render-loop needs explicit render drains after queued actor frees.
    for child in get_children():
        if child!=camera and not child is CanvasLayer:child.queue_free()
    for frame in 4:
        await get_tree().process_frame
        RenderingServer.force_draw(false)
    AudioManager.request_quit(failed)
