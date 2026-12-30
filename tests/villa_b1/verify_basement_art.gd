extends Node3D
const Encounter=preload("res://scripts/world/villa_basement_encounter.gd")
var checks:=0
var failed:=0
func check(value: bool, label: String) -> void:
    checks+=1
    if not value:failed+=1
    print("  OK   " if value else "[FAIL] ",label)
func _ready() -> void:_run.call_deferred()
func _run() -> void:
    var session:=Encounter.new()
    add_child(session)
    var result: Dictionary=await session.build()
    check(result.ok,"actual CQB scene includes stage2 dressing")
    if not result.ok:get_tree().quit(1);return
    var sample: Dictionary=session.sample
    var props: Array=[]
    for row in sample.b1_spec.geometry:
        if String(row.id).begins_with("B1Blockout_"):props.append(row)
    props.append_array(session.spec.props)
    for row in props:
        var root: Node3D=sample.b1_visual.get_node("Art_"+row.id)
        var body: StaticBody3D=sample.nav_region.get_node(row.id+"_Collision")
        var collider: CollisionShape3D=body.get_child(0)
        var size:=Vector3(row.size[0],row.size[1],row.size[2])
        check(collider.shape.size.is_equal_approx(size),"original physical furniture size retained: "+row.id)
        var within:=true
        for child in root.get_children():
            if not child is MeshInstance3D:continue
            var box: AABB=child.mesh.get_aabb()
            for i in 8:
                var point: Vector3=child.transform*box.get_endpoint(i)
                if absf(point.x)>size.x*.5+.001 or absf(point.y)>size.y*.5+.001 or absf(point.z)>size.z*.5+.001:
                    within=false
                    print("[ART-ENVELOPE] ",row.id," ",child.name," at=",point," size=",size)
        check(within,"all visible parts fit existing collision envelope: "+row.id)
        check(not sample.b1_visual.get_node("b1__"+row.id).visible,"coarse box hidden, not stacked over authored furniture: "+row.id)
    var lights:=0
    for light in sample.lights:
        if String(light.name).begins_with("B1Light_"):
            lights+=1
            check(light.shadow_enabled and light.get_meta("base_shadow"),"authored room light retains wall occlusion: "+light.name)
            var q:=PhysicsRayQueryParameters3D.create(light.position,light.position+Vector3.UP*.6,1)
            var support:=get_world_3d().direct_space_state.intersect_ray(q)
            check(not support.is_empty() and String(support.collider.get_meta("source_id","")).begins_with("B1Ceiling"),"visible ceiling fixture mounts below real B1 ceiling: "+light.name)
    check(lights==7,"reuse exactly seven B1 practical sources, no extra unbudgeted lights")
    check(props.size()==11,"all eleven furniture envelopes receive visible construction")
    check(sample.b1_dressing.collision_envelopes_unchanged,"stage metadata declares conservative collision contract")
    check(FileAccess.get_sha256("res://data/levels/villa_basement_m1.json")==session.spec.base_sha256,"B1 base hash remains pinned, no dependency bypass")
    var detail: Node3D=sample.b1_visual.get_node("B1VisibleStage2")
    var frames:=0
    for row in sample.b1_spec.doors:
        var frame: Node3D=detail.get_node("Frame_"+String(row.portal).replace(".","_"))
        frames+=1
        check(frame.position.is_equal_approx(Vector3(row.hinge[0],row.hinge[1],row.hinge[2])),"frame uses real door hinge: "+row.portal)
        check(is_equal_approx(frame.rotation.y,deg_to_rad(row.yaw_degrees)),"frame uses real door rotation: "+row.portal)
        var clear:=true
        for mesh in frame.get_children():
            var bounds: AABB=mesh.mesh.get_aabb()
            var box_min: Vector3=mesh.transform*bounds.position
            var box_max: Vector3=mesh.transform*bounds.end
            # Trims may touch exterior wall faces but never occupy the actual aperture.
            if box_max.x>0 and box_min.x<float(row.width) and box_min.y<float(row.panel_height)+float(row.panel_gap) and box_max.y>0:clear=false
        check(clear,"door trim leaves full original leaf aperture clear: "+row.portal)
    check(frames==8,"all eight authored doors receive complete joinery")
    for id in ["plaster","lower","tile","wood","edge","fabric"]:
        check(sample.b1_art_materials[id].albedo_texture!=null,"authored surface texture available: "+id)
    for row in session.spec.props:
        var root: Node3D=sample.b1_visual.get_node("Art_"+row.id)
        var shared:=true
        for child in root.get_children():
            if child is MeshInstance3D and child.material_override not in sample.b1_art_materials.values():shared=false
        check(shared,"CQB-only furniture shares same textured room palette: "+row.id)
    for id in ["LoungeBoard","UtilityBoard","StoreBoard","ArrivalBoard","HallBoard","EntryPlate"]:
        var panel: Node3D=detail.get_node(id)
        var mesh: MeshInstance3D=panel.get_node("Frame")
        var bounds: Vector3=mesh.mesh.size*.5
        var backed:=true
        for corner in [Vector3(-bounds.x,-bounds.y,0),Vector3(bounds.x,-bounds.y,0),Vector3(-bounds.x,bounds.y,0),Vector3(bounds.x,bounds.y,0)]:
            var at: Vector3=panel.to_global(corner)
            var normal: Vector3=panel.global_basis.z
            var q:=PhysicsRayQueryParameters3D.create(at+normal*.05,at-normal*.18,1)
            var hit:=get_world_3d().direct_space_state.intersect_ray(q)
            if hit.is_empty() or not String(hit.collider.get_meta("source_id","")).begins_with("B1Wall"):backed=false
        check(backed,"all four board corners mount on real wall, never door aperture: "+id)
    var drain: MeshInstance3D=detail.get_node("LightwellDrain")
    var drain_supported:=true
    for corner in [Vector3(-.26,0,-.12),Vector3(.26,0,-.12),Vector3(-.26,0,.12),Vector3(.26,0,.12)]:
        var at: Vector3=drain.to_global(corner)
        var q:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.06,at-Vector3.UP*.10,1)
        var hit:=get_world_3d().direct_space_state.intersect_ray(q)
        if hit.is_empty() or String(hit.collider.get_meta("source_id",""))!="B1LightwellFloor":drain_supported=false
    check(drain_supported,"flush outdoor drain has real floor support at all four corners")
    var new_bodies:=detail.find_children("*","CollisionObject3D",true,false)
    check(new_bodies.is_empty(),"surface trim/detail adds no solid navigation obstruction or cover")
    check(detail.has_node("LightwellDrain") and detail.has_node("EntryPlate"),"outdoor entry receives flush supported drain and identity plate")
    print("[B1-ART] checks=%d failed=%d" % [checks,failed])
    session.free()
    AudioManager.stop_all()
    await get_tree().process_frame
    get_tree().quit(failed)
