extends SceneTree
## Standalone, immutable-view art acceptance. No game scene is loaded.
const GALLERIES:={
    "body":"res://scripts/lab/dressed_character/gallery.gd",
    "hands":"res://scripts/lab/cloth_hand/gallery.gd",
    "collectible":"res://scripts/lab/enamel_collectible/gallery.gd"
}
const EXPECTED:={
    "body":{"near":[47214,9],"far":[38315,9]},
    "hands":{"fine":[10620,2],"cloth":[10620,2]},
    "collectible":{"high":[7520,6],"low":[1160,6]}
}

func _initialize() -> void:
    call_deferred("run")

func fail(message:String, code:int=2) -> void:
    printerr("CHARACTER_ART_ACCEPTANCE_FAILED: "+message)
    quit(code)

func save_report(path:String, report:Dictionary) -> bool:
    var stream:=FileAccess.open(path,FileAccess.WRITE)
    if stream==null: return false
    stream.store_string(JSON.stringify(report,"  ")+"\n")
    stream.close()
    return true

func run() -> void:
    var args:=OS.get_cmdline_user_args()
    if args.size()!=8:
        fail("expected mode, group, quality, output, width, height, warmup_seconds, sample_seconds")
        return
    var mode:=args[0]
    var group:=args[1]
    var quality:=args[2]
    var output:=args[3]
    var size:=Vector2i(args[4].to_int(),args[5].to_int())
    var warmup:=args[6].to_float()
    var sample:=args[7].to_float()
    if mode not in ["smoke","capture","timing"] or group not in EXPECTED or quality not in EXPECTED[group] or size.x<320 or size.y<240 or warmup<1 or sample<1:
        fail("invalid input")
        return
    var version:=Engine.get_version_info()
    if version.hash!="ed1daf0bf001b61586d9930840f2f1394092c079":
        fail("expected Godot 4.7.2 official")
        return
    var display:=DisplayServer.get_name()
    var renderer:=RenderingServer.get_current_rendering_method()
    var adapter:=RenderingServer.get_video_adapter_name()
    var adapter_type:=RenderingServer.get_video_adapter_type()
    var lower_adapter:=adapter.to_lower()
    var hardware:=display!="headless" and renderer=="forward_plus" and RenderingServer.get_rendering_device()!=null and adapter_type in [RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU,RenderingDevice.DEVICE_TYPE_DISCRETE_GPU] and not adapter.is_empty()
    for invalid in ["llvmpipe","lavapipe","swiftshader","basic render","software","virtual"]:
        if invalid in lower_adapter: hardware=false
    var report:Dictionary={
        "schema":"character-art-acceptance-v1","mode":mode,"group":group,"quality":quality,
        "version":version.string,"version_hash":version.hash,"display":display,
        "renderer":renderer,"adapter":adapter,"vendor":RenderingServer.get_video_adapter_vendor(),
        "adapter_type":adapter_type,"api":RenderingServer.get_video_adapter_api_version(),
        "hardware_candidate":hardware,"rows":[],
        "gpu_viewport_ms":null,"wall_frame_ms":null,"screenshot":null
    }
    if mode!="smoke" and not hardware:
        report.status="unmeasured_no_verified_forward_plus_hardware"
        save_report(output,report)
        fail("native Forward+ GPU unavailable; no rendering or performance data",3)
        return
    Engine.max_fps=0
    if mode!="smoke":
        DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
        root.size=size
    var gallery_script=load(GALLERIES[group])
    if gallery_script==null:
        fail("gallery missing")
        return
    var gallery=gallery_script.new()
    root.add_child(gallery)
    var subject:Node3D
    var pose_metadata:Dictionary={}
    match group:
        "body":
            if not gallery.select_budget("near_art" if quality=="near" else "conservative_far") or not gallery.select_motion("Idle") or not gallery.select_view("full"):
                fail("body art load failed")
                return
            gallery.player.seek(.8,true)
            gallery.player.pause()
            subject=gallery.model
            pose_metadata={"clip":gallery.player.assigned_animation,"phase_s":gallery.player.current_animation_position,"budget":gallery.budget_mode,"view":gallery.view}
        "hands":
            if not gallery.select_profile(quality) or not gallery.select_clip("OpenHandsLift") or not gallery.toggle_costume():
                fail("hand art load failed")
                return
            gallery.player.seek(.8,true)
            gallery.player.pause()
            subject=gallery.model
            pose_metadata={"clip":gallery.player.assigned_animation,"phase_s":gallery.player.current_animation_position,"profile":gallery.profile,"graphite":gallery.graphite}
        "collectible":
            if not gallery.select_profile(quality) or not gallery.select_view("hands"):
                fail("collectible art load failed")
                return
            gallery.set_time(3)
            subject=gallery.model
            pose_metadata={"clip":gallery.hand_player.assigned_animation,"phase_s":gallery.hand_player.current_animation_position,"art_time_s":gallery.playhead,"art_rotation_degrees":gallery.mount.rotation_degrees.y,"view":gallery.view}
    if subject==null:
        fail("subject missing")
        return
    gallery.caption.hide()
    var triangle_count:=0
    var mesh_groups:=0
    for mesh:MeshInstance3D in subject.find_children("*","MeshInstance3D",true,false):
        mesh_groups+=1
        for i in mesh.mesh.get_surface_count():
            var arrays:=mesh.mesh.surface_get_arrays(i)
            var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
            var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
            triangle_count+=int((indices.size() if not indices.is_empty() else vertices.size())/3.0)
    if [triangle_count,mesh_groups]!=EXPECTED[group][quality]:
        fail("art profile mismatch: %s/%s"%[triangle_count,mesh_groups])
        return
    var camera:=root.get_camera_3d()
    report.merge({"triangles":triangle_count,"mesh_groups":mesh_groups,"camera_transform":str(camera.global_transform),"camera_size":camera.size,"camera_fov":camera.fov,"camera_projection":camera.projection,"pose":pose_metadata,"resolution":[size.x,size.y],"requested_warmup_s":warmup,"requested_sample_s":sample})
    if mode=="smoke":
        report.status="load_only_no_native_metrics"
        if not save_report(output,report):
            fail("cannot save report")
            return
        print("CHARACTER_ART_ACCEPTANCE_SMOKE ",quality," ",triangle_count," triangles; no native metrics")
        quit()
        return
    # Wall samples and GPU query happen only in timing processes. PNG never
    # shares a sampling interval, and no fixed-FPS/movie capture is permitted.
    var viewport:=root.get_viewport_rid()
    if mode=="timing": RenderingServer.viewport_set_measure_render_time(viewport,true)
    var warmup_start:=Time.get_ticks_usec()
    while (Time.get_ticks_usec()-warmup_start)/1000000.0 < warmup:
        await RenderingServer.frame_post_draw
    var actual:=root.get_visible_rect().size
    if Vector2i(actual)!=size or root.scaling_3d_scale!=1.0 or DisplayServer.window_get_vsync_mode()!=DisplayServer.VSYNC_DISABLED or Engine.max_fps!=0:
        fail("unexpected resolution, render scale, VSync, or FPS cap")
        return
    report.merge({"viewport_scale":root.scaling_3d_scale,"vsync":DisplayServer.window_get_vsync_mode(),"max_fps":Engine.max_fps})
    if mode=="capture":
        await RenderingServer.frame_post_draw
        var image:=root.get_texture().get_image()
        if image==null or image.is_empty() or image.get_size()!=size:
            fail("invalid screenshot")
            return
        var png:=output.get_basename()+".png"
        if image.save_png(png)!=OK:
            fail("PNG write failed")
            return
        report.screenshot=png.get_file()
    else:
        var start:=Time.get_ticks_usec()
        var previous:=start
        while (previous-start)/1000000.0 < sample:
            await RenderingServer.frame_post_draw
            var now:=Time.get_ticks_usec()
            var gpu:=RenderingServer.viewport_get_measured_render_time_gpu(viewport)
            var cpu:=RenderingServer.viewport_get_measured_render_time_cpu(viewport)
            var calls:=RenderingServer.viewport_get_render_info(viewport,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
            var primitives:=RenderingServer.viewport_get_render_info(viewport,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
            report.rows.append([(now-previous)/1000.0,gpu if is_finite(gpu) and gpu>0 else null,cpu if is_finite(cpu) and cpu>0 else null,calls,primitives])
            previous=now
        RenderingServer.viewport_set_measure_render_time(viewport,false)
        report.elapsed_s=(previous-start)/1000000.0
        report.columns=["wall_ms","viewport_gpu_ms","viewport_render_cpu_ms","visible_draw_calls","visible_primitives"]
        report.godot_memory_estimates_bytes={
            "video_mem":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),
            "texture_mem":Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),
            "buffer_mem":Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)
        }
    report.status="native_capture" if mode=="capture" else "native_timing"
    if not save_report(output,report):
        fail("cannot save report")
        return
    print("CHARACTER_ART_ACCEPTANCE_NATIVE ",mode," ",quality)
    quit()
