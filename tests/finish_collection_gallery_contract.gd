extends SceneTree
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        printerr("FAIL ",label)
func _initialize()->void:
    call_deferred("run")
func inspect(art:Node3D,expected:int)->void:
    check(art.get_child_count()==4,"four independent art specimens")
    check(art.find_children("*","MeshInstance3D",true,false).size()==19,"19 material mesh groups")
    check(art.find_children("*","PhysicsBody3D",true,false).is_empty(),"no physical objects")
    check(art.find_children("*","Light3D",true,false).is_empty(),"no specimen lights")
    var total:=0
    for node:MeshInstance3D in art.find_children("*","MeshInstance3D",true,false):
        for surface in node.mesh.get_surface_count():
            total+=int(node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX].size()/3.0)
    check(total==expected,"actual four-specimen geometry")
    for i in 4:
        var holder:=art.get_child(i) as Node3D
        var bottom:=INF
        for node:MeshInstance3D in holder.find_children("*","MeshInstance3D",true,false):
            bottom=minf(bottom,(node.global_transform*node.get_aabb()).position.y)
        check(absf(bottom-(.074 if i==3 else 0.0))<.001,"studio display support")
func run()->void:
    var studio=load("res://scenes/labs/finish_collection.tscn").instantiate()
    root.add_child(studio)
    check(studio.art!=null,"all four high loaded")
    if studio.art==null:
        quit(1)
        return
    inspect(studio.art,19152)
    check(studio.choose_collection("low","sage"),"all four low load")
    inspect(studio.art,4296)
    check(studio.choose_collection("low","neutral"),"alternate palette independent")
    inspect(studio.art,4296)
    var retained=studio.art
    check(not studio.choose_collection("unknown","sage") and studio.art==retained,"invalid request preserves current display")
    check(studio.choose_collection("high","sage"),"original high restored")
    inspect(studio.art,19152)
    studio.free()
    await process_frame
    print("FINISH_COLLECTION_GALLERY_CONTRACT ",checks-failures,"/",checks)
    quit(0 if failures==0 else 1)
