extends Node3D
## Isolated asset preview. Not the production FPS player or its animation.
var optic: Node3D
var camera: Camera3D
var label: Label
var variant := 0
var eye_offset := false
const MODELS := ["sq01_frameless", "sq02_thinframe"]
func _ready() -> void:
    var env := WorldEnvironment.new()
    env.environment = Environment.new()
    env.environment.background_mode = Environment.BG_COLOR
    env.environment.background_color = Color(0.19, 0.23, 0.25)
    env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color = Color(0.65, 0.70, 0.73)
    env.environment.ambient_light_energy = 0.7
    add_child(env)
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-35,-30,0)
    light.light_energy = 2.0
    add_child(light)
    camera = Camera3D.new()
    camera.fov = 75.0
    camera.near = 0.005
    camera.far = 10.0
    add_child(camera)
    camera.make_current()
    label = Label.new()
    label.position = Vector2(26,24)
    label.add_theme_font_size_override("font_size", 22)
    var canvas := CanvasLayer.new()
    canvas.add_child(label)
    add_child(canvas)
    switch_model(0)
    if not OS.get_environment("OPTIC_CAPTURE_DIR").is_empty(): call_deferred("capture")
func switch_model(index: int) -> void:
    if optic != null:
        remove_child(optic)
        optic.queue_free()
    variant = index
    optic = load("res://assets/models/optics/square_reflex_v1/%s.tscn" % MODELS[index]).instantiate()
    add_child(optic)
    optic.camera = camera
    setup_eye(0.127,0.0)
func setup_eye(distance: float, offset: float) -> void:
    camera.position = Vector3(offset,0.028,-0.00856+distance)
    camera.rotation = Vector3.ZERO
    optic.update_optic()
    label.text = "%s / SQUARE OPEN REFLEX\nIsolated asset / FOV 75 / eye distance %.0f mm\n1 / 2: variant    F1: eye offset    No firing or player integration" % [MODELS[variant].to_upper(), distance*1000.0]
func _unhandled_key_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode == KEY_1: switch_model(0)
        elif event.keycode == KEY_2: switch_model(1)
        elif event.keycode == KEY_F1:
            eye_offset = not eye_offset
            setup_eye(0.127,0.040 if eye_offset else 0.0)
func capture() -> void:
    var directory := OS.get_environment("OPTIC_CAPTURE_DIR")
    DirAccess.make_dir_recursive_absolute(directory)
    var records: Array[Dictionary] = []
    for index in range(2):
        switch_model(index)
        for state in ["near", "far", "offset"]:
            var distance: float = 0.254 if state == "far" else 0.127
            var offset: float = 0.040 if state == "offset" else 0.0
            setup_eye(distance,offset)
            await get_tree().process_frame
            await RenderingServer.frame_post_draw
            var image := get_viewport().get_texture().get_image()
            var path := directory.path_join(MODELS[index]+"_"+state+".png")
            image.save_png(path)
            var red_pixels := 0
            var centroid := Vector2.ZERO
            var half: Vector2 = optic.aperture_half_size
            var center: Vector3 = optic.lens_center
            var a := camera.unproject_position(optic.to_global(center+Vector3(-half.x,half.y,0)))
            var b := camera.unproject_position(optic.to_global(center+Vector3(half.x,-half.y,0)))
            var roi := Rect2(a.min(b),(a-b).abs()).grow(1.0)
            # Audit the complete projected glass aperture. The physical red emitter
            # filter on the deck is NOT the optical dot and is outside this region.
            for y in range(maxi(0,int(roi.position.y)), mini(image.get_height(),int(ceil(roi.end.y)))):
                for x in range(maxi(0,int(roi.position.x)), mini(image.get_width(),int(ceil(roi.end.x)))):
                    var color := image.get_pixel(x,y)
                    if color.r > 0.65 and color.r > color.g*2.0 and color.r > color.b*2.0:
                        red_pixels += 1
                        centroid += Vector2(x+0.5,y+0.5)
            var hit: Dictionary = optic.optical_hit(camera.global_position)
            var error_px := 0.0
            if red_pixels>0:
                centroid /= float(red_pixels)
                error_px = centroid.distance_to(camera.unproject_position(hit.point))
            var passed: bool = red_pixels>0 and error_px<=1.0 if state!="offset" else red_pixels==0
            records.append({"model":MODELS[index],"state":state,"eye_distance_m":hit.distance_m,"cpu_visible":hit.visible,"red_pixels_in_lens":red_pixels,"centroid_error_px":error_px,"aperture_roi_xywh":[roi.position.x,roi.position.y,roi.size.x,roi.size.y],"passed":passed,"png":path.get_file()})
    var file := FileAccess.open(directory.path_join("render-report.json"),FileAccess.WRITE)
    file.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"scope":"six actual isolated Godot rendered states, not player ADS integration", "records":records},"  "))
    var failures := 0
    for record in records:
        if not record.passed: failures += 1
    print("OPTIC_RENDER_DONE ",JSON.stringify({"failed":failures,"states":records.size()}))
    get_tree().quit(0 if failures==0 else 1)
