extends Node3D
const Builder=preload("res://scripts/world/villa_exterior_builder.gd")
var checks:=0
var failed:=0
func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:failed+=1
    print("  OK   " if ok else "[FAIL] ",label)
func hits(mesh: MeshInstance3D,a: Vector3,b: Vector3) -> bool:
    var inv:=mesh.global_transform.affine_inverse()
    var faces:=mesh.mesh.get_faces()
    for i in range(0,faces.size(),3):
        if Geometry3D.segment_intersects_triangle(inv*a,inv*b,faces[i],faces[i+1],faces[i+2])!=null:return true
    return false
func _ready() -> void:
    var s: Dictionary=Builder.create(self)
    check(s.ok,"whole scene constructs")
    if not s.ok:get_tree().quit(1);return
    var wood: MeshInstance3D=s.visual.get_node("joinery/joinery__VL_Walnut")
    for x in [.85,1.4,1.95]:
        check(not hits(wood,Vector3(x,4.48,-3.2),Vector3(x,4.48,-2.4)),"old merged timber rail does not span actual door aperture: "+str(x))
    for x in [.35,2.6,4.0]:
        check(hits(wood,Vector3(x,4.48,-3.2),Vector3(x,4.48,-2.4)),"non-aperture original rail remains: "+str(x))
    check(s.definition.data.rooms.size()==37 and s.doors.size()==30 and s.definition.data.routes.size()==46,"37/30/46 unchanged")
    var fix: Dictionary=s.get("portal_visual_finish",{})
    check(fix.get("new_colliders",-1)==0,"zero changed or added physical objects")
    check(fix.get("meshes",0)>0 and fix.get("removed_triangles",0)>0,"actual local mesh clipping, not hiding all joinery")
    for row in fix.get("changed",[]):
        check(row.mesh.visible and row.mesh.mesh.get_surface_count()==row.original.get_surface_count(),"surface/material count and visibility preserved")
        var original_faces: PackedVector3Array=row.original.get_faces()
        var output_faces: PackedVector3Array=row.mesh.mesh.get_faces()
        var kept: Dictionary={}
        for i in range(0,output_faces.size(),3):kept[str(output_faces[i])+str(output_faces[i+1])+str(output_faces[i+2])]=true
        var valid:=true;var checked:=0
        for i in range(0,original_faces.size(),3):
            var a: Vector3=row.mesh.global_transform*original_faces[i]
            var b: Vector3=row.mesh.global_transform*original_faces[i+1]
            var c: Vector3=row.mesh.global_transform*original_faces[i+2]
            var bb:=AABB(a,Vector3.ZERO).expand(b).expand(c)
            if bb.intersects(fix.aperture):continue
            checked+=1
            if not kept.has(str(original_faces[i])+str(original_faces[i+1])+str(original_faces[i+2])):valid=false
        check(valid and checked>0,"every non-intersecting original triangle retained exactly")
    s.root.free();Effects.level_root=null;AudioManager.stop_all()
    await get_tree().process_frame
    print("[PORTAL-VISUAL] checks=%d failed=%d"%[checks,failed])
    get_tree().quit(1 if failed else 0)
