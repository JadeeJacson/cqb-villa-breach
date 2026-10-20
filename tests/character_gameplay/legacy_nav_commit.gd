extends Node3D
## Minimal reproduction of the legacy bake-finished / server-query race.
## Same real mall geometry; no alternate start point or relaxed route tolerance.
const Mall=preload("res://scripts/world/mall_builder.gd")
var checks:=0
var failed:=0
func ok(v:bool,label:String) -> void:
    checks+=1
    if not v:failed+=1
    print("LEGACY_NAV ","OK " if v else "FAIL ",label)
func _ready() -> void:run.call_deferred()
func run() -> void:
    GameState.mission=3;GameState.pending_seed=20261009
    Mall.build(self)
    var nav:NavigationRegion3D=get_meta("nav_region")
    for i in 2:await get_tree().physics_frame
    Mall.bake_nav(self)
    await nav.bake_finished
    var map:=get_world_3d().navigation_map
    var ready:Dictionary=await preload("res://scripts/world/legacy_navigation_ready.gd").wait_queryable(nav)
    print("LEGACY_NAV_STATE ",NavigationServer3D.region_get_iteration_id(nav.get_rid())," async=",NavigationServer3D.region_get_use_async_iterations(nav.get_rid())," polys=",nav.navigation_mesh.get_polygon_count())
    ok(ready.ready and NavigationServer3D.region_get_iteration_id(nav.get_rid())>0,"region query committed immediately after bake contract")
    var points:Array[Vector3]=[]
    for x in [-11.5,11.5]:
        points.append(Vector3(x,Mall.Y_1F+.1,-15.5));points.append(Vector3(x,Mall.Y_2F+.1,-9.3))
    for x in [-17.5,17.5]:
        for f in 3:
            var heights:=[Mall.Y_B1,Mall.Y_1F,Mall.Y_2F,Mall.Y_3F]
            points.append(Vector3(x,heights[f]+.1,12.5));points.append(Vector3(-10.6 if x<0 else 10.6,heights[f+1]+.1,12.5))
    for index in range(0,points.size(),2):
        for reverse in [false,true]:
            var a:Vector3=points[index+1] if reverse else points[index];var b:Vector3=points[index] if reverse else points[index+1]
            var sa:=NavigationServer3D.map_get_closest_point(map,a);var sb:=NavigationServer3D.map_get_closest_point(map,b)
            var path:=NavigationServer3D.map_get_path(map,sa,sb,false)
            ok(a.distance_to(sa)<=.9 and b.distance_to(sb)<=.9 and path.size()>=2 and path[path.size()-1].distance_to(sb)<=.9,"same strict stair query "+str(index)+" reverse="+str(reverse))
    print("[LEGACY-NAV-COMMIT] checks=%d failed=%d"%[checks,failed]);Effects.level_root=null;get_tree().quit(failed)
