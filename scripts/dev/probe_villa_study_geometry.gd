extends Node3D
const Builder=preload("res://scripts/world/villa_exterior_builder.gd")
func _ready() -> void:
    var s: Dictionary=Builder.create(self)
    if not s.ok:get_tree().quit(1);return
    for f in 3:await get_tree().physics_frame
    var meshes: Array=s.visual.find_children("*","MeshInstance3D",true,false)
    for mesh in meshes:
        var box: AABB=mesh.global_transform*mesh.get_aabb()
        if box.intersects(AABB(Vector3(-8,.35,-11),Vector3(5.8,2.5,5))) and (box.size.x>2 or box.size.z>2):print("[STUDY-LARGE-MESH] ",mesh.get_path()," aabb=",box)
    for light in s.lights:
        if String(light.name) not in ["LivingFloorLamp","DiningPendant"]:continue
        print("[FIXTURE-LIGHT] ",light.name," ",light.global_position," shadow=",light.shadow_enabled)
        for mesh in meshes:
            var box: AABB=mesh.global_transform*mesh.get_aabb()
            if box.get_center().distance_to(light.global_position)<1.0:print("[NEAR-FIXTURE] ",mesh.get_path()," aabb=",box)
        for offset in [Vector2.ZERO,Vector2(.3,0),Vector2(.6,0),Vector2(.9,0),Vector2(0,.6),Vector2(.6,.6)]:
            var start: Vector3=light.global_position
            var end:=Vector3(start.x+offset.x,3.2,start.z+offset.y)
            var best:=INF;var blocker:="";var at:=Vector3.ZERO
            for mesh in meshes:
                if not mesh.is_visible_in_tree() or mesh.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:continue
                var inv: Transform3D=mesh.global_transform.affine_inverse()
                var a: Vector3=inv*start;var b: Vector3=inv*end
                if mesh.get_aabb().intersects_segment(a,b)==null:continue
                var faces: PackedVector3Array=mesh.mesh.get_faces()
                for i in range(0,faces.size(),3):
                    var hit=Geometry3D.segment_intersects_triangle(a,b,faces[i],faces[i+1],faces[i+2])
                    if hit==null:continue
                    var world: Vector3=mesh.global_transform*hit
                    var distance:=start.distance_to(world)
                    if distance>.002 and distance<best:best=distance;blocker=String(mesh.get_path());at=world
            print("[CEILING-TRIANGLE-RAY] ",light.name," offset=",offset," blocker=",blocker," distance=",best," world=",at)
    s.root.free();Effects.level_root=null;AudioManager.stop_all()
    await get_tree().process_frame
    get_tree().quit()
