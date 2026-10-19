extends "res://tests/villa_b1/verify_basement_production.gd"
const Upper=preload("res://scripts/world/villa_exterior_builder.gd")
func _finish() -> void:
    var audio_drained: bool = await AudioManager.drain_playbacks()
    _ok(audio_drained,"native audio playback references retired before exit")
    await get_tree().process_frame
    print("[EXTERIOR-FURNITURE] walks=%d checks=%d failed=%d" % [executed.size(),checks,failures])
    get_tree().quit(failures)
func _run() -> void:
    var sample: Dictionary=Upper.create(self)
    _ok(sample.ok,"actual full villa+B1+west+exterior constructs")
    if not sample.ok:print(sample);_finish();return
    var bad: Dictionary=sample.exterior_spec.duplicate(true)
    bad.base_sha256["data/levels/villa_full_m1.json"]="drift"
    _ok(not Upper.error(bad).is_empty(),"changed base rejected")
    for frame in 3:await get_tree().physics_frame
    actor=Player.new()
    add_child(actor)
    actor.set_physics_process(false)
    actor.set_process(false)
    var space:=get_world_3d().direct_space_state
    var ids: Array=[]
    for row in sample.exterior_spec.props:ids.append(row.id)
    var part_count:=0
    for row in sample.exterior_spec.props:
        var prop: Node3D=sample.exterior_visual.get_node(row.id)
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
                if true:outside=true;print("[EXTERIOR-INTERSECT] ",row.id,"/",name," / ",src)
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
    print("[EXTERIOR-COMPONENTS] ",part_count)
    _ok(part_count==101,"all101 actual solid exterior components checked")
    print("[GARDEN-FIT] ",sample.garden_fit)
    _ok(sample.garden_fit.removed_decorative_components>0 and sample.garden_fit.kept_components>0,"trim only invading disconnected garden components; retain rest")
    # Actual rendered-triangle check, not a physics-only ray that misses decorative impostor walls.
    var view_origin:=Vector3(-7.4,1.62,-3.65)
    var view_target:=Vector3(-5.8,.60,-5.58)
    var blocked:=false
    for mesh in sample.visual.get_node("garden").find_children("*","MeshInstance3D",true,false):
        if not mesh.is_visible_in_tree():continue
        var inverse: Transform3D=mesh.global_transform.affine_inverse()
        var start: Vector3=inverse*view_origin
        var finish: Vector3=inverse*view_target
        if mesh.get_aabb().intersects_segment(start,finish)==null:continue
        var faces: PackedVector3Array=mesh.mesh.get_faces()
        for i in range(0,faces.size(),3):
            if Geometry3D.segment_intersects_triangle(start,finish,faces[i],faces[i+1],faces[i+2])!=null:blocked=true
    _ok(not blocked,"legacy visual triangles no longer wall off playable courtyard furniture")
    var leaf_count:=0
    for mesh in sample.exterior_visual.find_children("SoftLeaf*","MeshInstance3D",true,false):
        leaf_count+=1
        _ok(mesh.get_meta("soft_foliage_no_cover",false),"foliage explicitly soft/non-cover: "+String(mesh.get_parent().name)+"/"+String(mesh.name))
    _ok(leaf_count==84,"seven planters contain84 soft leaf meshes")
    for id in sample.definition.anchors:
        var a: Dictionary=sample.definition.anchors[id]
        _ok(_standing(Definition.vec3(a.position))=="clear","original whole-villa anchor remains supported/clear: "+id)
    for id in sample.doors:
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
                    if String(hit.collider.get_meta("source_id","")) in ids:clear=false;print("[EXTERIOR-SWEEP] ",id," ",step*5*side," ",hit.collider.name)
        _ok(clear,"door both swing arcs0..100deg preserve furniture clearance: "+id)
    for id in sample.doors:
        sample.doors[id].swing_open(sample.root.to_global(Definition.vec3(sample.definition.portals[id].start)))
    for frame in 30:await get_tree().physics_frame
    for pipe in sample.exterior_visual.get_children():
        if not String(pipe.name).begins_with("RainPipe_"):continue
        var backed:=true
        for y in [.6,2.7,3.7,6.0]:
            var at: Vector3=pipe.position+Vector3(0,y,0)
            var q:=PhysicsRayQueryParameters3D.create(at,at+Vector3.RIGHT*.12,1)
            var hit:=space.intersect_ray(q)
            backed=backed and not hit.is_empty() and hit.normal.x<-.9
        _ok(backed,"all four rainpipe clamps fixed to actual opaque wall: "+String(pipe.name))
    for band in sample.exterior_visual.find_children("FacadeCourse_*","MeshInstance3D",true,false):
        var n: Vector3=band.get_meta("wall_normal")
        var q:=PhysicsRayQueryParameters3D.create(band.position+n*.03,band.position-n*.12,1)
        var hit:=space.intersect_ray(q)
        _ok(not hit.is_empty() and hit.normal.dot(n)>.9,"exterior stone course backed by original wall: "+String(band.name))
    _ok(sample.exterior_lights.size()==4,"only four declared new exterior practical lights")
    for light in sample.exterior_lights:
        _ok(light is SpotLight3D and light.shadow_enabled and light.get_meta("base_shadow") and (-light.basis.z).y<-.7,"downward exterior spot retains wall shadows: "+String(light.name))
        var mount: Node3D=sample.exterior_visual.get_node(String(light.name).replace("ExteriorPractical_","ExteriorLamp_"))
        var q:=PhysicsRayQueryParameters3D.create(mount.position+mount.basis.z*.03,mount.position-mount.basis.z*.08,1)
        var hit:=space.intersect_ray(q)
        _ok(not hit.is_empty() and hit.normal.dot(mount.basis.z)>.9,"exterior lamp mounted on real opaque wall: "+String(light.name))
    var nav: Dictionary=await Upper.bake(sample.root)
    _ok(nav.ready,"whole-villa navigation baked after furniture solids")
    if not nav.ready:_finish();return
    var selected: Array=[]
    for route in sample.definition.data.routes:selected.append(route.id)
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
            print("[EXTERIOR-WALK] ",id," ",report)
            _ok(report.passed and report.max_horizontal_step<=.18,"production Player continuous/no in-route teleport: "+id)
    _ok(directions==selected.size()*2 and executed.size()==directions,"all original whole-villa routes execute both directions")
    actor.free()
    sample.root.free()
    Effects.level_root=null
    _finish()
