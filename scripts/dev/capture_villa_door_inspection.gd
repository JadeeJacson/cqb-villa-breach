extends Node3D
## Full-scene diagnostic photography. Not a production Player/AI acceptance test.
const Builder=preload("res://scripts/world/villa_exterior_builder.gd")
var decoded := {}
var planning:=false
func _candidate_ok(pos: Vector3,target: Vector3,row: Dictionary) -> bool:
    var space:=get_world_3d().direct_space_state
    var floor_y:=float(row.floor_y)
    var floor_hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(pos.x,floor_y+.15,pos.z),Vector3(pos.x,floor_y-.2,pos.z),1))
    if floor_hit.is_empty() or floor_hit.normal.y<.9 or absf(floor_hit.position.y-floor_y)>.06:return false
    var q:=PhysicsShapeQueryParameters3D.new()
    var capsule:=CapsuleShape3D.new()
    capsule.radius=.34
    capsule.height=1.1 if String(row.view).contains("crouch") else 1.8
    q.shape=capsule
    q.transform=Transform3D(Basis.IDENTITY,Vector3(pos.x,floor_y+capsule.height*.5+.025,pos.z))
    q.collision_mask=1|4
    if not space.intersect_shape(q,1).is_empty():return false
    var ray:=space.intersect_ray(PhysicsRayQueryParameters3D.create(pos,target,1))
    if not ray.is_empty() and ray.position.distance_to(target)>.6:return false
    if row.has("portal_id") and not String(row.view).contains("close"):
        var top:=target;top.y=floor_y+2.08
        var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(pos,top,1))
        if not hit.is_empty() and hit.position.distance_to(top)>.18:return false
    return true
func _decode(node: Node) -> void:
    if node is MeshInstance3D and node.mesh!=null:
        var materials: Array=[node.material_override]
        for i in node.mesh.get_surface_count(): materials.append(node.get_active_material(i))
        for mat in materials:
            if not mat is StandardMaterial3D:continue
            for key in ["albedo_texture","normal_texture","roughness_texture","metallic_texture"]:
                var tex: Texture2D=mat.get(key)
                if tex==null:continue
                if decoded.has(tex):mat.set(key,decoded[tex]);continue
                var img:=tex.get_image()
                if img!=null and img.is_compressed() and img.decompress()==OK:
                    var raw:=ImageTexture.create_from_image(img)
                    decoded[tex]=raw
                    mat.set(key,raw)
    for child in node.get_children():_decode(child)
func _ready() -> void:
    RenderingServer.set_render_loop_enabled(false)
    _run.call_deferred()
func _run() -> void:
    planning=OS.get_environment("ROUND1_PLAN_ONLY")=="1"
    var config_path:=OS.get_environment("ROUND1_DETAIL_CONFIG")
    if config_path.is_empty():config_path="res://data/qa/villa_round1_detail_views.json"
    var config=JSON.parse_string(FileAccess.get_file_as_string(config_path))
    if not config is Array or config.is_empty():
        push_error("Nonempty detail view configuration required")
        get_tree().quit(1)
        return
    # Fail before scene construction for malformed rows, duplicate IDs or stale selectors.
    var selected:=OS.get_environment("ROUND1_ART_VIEWS").split(",",false)
    var ids: Array=[]
    for row in config:
        if not row is Dictionary or not row.has_all(["id","region","view","position","target"]):
            push_error("Invalid detail view row")
            get_tree().quit(1)
            return
        var valid: bool=row.id is String and row.region is String and row.view is String
        if valid:valid=not row.id.is_empty() and row.id.is_valid_filename() and row.id not in ids
        for key in ["position","target"]:
            if not row[key] is Array or row[key].size()!=3:
                valid=false
                break
            for value in row[key]:
                if not (value is float or value is int) or not is_finite(float(value)):valid=false
        if valid:valid=row.position!=row.target
        if not valid:
            push_error("Invalid/duplicate detail view: "+str(row.id))
            get_tree().quit(1)
            return
        ids.append(row.id)
    for id in selected:
        if id not in ids:
            push_error("Unknown selected detail view: "+id)
            get_tree().quit(1)
            return
    var fingerprints: Dictionary={}
    for source_path in ["scripts/world/villa_furniture_kit.gd","scripts/world/villa_upper_builder.gd","scripts/world/villa_basement_dressing.gd","scripts/world/villa_exterior_builder.gd","scripts/world/villa_stair_finish.gd","scripts/world/villa_platform_finish.gd","scripts/world/villa_visual_quality.gd","scripts/world/villa_door_hardware_finish.gd","scripts/world/villa_portal_visual_finish.gd"]:
        fingerprints[source_path]=FileAccess.get_sha256("res://"+source_path)
    var s: Dictionary=Builder.create(self)
    if not s.ok:
        push_error(str(s))
        get_tree().quit(1)
        return
    if not planning:
        _decode(s.visual)
        for id in s.doors:_decode(s.doors[id])
    var camera:=Camera3D.new()
    camera.near=.05
    camera.fov=75
    add_child(camera)
    camera.current=true
    var inspection:=OmniLight3D.new()
    inspection.name="ExplicitGeometryInspectionLight"
    inspection.light_energy=2.0
    inspection.omni_range=4.0
    inspection.shadow_enabled=false
    camera.add_child(inspection)
    get_window().size=Vector2i(960,540)
    # Use the actual production scene-owned atlas; do not substitute photographer settings.
    # Retain the actual Balanced production SSAO/glow and normal ambient.
    var output:=OS.get_environment("ROUND1_ART_OUTPUT")
    if output.is_empty():output="/data/qa-round1-resumed/detail"
    var directory_error:=DirAccess.make_dir_recursive_absolute(output)
    if directory_error!=OK:
        push_error("Cannot create capture output: "+str(directory_error))
        get_tree().quit(1)
        return
    var manifest: Array=[]
    var failed:=false
    for frame in 3:await get_tree().physics_frame
    for row in config:
        if not row is Dictionary or not row.has_all(["id","region","view","position","target"]):
            push_error("Invalid detail view row")
            get_tree().quit(1)
            return
        var id: String=row.id
        if not selected.is_empty() and id not in selected:continue
        for did in s.doors:
            var closed: Door=s.doors[did]
            closed.restore_to(closed.global_position,0,1)
        if row.get("door_open",false):
            var door: Door=s.doors[String(row.portal_id)]
            var start:=Vector3(row.position[0],row.position[1],row.position[2])
            door.swing_open(start)
            door.restore_to(door.global_position,Door.FULL_ANGLE,door._dir)
        for tick in 2:await get_tree().physics_frame
        var aim:=Vector3(row.target[0],row.target[1],row.target[2])
        var chosen: Array=[]
        for candidate in row.get("candidates",[row.position]):
            var v:=Vector3(candidate[0],candidate[1],candidate[2])
            if _candidate_ok(v,aim,row):chosen=candidate;break
        if chosen.is_empty():
            failed=true
            manifest.append({"id":id,"check_id":row.get("check_id",""),"capture_blocked":"no supported capsule-clear camera with target ray"})
            print("[AUDIT-BLOCKED] ",id)
            continue
        row=row.duplicate(true)
        row.position=chosen
        row.erase("candidates")
        camera.fov=float(row.get("fov",90))
        if planning:
            manifest.append(row)
            continue
        var pos:=Vector3(row.position[0],row.position[1],row.position[2])
        var target:=Vector3(row.target[0],row.target[1],row.target[2])
        camera.position=pos
        camera.look_at(target)
        # Camera-only clearance probe; explicitly NOT a capsule route or visual-ray proof.
        var probe:=PhysicsShapeQueryParameters3D.new()
        var sphere:=SphereShape3D.new()
        sphere.radius=.08
        probe.shape=sphere
        probe.transform=Transform3D(Basis.IDENTITY,pos)
        probe.collision_mask=1
        var hits:=get_world_3d().direct_space_state.intersect_shape(probe,8)
        var hit_names: Array=[]
        for hit in hits:hit_names.append(String(hit.collider.name))
        RenderingServer.set_render_loop_enabled(true)
        for frame in 2:
            await get_tree().process_frame
            await RenderingServer.frame_post_draw
        var image:=get_viewport().get_texture().get_image()
        var error:=image.save_png(output+"/"+id+".png")
        RenderingServer.set_render_loop_enabled(false)
        failed=failed or error!=OK or not hits.is_empty()
        var evidence: Dictionary=row.duplicate(true)
        evidence.merge({"capture_tool_sha256":FileAccess.get_sha256(get_script().resource_path),"source_sha256":fingerprints,"declared_commit":OS.get_environment("ROUND1_COMMIT"),"save_error":error,"size":[image.get_width(),image.get_height()],"fov":camera.fov,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"ambient":s.environment.ambient_light_energy,"inspection_torch":true,"inspection_light_energy":2.0,"inspection_light_shadows":false,"full_scene":true,"ssao":s.environment.ssao_enabled,"glow":s.environment.glow_enabled,"shadow_atlas":get_viewport().positional_shadow_atlas_size,"soft_shadow_filter":ProjectSettings.get_setting("rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality"),"preflight_floor_supported":true,"preflight_capsule_clear":true,"preflight_target_static_ray":true,"camera_radius_m":.08,"camera_overlaps":hit_names},true)
        manifest.append(evidence)
        print("[ROUND1-DETAIL] ",JSON.stringify(evidence))
    var file:=FileAccess.open(output+"/capture-index.json",FileAccess.WRITE)
    if file==null:
        push_error("Cannot write capture manifest")
        get_tree().quit(1)
        return
    file.store_string(JSON.stringify(manifest,"  "))
    file.close()
    s.root.free()
    Effects.level_root=null
    AudioManager.stop_all()
    await get_tree().process_frame
    print("[ROUND1-DETAIL-DONE] captured=%d failed=%s" % [manifest.size(),str(failed)])
    get_tree().quit(1 if failed else 0)
