extends "res://tests/villa_b1/verify_basement_production.gd"
## Targeted west furniture regression: production Player only, no tactical claims.
const West=preload("res://scripts/world/villa_west_builder.gd")
func _finish() -> void:
    AudioManager.stop_all()
    await get_tree().process_frame
    print("[WEST-FURNITURE] walks=%d checks=%d failed=%d" % [executed.size(),checks,failures])
    get_tree().quit(failures)
func _run() -> void:
    var sample: Dictionary=West.create(self)
    _ok(sample.ok,"actual M1+B1+west furniture builder imports")
    if not sample.ok:print(sample);_finish();return
    var bad: Dictionary=sample.west_spec.duplicate(true)
    bad.base_sha256["data/levels/villa_basement_m1.json"]="drift"
    _ok(not West.error(bad).is_empty(),"changed basement dependency rejected")
    for frame in 3:await get_tree().physics_frame
    var space:=get_world_3d().direct_space_state
    var furn_ids: Array=[]
    for row in sample.west_spec.props:
        furn_ids.append(row.id)
        var body: StaticBody3D=sample.nav_region.get_node(row.id+"_Collision")
        var shape: CollisionShape3D=body.get_child(0)
        _ok(shape.shape.size.is_equal_approx(Definition.vec3(row.size)) and body.collision_layer==1,"actual measured world collision: "+row.id)
        var bounds:=true
        var prop: Node3D=sample.west_visual.get_node("Art_"+row.id)
        for child in prop.get_children():
            if not child is MeshInstance3D:continue
            var box: AABB=child.mesh.get_aabb()
            for i in 8:
                var p: Vector3=child.transform*box.get_endpoint(i)
                var half:=Definition.vec3(row.size)*.5
                if absf(p.x)>half.x+.001 or absf(p.y)>half.y+.001 or absf(p.z)>half.z+.001:bounds=false;print("[WEST-ENVELOPE] ",row.id," ",child.name," ",p)
        _ok(bounds,"visible furniture remains within authored envelope: "+row.id)
        var supported:=true
        var half:=Definition.vec3(row.size)*.5
        for corner in [Vector3(-half.x,0,-half.z),Vector3(half.x,0,-half.z),Vector3(-half.x,0,half.z),Vector3(half.x,0,half.z)]:
            var at: Vector3=Vector3(body.position.x,.08,body.position.z)+corner
            var q:=PhysicsRayQueryParameters3D.create(at,at-Vector3.UP*.25,1)
            q.exclude=[body.get_rid()]  # Verify floor, not an edge hit on this same enclosing furniture.
            var hit:=space.intersect_ray(q)
            if hit.is_empty() or hit.normal.y<.7:supported=false
        _ok(supported,"four furniture corners have actual floor, never stair void: "+row.id)
        _ok(not sample.west_visual.get_node("b1__"+row.id).visible,"coarse occupied box replaced visually: "+row.id)
    for i in sample.west_spec.props.size():
        var a: Dictionary=sample.west_spec.props[i]
        var a_box:=AABB(Definition.vec3(a.center)-Definition.vec3(a.size)*.5,Definition.vec3(a.size))
        for j in range(i+1,sample.west_spec.props.size()):
            var b: Dictionary=sample.west_spec.props[j]
            var b_box:=AABB(Definition.vec3(b.center)-Definition.vec3(b.size)*.5,Definition.vec3(b.size))
            _ok(not a_box.intersects(b_box),"furniture solids never overlap: "+a.id+" / "+b.id)
    for row in sample.west_spec.props:
        var corners_inside:=true
        for x in [-.5,.5]:
            for z in [-.5,.5]:
                var p:=Definition.vec3(row.center)+Vector3(row.size[0]*x,0,row.size[2]*z)
                p.y=.1
                if sample.definition.locate(p).get("room_id","")!=row.room:corners_inside=false
        _ok(corners_inside,"full occupied footprint stays inside declared room: "+row.id)
    for id in sample.west_spec.door_portals:
        var door: Door=sample.doors[id]
        var leaf: CollisionShape3D=door._body.get_child(0)
        var clear:=true
        for side in [-1.0,1.0]:
            for step in 21:
                var q:=PhysicsShapeQueryParameters3D.new()
                q.shape=leaf.shape
                q.transform=door.global_transform*Transform3D(Basis(Vector3.UP,deg_to_rad(step*5)*side),Vector3.ZERO)*leaf.transform
                q.collision_mask=1
                for hit in space.intersect_shape(q,32):
                    if String(hit.collider.get_meta("source_id","")) in furn_ids:clear=false;print("[WEST-SWEEP] ",id," angle=",step*5*side," ",hit.collider.name)
        _ok(clear,"both door swing arcs0..100deg clear of all real furniture: "+id)
    for id in sample.doors:
        var p: Dictionary=sample.definition.portals[id]
        sample.doors[id].swing_open(sample.root.to_global(Definition.vec3(p.start)))
    for frame in 30:await get_tree().physics_frame
    for id in sample.west_spec.door_portals:
        var door: Door=sample.doors[id]
        var source: StaticBody3D=sample.nav_region.get_node("WestNavOpenLeaf_"+String(id).replace(".","_"))
        var leaf: CollisionShape3D=door._body.get_child(0)
        _ok(source.collision_layer==128 and source.collision_mask==0,"nav-only leaf not actor/ray collision: "+id)
        _ok(source.global_transform.is_equal_approx(leaf.global_transform),"canonical nav leaf matches production start-side full-open leaf: "+id)
    for id in ["StudyNotice","HallDirection","StorageIdentity"]:
        var panel: Node3D=sample.west_visual.get_node(id)
        var backed:=true
        var size: Vector3=panel.get_child(0).mesh.size
        for x in [-.5,.5]:
            for y in [-.5,.5]:
                var at: Vector3=panel.to_global(Vector3(size.x*x,size.y*y,0))
                var n: Vector3=panel.global_basis.z
                var q:=PhysicsRayQueryParameters3D.create(at+n*.04,at-n*.16,1)
                var hit:=space.intersect_ray(q)
                if hit.is_empty() or hit.normal.dot(n)<.9:backed=false
        _ok(backed,"all panel corners on real wall, not doorway: "+id)
    for id in sample.west_spec.door_portals:
        var frame: Node3D=sample.west_visual.get_node("Frame_"+String(id).replace(".","_"))
        var width: float=sample.doors[id]._width
        var clear:=true
        for mesh in frame.get_children():
            var box: AABB=mesh.mesh.get_aabb()
            var low: Vector3=mesh.transform*box.position
            var high: Vector3=mesh.transform*box.end
            if high.x>0 and low.x<width and low.y<2.2 and high.y>0:clear=false
        _ok(clear,"door frame preserves full original aperture: "+id)
    var practicals:=0
    for light in sample.lights:
        if String(light.name) not in ["M1Fill_west_hall","M1Fill_west_study","M1Fill_west_storage"]:continue
        practicals+=1
        _ok(light.shadow_enabled and light.get_meta("base_shadow"),"west practical preserves real wall shadow: "+light.name)
        var q:=PhysicsRayQueryParameters3D.create(light.position,light.position+Vector3.UP*.3,1)
        var hit:=space.intersect_ray(q)
        _ok(not hit.is_empty() and "Ceiling_west" in String(hit.collider.get_meta("source_id","")),"west fixture has real ceiling backing: "+light.name)
    _ok(practicals==3,"reuse exactly3 west lights, not additive light spam")
    var nav: Dictionary=await West.bake(sample.root)
    _ok(nav.ready,"furnished whole villa nav baked after furniture creation")
    if not nav.ready:_finish();return
    actor=Player.new()
    add_child(actor)
    actor.set_physics_process(false)
    actor.set_process(false)
    var selected: Array=["m1.route.living_hall","m1.route.hall_study","m1.route.hall_courtyard","m1.route.hall_storage","m1.route.study_yard","m1.route.storage_yard","b1.route.internal_descent","west.study_to_stair"]
    var map: RID=get_world_3d().navigation_map
    var directions:=0
    var routes: Array=sample.definition.data.routes.duplicate()
    routes.append({"id":"west.study_to_stair","from":"m1.study","to":"b1.a.inside_top"})
    for route in routes:
        if route.id not in selected:continue
        for reverse in [false,true]:
            directions+=1
            var origin:=Definition.vec3(sample.definition.anchors[route.to if reverse else route.from].position)
            var goal:=Definition.vec3(sample.definition.anchors[route.from if reverse else route.to].position)
            var via: Array=route.get("via",[]).duplicate()
            if reverse:via.reverse()
            var stops: Array[Vector3]=[origin]
            for id in via:stops.append(Definition.vec3(sample.definition.anchors[id].position))
            stops.append(goal)
            var path:=PackedVector3Array()
            for i in range(1,stops.size()):path.append_array(NavigationServer3D.map_get_path(map,stops[i-1],stops[i],true))
            var id: String=route.id+(".reverse" if reverse else ".forward")
            var physical: Dictionary=_physical_waypoints(path)
            _ok(physical.ok and path.size()>=2,"nav points have actual support: "+id)
            if not physical.ok:continue
            walk_frame_limit=maxi(900,int(_length(path)/.055*1.5))
            var report: Dictionary=await _walk(physical.path,origin,goal)
            executed.append(id)
            print("[WEST-WALK] ",id," ",report)
            _ok(report.passed and report.max_horizontal_step<=.18,"continuous production Player/no teleport: "+id)
    _ok(directions==selected.size()*2 and executed.size()==directions,"every selected route executes both ways, none skipped")
    actor.free()
    sample.root.free()
    Effects.level_root=null
    _finish()
