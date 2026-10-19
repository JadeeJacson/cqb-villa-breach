extends Node3D
## Normal Balanced full-scene evidence. Images never automatically pass a ledger row.
## Each saved frame is flushed to JSONL so sandbox interruption loses no metadata.
const Builder=preload("res://scripts/world/villa_exterior_builder.gd")
var decoded := {}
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
    for source_path in ["scripts/world/villa_furniture_kit.gd","scripts/world/villa_upper_builder.gd","scripts/world/villa_basement_dressing.gd","scripts/world/villa_exterior_builder.gd","scripts/world/villa_stair_finish.gd","scripts/world/villa_platform_finish.gd","scripts/world/villa_visual_quality.gd","scripts/world/villa_door_hardware_finish.gd","scripts/world/villa_portal_visual_finish.gd","scripts/world/villa_site_context.gd","scripts/world/villa_luminaire_finish.gd"]:
        fingerprints[source_path]=FileAccess.get_sha256("res://"+source_path)
    var s: Dictionary=Builder.create(self)
    if not s.ok:
        push_error(str(s))
        get_tree().quit(1)
        return
    _decode(s.visual)
    for id in s.doors:_decode(s.doors[id])
    var camera:=Camera3D.new()
    camera.near=.05
    camera.fov=75
    add_child(camera)
    camera.current=true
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
    var journal:=FileAccess.open(output+"/capture-index.jsonl",FileAccess.READ_WRITE if FileAccess.file_exists(output+"/capture-index.jsonl") else FileAccess.WRITE)
    if journal==null:push_error("Cannot create evidence journal");get_tree().quit(1);return
    journal.seek_end()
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
        # Camera-only candidate selection. Never relabel this as Player clearance.
        for candidate in row.get("candidates",[row.position]):
            var q:=PhysicsShapeQueryParameters3D.new()
            var shape:=SphereShape3D.new()
            shape.radius=.08
            q.shape=shape
            q.collision_mask=1
            q.transform=Transform3D(Basis.IDENTITY,Vector3(candidate[0],candidate[1],candidate[2]))
            if get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():
                row.position=candidate
                break
        camera.fov=float(row.get("fov",75))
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
        for light in s.lights:
            light.visible=String(light.name)!=String(row.get("disabled_light",""))
            if String(light.name) in ["LivingPendant","LivingFloorLamp"]:light.light_size=float(row.get("source_radius",0))
        camera.force_update_transform()
        RenderingServer.force_draw(false,0.0)
        var image:=get_viewport().get_texture().get_image()
        var error:=image.save_png(output+"/"+id+".png")
        RenderingServer.set_render_loop_enabled(false)
        failed=failed or error!=OK or not hits.is_empty()
        var evidence: Dictionary=row.duplicate(true)
        evidence.merge({"capture_tool_sha256":FileAccess.get_sha256(get_script().resource_path),"source_sha256":fingerprints,"declared_commit":OS.get_environment("ROUND1_COMMIT"),"save_error":error,"size":[image.get_width(),image.get_height()],"fov":camera.fov,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"ambient":s.environment.ambient_light_energy,"inspection_torch":false,"full_scene":true,"ssao":s.environment.ssao_enabled,"glow":s.environment.glow_enabled,"shadow_atlas":get_viewport().positional_shadow_atlas_size,"camera_radius_m":.08,"camera_overlaps":hit_names},true)
        evidence["png_sha256"]=FileAccess.get_sha256(output+"/"+id+".png")
        evidence["evidence_scope"]="normal-light visual; camera-only clearance, NOT Player/AI acceptance"
        journal.store_line(JSON.stringify(evidence))
        journal.flush()
        manifest.append(evidence)
        print("[ROUND1-DETAIL] ",JSON.stringify(evidence))
    journal.close()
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
