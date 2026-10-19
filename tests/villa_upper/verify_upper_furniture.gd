extends "res://tests/villa_b1/verify_basement_production.gd"
const Upper=preload("res://scripts/world/villa_upper_builder.gd")
func _finish() -> void:
    var audio_drained: bool = await AudioManager.drain_playbacks()
    _ok(audio_drained,"native audio playback references retired before exit")
    await get_tree().process_frame
    print("[UPPER-FURNITURE] walks=%d checks=%d failed=%d" % [executed.size(),checks,failures])
    get_tree().quit(failures)
func _run() -> void:
    var sample: Dictionary=Upper.create(self)
    _ok(sample.ok,"actual full villa+B1+west+upper constructs")
    if not sample.ok:print(sample);_finish();return
    var bad: Dictionary=sample.upper_spec.duplicate(true)
    bad.base_sha256["data/levels/villa_full_m1.json"]="drift"
    _ok(not Upper.error(bad).is_empty(),"changed base rejected")
    for frame in 3:await get_tree().physics_frame
    actor=Player.new()
    add_child(actor)
    actor.set_physics_process(false)
    actor.set_process(false)
    var space:=get_world_3d().direct_space_state
    var ids: Array=[]
    for row in sample.upper_spec.props:ids.append(row.id)
    var part_count:=0
    for row in sample.upper_spec.props:
        var prop: Node3D=sample.upper_visual.get_node(row.id)
        var body: StaticBody3D=sample.nav_region.get_node(row.id+"_Collision")
        _ok(body.transform.is_equal_approx(prop.transform) and body.collision_layer==1,"same actual furniture collision transform: "+row.id)
        var shapes_match:=true
        var outside:=false
        for cs in body.get_children():
            part_count+=1
            var name: String=String(cs.name).trim_suffix("_Shape")
            var mesh: MeshInstance3D=prop.get_node(name)
            shapes_match=shapes_match and mesh.transform.is_equal_approx(cs.transform)
            if cs.shape is BoxShape3D:
                shapes_match=shapes_match and mesh.mesh.get_aabb().size.is_equal_approx(cs.shape.size)
            else:
                shapes_match=shapes_match and is_equal_approx(cs.shape.radius,mesh.mesh.top_radius) and is_equal_approx(cs.shape.height,mesh.mesh.height)
            # Interior sample points reject wall or another furniture solid, never touching floor/contact seams.
            var q:=PhysicsShapeQueryParameters3D.new()
            q.shape=cs.shape.duplicate()
            if q.shape is BoxShape3D:q.shape.size*=.98
            else:q.shape.radius*=.98;q.shape.height*=.98
            q.transform=cs.global_transform
            q.collision_mask=1
            q.exclude=[body.get_rid()]
            for hit in space.intersect_shape(q,32):
                var src: String=hit.collider.get_meta("source_id","")
                if true:outside=true;print("[UPPER-INTERSECT] ",row.id,"/",name," / ",src)
        _ok(shapes_match,"each solid part matches visible size and local transform: "+row.id)
        _ok(not outside,"no furniture solid overlaps ANY existing world collider: "+row.id)
        var supported:=true
        var footprint:=true
        for x in [-.5,.5]:
            for z in [-.5,.5]:
                var at: Vector3=prop.to_global(Vector3(row.size[0]*x,0,row.size[2]*z))
                var q:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.08,at-Vector3.UP*.16,1)
                q.exclude=[body.get_rid()]
                var hit:=space.intersect_ray(q)
                supported=supported and not hit.is_empty() and hit.normal.y>.9
                footprint=footprint and sample.definition.locate(at+Vector3.UP*.1).get("room_id","")==row.room
        _ok(supported,"four footprint corners supported on real floor: "+row.id)
        _ok(footprint,"rotated footprint inside original declared room: "+row.id)
    print("[UPPER-COMPONENTS] ",part_count)
    _ok(part_count==164,"all164 solid components were inspected")
    for id in sample.definition.anchors:
        var a: Dictionary=sample.definition.anchors[id]
        if String(a.room).begins_with("upper.") or id=="probe.upper_gallery":
            _ok(_standing(Definition.vec3(a.position))=="clear","original upper anchor supported and capsule clear: "+id)
    for id in sample.upper_doors:
        var frame: Node3D=sample.upper_visual.get_node("UpperFrame_"+String(id).replace(".","_"))
        var width: float=sample.doors[id]._width
        var clear:=true
        for mesh in frame.get_children():
            var box: AABB=mesh.mesh.get_aabb()
            var low: Vector3=mesh.transform*box.position
            var high: Vector3=mesh.transform*box.end
            if high.x>0 and low.x<width and low.y<2.2 and high.y>0:clear=false
        _ok(clear,"trim preserves full original door aperture: "+id)
    # Open under-desk space must really remain empty, unlike a high proxy box.
    var desk: Node3D=sample.upper_visual.get_node("UpperSecondaryDesk")
    var under:=PhysicsRayQueryParameters3D.create(desk.to_global(Vector3(-.4,.4,0)),desk.to_global(Vector3(.4,.4,0)),1)
    _ok(space.intersect_ray(under).is_empty(),"visible empty under-desk space is physically empty")
    var top:=PhysicsRayQueryParameters3D.create(desk.to_global(Vector3(0,1,0)),desk.to_global(Vector3(0,.5,0)),1)
    var hit_top:=space.intersect_ray(top)
    _ok(not hit_top.is_empty() and hit_top.collider==sample.nav_region.get_node("UpperSecondaryDesk_Collision"),"actual desk top intercepts physical ray")

    for id in sample.upper_doors:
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
                    if String(hit.collider.get_meta("source_id","")) in ids:clear=false;print("[UPPER-SWEEP] ",id," ",step*5*side," ",hit.collider.name)
        _ok(clear,"door both swing arcs0..100deg preserve furniture clearance: "+id)
    for id in sample.doors:
        sample.doors[id].swing_open(sample.root.to_global(Definition.vec3(sample.definition.portals[id].start)))
    for frame in 30:await get_tree().physics_frame
    for id in sample.upper_doors:
        var source: StaticBody3D=sample.nav_region.get_node("UpperNavOpenLeaf_"+String(id).replace(".","_"))
        _ok(source.global_transform.is_equal_approx(sample.doors[id]._body.get_child(0).global_transform),"canonical nav leaf matches production door: "+id)
        _ok(source.collision_layer==128 and source.collision_mask==0,"nav leaf excluded from player/ray layer: "+id)
    var practicals:=0
    for light in sample.lights:
        if not String(light.name).begins_with("M1Fill_upper_"):continue
        practicals+=1
        _ok(light.shadow_enabled and light.get_meta("base_shadow"),"upper real-shadow practical: "+light.name)
        var q:=PhysicsRayQueryParameters3D.create(light.position,light.position+Vector3.UP*.3,1)
        var hit:=space.intersect_ray(q)
        _ok(not hit.is_empty() and "Ceiling_upper" in String(hit.collider.get_meta("source_id","")),"fixture mounted below real ceiling: "+light.name)
    _ok(practicals==7,"reuse7 original upper practical sources")
    for id in ["SecondaryPrint","MasterPrint","LoungePrint","PublicTowel","MasterTowel"]:
        var panel: Node3D=sample.upper_visual.get_node(id)
        var backed:=true
        var size: Vector3=panel.get_child(0).mesh.size
        for x in [-.5,.5]:
            for y in [-.5,.5]:
                var at: Vector3=panel.to_global(Vector3(size.x*x,size.y*y,0))
                var n: Vector3=panel.global_basis.z
                var q:=PhysicsRayQueryParameters3D.create(at+n*.04,at-n*.16,1)
                var hit:=space.intersect_ray(q)
                backed=backed and not hit.is_empty() and hit.normal.dot(n)>.9
        _ok(backed,"panel corners backed by real wall: "+id)
        var front:=PhysicsShapeQueryParameters3D.new()
        var box:=BoxShape3D.new()
        box.size=Vector3(size.x,size.y,.65)
        front.shape=box
        front.transform=panel.global_transform*Transform3D(Basis.IDENTITY,Vector3(0,0,.36))
        front.collision_mask=1
        _ok(space.intersect_shape(front).is_empty(),"wall detail not concealed behind furniture: "+id)
    var nav: Dictionary=await Upper.bake(sample.root)
    _ok(nav.ready,"whole-villa navigation baked after furniture solids")
    if not nav.ready:_finish();return
    var selected: Array=["m1.route.gallery_hall","m1.route.hall_bedroom_b","m1.route.hall_bath","m1.route.hall_master","m1.route.master_closet","m1.route.master_bath","m1.route.gallery_lounge","m1.route.lounge_terrace","m1.route.gallery_north_bedroom","m1.route.north_bedroom_window","m1.mission.front_to_master","m1.mission.rear_to_north_bedroom","m1.mission.west_to_terrace","m1.mission.side_to_bath"]
    var map: RID=get_world_3d().navigation_map
    var directions:=0
    for route in sample.definition.data.routes:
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
            var valid:=true
            for i in range(1,stops.size()):
                var segment:=NavigationServer3D.map_get_path(map,stops[i-1],stops[i],true)
                valid=valid and segment.size()>=2 and segment[-1].distance_to(stops[i])<.3
                path.append_array(segment)
            var id: String=route.id+(".reverse" if reverse else ".forward")
            _ok(valid,"all authored via points reached: "+id)
            if not valid:continue
            var physical: Dictionary=_physical_waypoints(path)
            _ok(physical.ok,"nav points have nearby physical support: "+id)
            if not physical.ok:continue
            walk_frame_limit=maxi(900,int(_length(path)/.055*1.5))
            var report: Dictionary=await _walk(physical.path,origin,goal)
            executed.append(id)
            print("[UPPER-WALK] ",id," ",report)
            _ok(report.passed and report.max_horizontal_step<=.18,"production Player continuous/no in-route teleport: "+id)
    _ok(directions==selected.size()*2 and executed.size()==directions,"all14 selected routes execute both directions")
    actor.free()
    sample.root.free()
    Effects.level_root=null
    _finish()
