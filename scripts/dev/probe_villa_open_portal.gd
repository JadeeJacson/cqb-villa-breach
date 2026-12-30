extends Node3D
const Builder=preload("res://scripts/world/villa_exterior_builder.gd")
func _ready() -> void:
    var s: Dictionary=Builder.create(self)
    if not s.ok:get_tree().quit(1);return
    var door: Door=s.doors["m1.gallery_lounge"]
    door.swing_open(Vector3(1.4,5.02,-4.7))
    door.restore_to(door.global_position,Door.FULL_ANGLE,door._dir)
    for f in 3:await get_tree().physics_frame
    for mesh in s.root.find_children("*","MeshInstance3D",true,false):
        if not mesh.is_visible_in_tree():continue
        var box: AABB=mesh.global_transform*mesh.get_aabb()
        if box.intersects(AABB(Vector3(.75,3.65,-2.95),Vector3(1.3,1.55,.3))):print("[PORTAL-MESH] ",mesh.get_path()," aabb=",box)
    for y in [4.42,4.46,4.48,4.5]:
        var a:=Vector3(1.4,y,-3.2)
        var b:=Vector3(1.4,y,-2.4)
        for mesh in s.root.find_children("*","MeshInstance3D",true,false):
            if not mesh.is_visible_in_tree():continue
            var inv: Transform3D=mesh.global_transform.affine_inverse()
            if mesh.get_aabb().intersects_segment(inv*a,inv*b)==null:continue
            var faces: PackedVector3Array=mesh.mesh.get_faces()
            for i in range(0,faces.size(),3):
                var hit=Geometry3D.segment_intersects_triangle(inv*a,inv*b,faces[i],faces[i+1],faces[i+2])
                if hit!=null:print("[PORTAL-TRIANGLE] ",mesh.get_path()," at=",mesh.global_transform*hit," tri=",faces[i],faces[i+1],faces[i+2])
    s.root.free();Effects.level_root=null;AudioManager.stop_all()
    await get_tree().process_frame
    get_tree().quit()
