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
    check(s.ok,"complete scene constructs")
    if not s.ok:get_tree().quit(1);return
    var finish: Dictionary=s.get("b1_stair_finish",{})
    check(finish.get("rails",0)==2,"two full-length non-swing-side handrails on original B1 flights")
    check(finish.get("posts",0)==12,"12 posts, six per full-length handrail, not floating bars")
    for frame in 3:await get_tree().physics_frame
    if not finish.is_empty():
        var root: Node3D=finish.root
        for mesh in root.find_children("*","MeshInstance3D",true,false):
            var body: StaticBody3D=s.nav_region.get_node(mesh.name+"_Collision")
            var shape: CollisionShape3D=body.get_child(0)
            check(body.transform.is_equal_approx(mesh.transform) and shape.shape is CylinderShape3D and is_equal_approx(shape.shape.radius,mesh.mesh.top_radius) and is_equal_approx(shape.shape.height,mesh.mesh.height),"actual visible/collision dimensions match: "+mesh.name)
        var exclude: Array[RID]=[]
        for body in s.nav_region.get_children():
            if body is StaticBody3D and body.get_meta("b1_stair_finish",false):exclude.append(body.get_rid())
        for flight in s.b1_spec.stairs:
            var top:=Vector3(flight.start[0],flight.start[1],flight.start[2])
            var bottom:=Vector3(flight.end[0],flight.end[1],flight.end[2])
            var d:=Vector3(bottom.x-top.x,0,bottom.z-top.z).normalized()
            var side:=Vector3(-d.z,0,d.x)
            var source: StaticBody3D=s.nav_region.get_node(String(flight.id)+"_Collision")
            var rid: RID=source.get_rid()
            var supported:=true
            for i in [0,4,8,12,16,18]:
                var t: float=(i+.5)/float(flight.steps)
                for sign in [-1]:
                    var p: Vector3=top.lerp(bottom,t)+side*(float(flight.width)*.5-.035)*sign
                    var ray:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*.22,p-Vector3.UP*.10,1)
                    ray.exclude=exclude
                    var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
                    supported=supported and not hit.is_empty() and hit.rid==rid
            check(supported,"all post anchors supported by original continuous stair collision: "+flight.id)
            check(float(flight.width)-.106>=1.2,"clear width >=1.2m, original1.4m envelope retained: "+flight.id)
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
                        if hit.collider.get_meta("b1_stair_finish",false):clear=false;print("[RAIL-SWEEP] ",id," ",step*5*sign," ",hit.collider.name)
            check(clear,"both full0..100deg door arcs clear new handrails: "+id)
    s.root.free();Effects.level_root=null;AudioManager.stop_all()
    await get_tree().process_frame
    print("[STAIR-FINISH] checks=%d failed=%d" % [checks,failed])
    get_tree().quit(1 if failed else 0)
