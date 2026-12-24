extends SceneTree
## Instantiate the production desk factory and check the actual submitted materials/geometry.
const Furniture=preload("res://scripts/props/prop_furniture.gd")
const Geo=preload("res://scripts/props/props_geo.gd")
var checks:=0
var errors:=0
func ck(ok:bool,label:String):
    checks+=1
    if not ok:errors+=1;print("DESK_FAIL ",label)
func _initialize():run.call_deferred()
func bands(im:Image,y:int)->Array:
    var result:=[];var start:=-1
    for x in im.get_width()+1:
        var dark:=x<im.get_width() and im.get_pixel(x,y).r<.30
        if dark and start<0:start=x
        if not dark and start>=0: result.append(x-start);start=-1
    return result
func run():
    var mat:Material
    for seed_value in [501,702]:
        var desk:=Furniture.desk_wood({"seed":seed_value});root.add_child(desk)
        var base:=desk.find_child("DeskNotebook",true,false) as MeshInstance3D
        var deck:=desk.find_child("KeyboardAndTrackpad",true,false) as MeshInstance3D
        var screen:=desk.find_child("UnlitDisplay",true,false) as MeshInstance3D
        ck(base!=null and deck!=null and screen!=null,"readable laptop has display and deck")
        if base==null or deck==null or screen==null:desk.free();break
        var lid:=screen.get_parent() as MeshInstance3D
        ck(lid.get_parent()==base and deck.get_parent()==base,"one hinged assembly")
        for yaw in [.12,-.31,.8]:
            base.rotation.y=yaw
            var hinge_l:=lid.to_global(Vector3(-.145,-.11,0))
            var hinge_r:=lid.to_global(Vector3(.145,-.11,0))
            ck(hinge_l.distance_to(base.to_global(Vector3(-.145,.006,-.112)))<.00002 and hinge_r.distance_to(base.to_global(Vector3(.145,.006,-.112)))<.00002,"both hinge ends meet base at yaw "+str(yaw))
        base.rotation.y=.12
        ck(absf(base.global_position.y-.776)<.0001 and absf(base.global_position.x+.12)<.0001,"original authored location preserved")
        ck(screen.position.z>lid.mesh.get_aabb().end.z and (screen.mesh as QuadMesh).size.x<.34,"screen face in front with bezel")
        ck(deck.position.y>base.mesh.get_aabb().end.y and (deck.mesh as PlaneMesh).size.x<.34,"deck above chassis with clear perimeter")
        var sm:=screen.get_active_material(0) as StandardMaterial3D
        ck(not sm.emission_enabled and sm.albedo_color.r<.16 and sm.roughness<.45,"unpowered dark glass; no emissive panel")
        ck(desk.find_children("*","Light3D",true,false).is_empty() and desk.find_children("*","SubViewport",true,false).is_empty(),"no new lamps or render targets")
        var m:=deck.get_active_material(0) as StandardMaterial3D
        if mat!=null:ck(mat==m,"deck and map reused between different seeds")
        mat=m
        var im:=m.albedo_texture.get_image()
        ck(im.get_size()==Vector2i(256,176) and im.has_mipmaps(),"mipmapped key deck")
        var rows:=[];var count:=0
        for row in 5:
            var b:=bands(im,16+row*14);rows.append(b.size());count+=b.size()
            if row==4:ck(b.max()>=65,"wide spacebar")
        ck(rows==[15,15,15,15,10] and count==70,"five separated rows with 70 actual key shapes")
        ck(im.get_pixel(80,99)!=im.get_pixel(85,105) and im.get_pixel(85,147)!=im.get_pixel(85,145),"trackpad border and lower dividing line")
        var arrays:=deck.mesh.surface_get_arrays(0);var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV];var vs:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
        var key_side:=0.0;var pad_side:=0.0
        for i in vs.size():
            if uv[i].y<.1:key_side=vs[i].z
            if uv[i].y>.9:pad_side=vs[i].z
        ck(key_side<pad_side,"key rows nearer hinge than palm rest")
        ck(Geo.tri_count(desk)==196,"complete desk including notebook costs 196 triangles")
        desk.free()
    print("[DESK-NOTEBOOK] checks=",checks," failed=",errors);quit(int(errors>0))
