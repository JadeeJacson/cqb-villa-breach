extends Node3D
const B=preload("res://scripts/world/villa_exterior_builder.gd")
func _ready() -> void:_run.call_deferred()
func _run() -> void:
    var s: Dictionary=B.create(self)
    for i in 3:await get_tree().physics_frame
    var a:=Vector3(-7.4,1.62,-3.65)
    var b:=Vector3(-5.8,.60,-5.58)
    var q:=PhysicsRayQueryParameters3D.create(a,b,1)
    var hit:=get_world_3d().direct_space_state.intersect_ray(q)
    print("[COURT-RAY] ",hit)
    var hits: Array=[]
    for mesh in s.visual.find_children("*","MeshInstance3D",true,false):
        if not mesh.is_visible_in_tree():continue
        var x: Transform3D=mesh.global_transform.affine_inverse()
        var p: Vector3=x*a
        var end: Vector3=x*b
        if mesh.get_aabb().intersects_segment(p,end)==null:continue
        var faces: PackedVector3Array=mesh.mesh.get_faces()
        for i in range(0,faces.size(),3):
            var point=Geometry3D.segment_intersects_triangle(p,end,faces[i],faces[i+1],faces[i+2])
            if point!=null:
                var at: Vector3=mesh.global_transform*point
                hits.append([at.distance_to(a),String(mesh.get_path()),at])
    hits.sort_custom(func(u,v):return u[0]<v[0])
    for i in mini(hits.size(),8):print("[COURT-VISUAL-HIT] ",hits[i])
    AudioManager.stop_all()
    s.root.free()
    Effects.level_root=null
    get_tree().quit()
