extends Node3D
const City=preload("res://scripts/world/villa_city_context.gd")
var checks:=0
var failures:=0
func check(value: bool,label: String) -> void:
    checks+=1
    if not value:
        failures+=1
        print("[CITY FAIL] "+label)
func _ready() -> void:
    var spec:=City.read()
    check(City.error(spec).is_empty(),"valid exported city")
    var bad:=spec.duplicate(true)
    bad.version=2
    check(not City.error(bad).is_empty(),"reject unsupported version")
    bad=spec.duplicate(true)
    bad.buildings[1].id=bad.buildings[0].id
    check(not City.error(bad).is_empty(),"reject duplicated geometry IDs")
    bad=spec.duplicate(true)
    bad.buildings[0].top=bad.buildings[0].bottom
    check(not City.error(bad).is_empty(),"reject zero-height geometry")
    for key in ["materials","roads","sidewalks","lamps","asset_instances","boundary","limits"]:
        bad=spec.duplicate(true)
        bad.erase(key)
        check(not City.error(bad).is_empty(),"reject missing "+key)
    bad=spec.duplicate(true)
    bad.buildings[0].top=NAN
    check(not City.error(bad).is_empty(),"reject nonfinite height")
    bad=spec.duplicate(true)
    bad.boundary.front_z=15
    check(not City.error(bad).is_empty(),"reject boundary outside supported apron")
    bad=spec.duplicate(true)
    bad.asset_instances[0].kind="unknown"
    check(not City.error(bad).is_empty(),"reject missing reusable model")
    bad=spec.duplicate(true)
    bad.limits.max_new_lights=3
    check(not City.error(bad).is_empty(),"cannot inflate lighting budget")
    var footing_count:=0
    var footings_safe:=true
    var footings_cover:=true
    for row in spec.buildings:
        var footing:=City._foundation(row)
        if not footing.has_volume(): continue
        footing_count+=1
        footings_safe=footings_safe and not footing.intersects(AABB(Vector3(-30,-8,-30),Vector3(60,10,60)))
        footings_cover=footings_cover and footing.position.y<=-6.5 and footing.end.y>=-.22
        for point in row.ring:
            footings_cover=footings_cover and footing.has_point(Vector3(point[0],-.22,point[1]))
    check(footing_count==25,"one local footing for each residential/tower base, not upper parts")
    check(footings_safe,"no foundation intersects villa or basement footprint")
    check(footings_cover,"all side/rear/front building bases have terrain-reaching skirts")
    # Snapshot the global RNG around city construction: no seed/randf consumption.
    seed(9483)
    var expected:=randf()
    seed(9483)
    var result:=City.apply(self)
    check(is_equal_approx(randf(),expected),"gameplay RNG unchanged")
    check(result.get("ok",false),"runtime construction succeeded: "+str(result.get("error","ok")))
    if result.get("ok",false):
        var city: Node3D=result.root
        check(city.get_parent()==self,"scene-local city ownership")
        check(city.find_children("*","NavigationRegion3D",true,false).is_empty(),"no new nav region")
        check(city.find_children("*","NavigationLink3D",true,false).is_empty(),"no new nav links")
        check(city.find_children("*","WorldEnvironment",true,false).is_empty(),"no sky/exposure/fog overrides")
        check(city.find_children("*","Camera3D",true,false).is_empty(),"no production camera changes")
        check(city.find_children("*","Light3D",true,false).size()==2,"two bounded street lights")
        check(city.find_children("*","StaticBody3D",true,false).size()==3,"only the visible platform rails collide")
        for light in result.lights:
            check(not light.shadow_enabled,"no additional shadow lights")
            check(light.spot_range<=8,"light range bounded")
            check(absf(light.position.x)>25,"lights outside villa footprint")
        for body in city.find_children("*","StaticBody3D",true,false):
            check(body.name.begins_with("FrontageSafetyRail"),"no street/building collision")
            check(body.collision_layer==1,"rail world collision layer")
        var triangles:=0
        for mesh in city.find_children("*","MeshInstance3D",true,false):
            check(mesh.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"background does not cast shadows")
            for i in mesh.mesh.get_surface_count():
                var a: Array=mesh.mesh.surface_get_arrays(i)
                var n: int=a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX]!=null and not a[Mesh.ARRAY_INDEX].is_empty() else a[Mesh.ARRAY_VERTEX].size()
                triangles+=n/3
                check(a[Mesh.ARRAY_VERTEX].size()>0,"actual imported/renderable geometry")
                for normal in a[Mesh.ARRAY_NORMAL]:
                    if not is_equal_approx(normal.length(),1):
                        check(false,"unit mesh normals")
                        break
        check(triangles<=45000,"complete new context triangle budget")
        check(triangles==result.triangles,"reported metrics include poles and rail detail")
        check(result.batches<=50,"all surfaces, not only building batches, bounded")
        # Sample physical boundary from the actual spawn, not from construction constants.
        await get_tree().physics_frame
        await get_tree().physics_frame
        for ray in [Vector3(-2,.8,12),Vector3(-6,.8,9.4),Vector3(2,.8,9.4)]:
            var query:=PhysicsRayQueryParameters3D.create(Vector3(-2,.8,9.4),ray,1)
            check(not get_world_3d().direct_space_state.intersect_ray(query).is_empty(),"entry platform sealed in outer direction")
        var inside:=PhysicsRayQueryParameters3D.create(Vector3(-2,.8,9.4),Vector3(-2,.8,8),1)
        check(get_world_3d().direct_space_state.intersect_ray(inside).is_empty(),"doorward route left open")
        var body:=CharacterBody3D.new()
        var capsule:=CollisionShape3D.new()
        var shape:=CapsuleShape3D.new()
        shape.radius=.34
        shape.height=1.8
        capsule.shape=shape
        body.add_child(capsule)
        body.position=Vector3(-2,.93,9.4)
        body.collision_mask=1
        add_child(body)
        for i in 45:
            body.velocity=Vector3(0,0,3)
            body.move_and_slide()
            await get_tree().physics_frame
        check(body.position.z<10.05 and body.position.z>9.5,"real capsule cannot reach noncolliding street")
        body.free()
        print("[CITY METRICS] triangles=%d batches=%d lights=2 boundary_bodies=3"%[triangles,result.batches])
        city.free()
        var again:=City.apply(self)
        check(again.ok,"repeat construction/restart")
        if again.ok:
            check(again.root!=city,"no shared static scene instance")
            again.root.free()
    print("[CITY COMPLETE] checks=%d failures=%d"%[checks,failures])
    get_tree().quit(0 if failures==0 else 1)
