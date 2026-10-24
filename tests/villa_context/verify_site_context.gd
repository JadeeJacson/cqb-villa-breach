extends Node3D
const Site=preload("res://scripts/world/villa_site_context.gd")
var checks:=0
var failures:=0
func check(value: bool,label: String) -> void:
    checks+=1
    if not value:
        failures+=1
        print("[SITE FAIL] "+label)
func _ready() -> void:
    var original_children:=get_child_count()
    var result:=Site.apply({"root":self})
    check(result.ok,"production site hook creates city")
    if result.ok:
        check(result.city.root.get_parent()==result.root,"city owns no extra scene root")
        check(result.root.get_parent()==self,"original site-root ownership retained")
        check(result.new_collision==3 and result.new_lights==2,"truthful aggregate additions")
        check(result.new_navigation==0 and result.playable_area_delta==0,"no new playable area/nav")
        check(result.terrain_triangles==4050,"original terrain resolution retained")
        check(result.trees>10 and result.trees<=32,"urban footprint exclusions retain landscape")
        for x in range(-108,109,8):
            for z in [12.0,19.0,25.0]:
                check(Site._height(x,z)<-.3,"terrain below shared frontage ground")
        for x in [-12.0,0.0,12.0]:
            check(Site._height(x,0)<-6.4,"B1 foundation clearance not raised")
        check(result.root.find_children("*","NavigationRegion3D",true,false).is_empty(),"no accidental nav region")
        var measured:=0
        for mesh in result.root.find_children("*","MeshInstance3D",true,false):
            for i in mesh.mesh.get_surface_count():
                var a: Array=mesh.mesh.surface_get_arrays(i)
                measured+=(a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX]!=null and not a[Mesh.ARRAY_INDEX].is_empty() else a[Mesh.ARRAY_VERTEX].size())/3
        check(measured==result.triangles,"aggregate metrics do not double-count city")
        print("[SITE METRICS] triangles=%d trees=%d city=%d"%[measured,result.trees,result.city.triangles])
        result.root.free()
        check(get_child_count()==original_children,"complete synchronous scene cleanup")
    print("[SITE COMPLETE] checks=%d failures=%d"%[checks,failures])
    get_tree().quit(0 if failures==0 else 1)
