extends SceneTree
const Asset = preload("res://scripts/weapons/labs/cs01_candidate_asset.gd")
const OUT := "res://docs/qa/weapon-cs01-2026-10-23/"
var gun: Node3D
var camera: Camera3D
var title: Label
func _initialize() -> void:
    call_deferred("run")
func run() -> void:
    var stage := Node3D.new()
    root.add_child(stage)
    var env := WorldEnvironment.new()
    var e := Environment.new()
    e.background_mode = Environment.BG_COLOR
    e.background_color = Color(0.16,0.19,0.23)
    e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    e.ambient_light_color = Color(0.82,0.88,1.0)
    e.ambient_light_energy = 0.7
    e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.environment = e
    stage.add_child(env)
    var key := DirectionalLight3D.new()
    key.rotation_degrees = Vector3(-45,-25,-15)
    key.light_energy = 2.4
    key.shadow_enabled = true
    stage.add_child(key)
    for row in [[Vector3(0.5,0.6,0.6),Color(0.7,0.82,1.0),1.8],[Vector3(-0.5,0.3,-0.4),Color(1,0.88,0.72),2.4]]:
        var fill := OmniLight3D.new()
        fill.position = row[0]
        fill.light_color = row[1]
        fill.light_energy = row[2]
        fill.omni_range = 3
        stage.add_child(fill)
    camera = Camera3D.new()
    camera.near = 0.005
    camera.far = 30
    stage.add_child(camera)
    camera.current = true
    var result := Asset.instantiate_checked("cs01")
    if result.root == null:
        push_error(str(result.failures))
        quit(1)
        return
    gun = result.root
    stage.add_child(gun)
    var canvas := CanvasLayer.new()
    root.add_child(canvas)
    title = Label.new()
    title.position = Vector2(36,28)
    title.add_theme_font_size_override("font_size",26)
    canvas.add_child(title)
    var footer_bg := ColorRect.new()
    footer_bg.position = Vector2(0,728)
    footer_bg.size = Vector2(1280,72)
    footer_bg.color = Color(0.135,0.16,0.195)
    canvas.add_child(footer_bg)
    var foot := Label.new()
    foot.position = Vector2(36,748)
    foot.text = "GODOT 4.7.2  /  IMPORTED glTF MODULES  /  ISOLATED ART LAB — NO HANDS OR GAMEPLAY ACCEPTANCE"
    foot.add_theme_font_size_override("font_size",14)
    foot.modulate = Color(0.72,0.77,0.84)
    canvas.add_child(foot)
    for shot in ["right", "left", "three_quarter", "top", "first_person", "ads_iron", "ads_shared", "magazine_out"]:
        await capture(shot)
    gun.free()
    quit()
func capture(shot: String) -> void:
    Asset.set_optic(gun,"none")
    var mag := Asset.find_named(gun,"WPN_Magazine")
    var saved := mag.transform
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.size = 0.53
    var target := Vector3(0,-0.01,-0.025)
    var up := Vector3.UP
    match shot:
        "right": camera.position = Vector3(1.2,0.04,-0.025)
        "left": camera.position = Vector3(-1.2,0.04,-0.025)
        "three_quarter": camera.position = Vector3(0.85,0.5,0.85)
        "top":
            camera.position = Vector3(0,1.1,-0.025)
            up = Vector3(1,0,0)
        "first_person":
            camera.projection = Camera3D.PROJECTION_PERSPECTIVE
            camera.fov = 75
            camera.position = Vector3(-0.13,0.19,0.26)
            target = camera.position + Vector3(0,0,-1)
        "ads_iron":
            camera.projection = Camera3D.PROJECTION_PERSPECTIVE
            camera.fov = 75
            camera.position = Vector3(0,0.132,0.226)
            target = camera.position + Vector3(0,0,-1)
        "ads_shared":
            Asset.set_optic(gun,"sq01_frameless")
            await process_frame
            var aperture := Asset.find_named(gun,"OPTIC_Aperture")
            camera.projection = Camera3D.PROJECTION_PERSPECTIVE
            camera.fov = 75
            camera.position = aperture.global_position + Vector3(0,0,0.25)
            target = camera.position + Vector3(0,0,-1)
        "magazine_out":
            camera.size = 0.80
            camera.position = Vector3(0.95,0.25,0.75)
            target = Vector3(0,-0.13,-0.025)
            mag.position.y -= 0.265
    camera.look_at(target,up)
    title.text = "CS–01  /  " + shot.replace("_"," ").to_upper()
    for i in range(5): await process_frame
    await RenderingServer.frame_post_draw
    var image := root.get_texture().get_image()
    var err := image.save_png(OUT+shot+".png")
    print("CAPTURE ",shot," ",err," ",image.get_size())
    mag.transform = saved
