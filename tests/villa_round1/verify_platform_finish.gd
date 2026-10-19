extends Node3D
const Builder=preload("res://scripts/world/villa_exterior_builder.gd")
var checks:=0
var failed:=0
func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:failed+=1
    print("  OK   " if ok else "[FAIL] ",label)
func _ready() -> void:
    var s: Dictionary=Builder.create(self)
    check(s.ok,"complete villa constructs")
    if not s.ok:get_tree().quit(1);return
    var finish: Dictionary=s.get("platform_finish",{})
    check(finish.get("walls",0)==8,"eight supported parapet segments, rear-west connection stays open")
    check(finish.get("new_colliders",0)==16 and finish.get("extended_floor_area",-1)==0,"16 actual matching solids, zero expanded ground")
    for f in 3:await get_tree().physics_frame
    var excluded: Array[RID]=[]
    for b in s.nav_region.get_children():
        if b is StaticBody3D and b.get_meta("platform_finish",false):excluded.append(b.get_rid())
    for b in s.nav_region.get_children():
        if not b is StaticBody3D or not b.get_meta("platform_finish",false):continue
        var room: Dictionary=s.definition.rooms[String(b.get_meta("room_id"))]
        var bounds: Array=room.bounds
        var valid:=true
        var supported:=true
        for cs in b.get_children():
            var mesh: MeshInstance3D=finish.root.get_node(String(b.name).trim_prefix("PlatformParapet_")+"/"+String(cs.name).trim_suffix("_Shape"))
            check(mesh.global_transform.is_equal_approx(cs.global_transform) and mesh.mesh.size.is_equal_approx(cs.shape.size),"visible/physical shape match: "+b.name+"/"+cs.name)
            var box: AABB=mesh.global_transform*mesh.get_aabb()
            valid=valid and box.position.x>=bounds[0]-.001 and box.end.x<=bounds[1]+.001 and box.position.z>=bounds[2]-.001 and box.end.z<=bounds[3]+.001
            for x in [box.position.x+.015,box.end.x-.015]:
                for z in [box.position.z+.015,box.end.z-.015]:
                    var ray:=PhysicsRayQueryParameters3D.create(Vector3(x,.09,z),Vector3(x,-.18,z),1)
                    ray.exclude=excluded
                    var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
                    supported=supported and not hit.is_empty() and hit.normal.y>.9 and absf(hit.position.y)<.02
        check(valid,"all visual and collision extents INSIDE original supported room: "+b.name)
        check(supported,"all base/cap corner projections supported by original floor: "+b.name)
    for pair in [["FrontWest","FrontOuter",2],["FrontEast","FrontOuter",2],["RearEast","RearOuter",2],["SideNorth","SideOuter",0],["SideSouth","SideOuter",0]]:
        for part in ["Wall","Coping"]:
            var a: MeshInstance3D=finish.root.get_node(pair[0]+"/"+part)
            var b: MeshInstance3D=finish.root.get_node(pair[1]+"/"+part)
            var aa: AABB=a.global_transform*a.get_aabb()
            var bb: AABB=b.global_transform*b.get_aabb()
            var axis: int=pair[2]
            var gap:=minf(absf(aa.end[axis]-bb.position[axis]),absf(bb.end[axis]-aa.position[axis]))
            var other:=2 if axis==0 else 0
            var cross_overlap:=minf(aa.end[other],bb.end[other])-maxf(aa.position[other],bb.position[other])
            check(gap<.0001 and cross_overlap>.02,"flush butt joint, no gap or coplanar cap overlap: "+pair[0]+"/"+pair[1]+"/"+part)
    for id in s.doors:
        var door: Node3D=s.doors[id]
        var leaf: CollisionShape3D=door._body.get_child(0)
        var clear:=true
        for sign in [-1,1]:
            for step in 21:
                var q:=PhysicsShapeQueryParameters3D.new()
                q.shape=leaf.shape
                q.transform=door.global_transform*Transform3D(Basis(Vector3.UP,deg_to_rad(step*5)*sign),Vector3.ZERO)*leaf.transform
                q.collision_mask=1
                for hit in get_world_3d().direct_space_state.intersect_shape(q,64):
                    if hit.collider.get_meta("platform_finish",false):clear=false;print("[PARAPET-SWEEP] ",id," ",step*5*sign," ",hit.collider.name)
        check(clear,"both full door arcs clear new perimeter: "+id)
    check(s.definition.data.rooms.size()==37 and s.doors.size()==30 and s.definition.data.routes.size()==46,"37/30/46 identities preserved")
    s.root.free();Effects.level_root=null;AudioManager.stop_all()
    await get_tree().process_frame
    print("[PLATFORM-FINISH] checks=%d failed=%d"%[checks,failed])
    get_tree().quit(1 if failed else 0)
