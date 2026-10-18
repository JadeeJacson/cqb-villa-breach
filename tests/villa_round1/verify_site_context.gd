extends Node3D
const Builder=preload("res://scripts/world/villa_exterior_builder.gd")
var checks:=0
var failed:=0
func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:failed+=1
    print("  OK   " if ok else "[FAIL] ",label)
func _ready() -> void:_run.call_deferred()
func _run() -> void:
    var s: Dictionary=Builder.create(self)
    check(s.ok,"production full villa constructs")
    check(s.has("site_context"),"night exterior has scene-owned non-playable site context")
    if s.has("site_context"):
        var site: Dictionary=s.site_context
        check(site.root.get_parent()==s.root,"context owned by current villa only")
        print("[SITE-INVENTORY] ",JSON.stringify({"triangles":site.triangles,"terrain":site.terrain_triangles,"trees":site.trees}))
        check(site.triangles>100 and site.triangles<10000,"measured finite backdrop triangle budget")
        check(site.root.find_children("*","CollisionObject3D",true,false).is_empty(),"no fake playable ground/cover collisions")
        check(site.root.find_children("*","NavigationRegion3D",true,false).is_empty(),"no expansion of authored nav platforms")
        check(site.root.find_children("*","Light3D",true,false).is_empty(),"no unbudgeted lights to brighten background")
        var mesh: MeshInstance3D=site.root.get_node("EstateTerrain")
        var vertices: PackedVector3Array=mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        var normals: PackedVector3Array=mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
        var normals_up:=true
        for normal in normals:normals_up=normals_up and normal.y>.5
        check(normals_up,"terrain winding/normals face the sky rather than black backfaces")
        var outside:=true
        for point in vertices:
            outside=outside and ((absf(point.x)>=23.0 or point.z<=-25.0 or point.z>=22.0) or point.y<=-5.5)
        check(outside,"terrain outside footprint OR below deepest B1 floor by at least 2.3m")
        check(s.definition.rooms.size()==37 and s.doors.size()==30 and s.definition.data.routes.size()==46,"original room/door/route topology preserved")
        check(s.lights.size()==35 and s.exterior_lights.size()==4,"all original light budget retained")
        check(is_equal_approx(s.environment.ambient_light_energy,.32) and s.environment.ssao_enabled and s.environment.glow_enabled,"normal Balanced lighting not substituted")
    s.root.free();Effects.level_root=null;AudioManager.stop_all()
    await get_tree().process_frame
    print("[VILLA-SITE-CONTEXT] checks=%d failed=%d"%[checks,failed]);get_tree().quit(1 if failed else 0)
