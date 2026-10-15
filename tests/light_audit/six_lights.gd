extends Node3D
## Real published architecture and runtime lights. Witness is a diagnostic instrument only.
const Builder = preload("res://scripts/world/villa_service_builder.gd")
const Policy = preload("res://scripts/world/villa_light_policy.gd")
var camera: Camera3D
var output := "user://six-light-audit"
var checks := 0
var failures := 0
func check(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failures += 1
        push_error("[LIGHT-AUDIT] " + label)
func _ready() -> void:
    run.call_deferred()
func run() -> void:
    var args := OS.get_cmdline_user_args()
    if args.size() == 2 and args[0] == "--output-dir":
        output = args[1]
    elif not args.is_empty():
        check(false, "invalid options")
        get_tree().quit(2)
        return
    DirAccess.make_dir_recursive_absolute(output)
    var sample: Dictionary = Builder.create(self)
    check(sample.ok, "published furnished service fixture builds")
    if not sample.ok:
        get_tree().quit(2)
        return
    # Hide the furnished scene only for this isolation fixture; preserve its verified imports.
    sample.root.visible = false
    get_viewport().use_occlusion_culling = false
    var env: Environment = sample.environment
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color(.01,.01,.01)
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(.6,.65,.7)
    env.ambient_light_energy = .025
    env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
    camera = Camera3D.new()
    camera.fov = 60
    camera.near = .03
    add_child(camera)
    camera.make_current()
    # Receiver placement stays behind intact opaque geometry, not within doors/windows.
    var cases := [
        {"light":"LivingFloorLamp", "wall":"CeilingLiving", "axis":1,
         "receiver":Vector3(-6.35,3.95,.15), "camera":Vector3(-6.35,3.52,.15), "front":Vector3(-6.35,2.9,.15)},
        {"light":"EntrySconce", "wall":"EntryWest", "axis":0,
         "receiver":Vector3(-5.15,2.25,6.55), "camera":Vector3(-4.35,2.25,6.55), "front":Vector3(-2.9,2.25,6.55)},
        {"light":"GallerySconce", "wall":"GallerySouth", "axis":2,
         "receiver":Vector3(2.75,2.5,9.15), "camera":Vector3(2.75,2.5,8.35), "front":Vector3(2.75,2.5,6.7)},
        {"light":"StairSconceA", "wall":"StairEast", "axis":0,
         "receiver":Vector3(10.15,2.05,2.6), "camera":Vector3(9.35,2.05,2.6), "front":Vector3(7.9,2.05,2.6)},
        {"light":"StairSconceB", "wall":"StairEast", "axis":0,
         "receiver":Vector3(10.15,4.1,-.1), "camera":Vector3(9.35,4.1,-.1), "front":Vector3(7.9,4.1,-.1)},
        {"light":"GardenLow", "wall":"LivingWestB", "axis":0,
         "receiver":Vector3(-7.75,.72,3.7), "camera":Vector3(-7.86,.72,3.7), "front":Vector3(-9.5,.72,3.7)}
    ]
    var records: Array = []
    for item in cases:
        var target: OmniLight3D
        for node in sample.lights:
            if String(node.name) == item.light:
                target = node
        check(target != null, item.light + " actual runtime light exists")
        if target == null:
            continue
        var source: MeshInstance3D = sample.visual.find_child("shell__" + item.wall, true, false)
        check(source != null, item.wall + " real published mesh exists")
        if source == null:
            continue
        var actual_bounds: AABB = source.global_transform * source.mesh.get_aabb()
        var spec_row: Dictionary = {}
        for row in sample.definition.data.geometry:
            if row.id == item.wall:
                spec_row = row
        check(not spec_row.is_empty(), item.wall + " authored geometry exists")
        if spec_row.is_empty():
            continue
        var expected_size := Vector3(spec_row.size[0],spec_row.size[1],spec_row.size[2])
        var expected_center := Vector3(spec_row.center[0],spec_row.center[1],spec_row.center[2])
        check(actual_bounds.position.distance_to(expected_center - expected_size * .5) < .002 and actual_bounds.size.distance_to(expected_size) < .002,
            item.wall + " imported metre-scale world bounds match spec")
        var wall := source.duplicate() as MeshInstance3D
        add_child(wall)
        wall.global_transform = source.global_transform
        wall.visible = true
        wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
        target.reparent(self, true)
        var before := [target.global_position,target.light_color,target.light_energy,target.omni_range,target.omni_attenuation,target.get_meta("base_shadow")]
        check(not bool(before[5]),item.light + " originally unshadowed")
        var receiver := MeshInstance3D.new()
        var box := BoxMesh.new()
        var axis: int = item.axis
        box.size = Vector3(.02,.9,1.2) if axis == 0 else (Vector3(1.2,.02,1.2) if axis == 1 else Vector3(1.2,.9,.02))
        if item.light == "GardenLow":
            box.size.z = .4
        var neutral := StandardMaterial3D.new()
        neutral.albedo_color = Color(.6,.6,.6)
        neutral.roughness = 1
        box.material = neutral
        receiver.mesh = box
        receiver.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        add_child(receiver)
        receiver.global_position = item.receiver
        # The light-to-receiver center segment must cross the intact real wall's AABB.
        check(actual_bounds.intersects_segment(target.global_position,item.receiver) != null,item.light + " center witness ray crosses audited opaque wall")
        for corner in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,-1),Vector2(1,1)]:
            var offset := Vector3(0,corner.x*box.size.y*.5,corner.y*box.size.z*.5) if axis == 0 else (Vector3(corner.x*box.size.x*.5,0,corner.y*box.size.z*.5) if axis == 1 else Vector3(corner.x*box.size.x*.5,corner.y*box.size.y*.5,0))
            check(actual_bounds.intersects_segment(target.global_position,item.receiver+offset) != null,item.light + " receiver corner ray crosses opaque wall")
        var single: Array[OmniLight3D] = [target]
        for mode in ["off","baseline_balanced","baseline_low","policy_balanced","policy_low","removed_wall","front_policy"]:
            var front: bool = mode == "front_policy"
            receiver.visible = not front
            wall.visible = mode != "removed_wall"
            target.visible = mode != "off"
            var low: bool = mode.ends_with("low")
            var report: Dictionary = Policy.apply_quality(env,single,low)
            if mode.begins_with("baseline"):
                # Explicit pre-fix authored/no-shadow negative control, not current policy.
                target.shadow_enabled = bool(target.get_meta("base_shadow"))
            elif mode in ["removed_wall","front_policy","policy_balanced","policy_low"]:
                check(target.shadow_enabled and report.guarded_wall_lights == [item.light],item.light + " actual policy guard, no manual shadow override")
            if mode == "off":
                target.shadow_enabled = false
            camera.global_position = item.front if front else item.camera
            var aim: Vector3 = actual_bounds.get_center() if front else item.receiver
            var up := Vector3.FORWARD if axis == 1 else Vector3.UP
            camera.look_at(aim,up)
            var transform := camera.global_transform
            for settle in 8:
                await RenderingServer.frame_post_draw
            check(camera.global_transform.is_equal_approx(transform) and is_equal_approx(camera.fov,60) and get_viewport().get_camera_3d() == camera,item.light + " " + mode + " fixed active QA camera")
            check([target.global_position,target.light_color,target.light_energy,target.omni_range,target.omni_attenuation,target.get_meta("base_shadow")] == before,item.light + " " + mode + " authored parameters unchanged")
            var image := get_viewport().get_texture().get_image()
            var id: String = item.light + "_" + mode
            var code := image.save_png(output.path_join(id+".png"))
            check(code == OK and image.get_size() == Vector2i(640,360),id + " native frame saved")
            records.append({"id":id,"light":item.light,"wall":item.wall,"mode":mode,"shadow":target.shadow_enabled,
                "current_policy":report,"authored":str(before),"receiver":str(item.receiver),"receiver_size":str(box.size),"camera":str(camera.global_transform),"fov":camera.fov,"wall_aabb":str(actual_bounds),"save_error":code})
            print("[LIGHT-AUDIT-SHOT] ",id)
        target.visible = false
        wall.free()
        receiver.free()
    check(records.size() == 42,"all six lights and seven states captured")
    var f := FileAccess.open(output.path_join("captures.json"),FileAccess.WRITE)
    f.store_string(JSON.stringify({"source_commit":"b3bad42ffa1480a11453abc94441e41101f7c62a","scope":"six real runtime lights and published opaque wall meshes; explicit diagnostic receivers; isolated direct light, not full-floor/game/hardware acceptance","policy_sha256":FileAccess.get_sha256("res://scripts/world/villa_light_policy.gd"),"engine":Engine.get_version_info(),"adapter":RenderingServer.get_video_adapter_name(),"shots":records,"checks":checks,"failed":failures},"  ")+"\n")
    f.close()
    print("[LIGHT-AUDIT] checks=",checks," failed=",failures)
    AudioManager.stop_all()
    await get_tree().process_frame
    get_tree().quit(0 if failures == 0 else 1)
