extends SceneTree
## Intersect actual submitted triangles, not authored bounding boxes.
const F=preload("res://scripts/props/prop_furniture.gd")
const G=preload("res://scripts/props/props_geo.gd")
var passed:=0
var failed:=0
func check(ok:bool,label:String):
    if ok:passed+=1
    else:failed+=1;print("CONSOLE_FAIL ",label)
func _initialize():run.call_deferred()
func first_hit(model:Node3D,start:Vector3,direction:Vector3)->Dictionary:
    var result:={"distance":100.0,"node":null,"point":Vector3.INF}
    for n:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
        var faces:=n.mesh.get_faces()
        for i in range(0,faces.size(),3):
            var p=Geometry3D.ray_intersects_triangle(start,direction,n.global_transform*faces[i],n.global_transform*faces[i+1],n.global_transform*faces[i+2])
            if p!=null:
                var dist:=start.distance_to(p)
                if dist<result.distance:result={"distance":dist,"node":n,"point":p}
    return result
func run():
    for seed_value in [541,631]:
        var unit:=F.tv_console({"seed":seed_value});root.add_child(unit)
        for x:float in [-.78,.78]:
            var deck:=first_hit(unit,Vector3(x+.012,.142,.8),Vector3.FORWARD)
            check(absf(deck.point.z-.15)<.001,"front of receiver visible")
            var rear:=first_hit(unit,Vector3(x+.03,.30,.8),Vector3.FORWARD)
            check(rear.point.z<-.17 and rear.point.z>-.22,"full depth above receiver")
            var lower:=first_hit(unit,Vector3(x+.32,.4,.08),Vector3.DOWN)
            check(absf(lower.point.y-.10)<.0001,"continuous bottom shelf")
            var rest:=first_hit(unit,Vector3(x-.03,.36,.01),Vector3.DOWN)
            check(absf(rest.point.y-.18)<.0001 and absf(rest.point.y-.08-lower.point.y)<.0001,"receiver directly supported")
            var wall:=first_hit(unit,Vector3(x,.3,0),Vector3.RIGHT*signf(x))
            check(absf(absf(wall.point.x)-1.142)<.001,"opening has outer side wall")
            var divider:=first_hit(unit,Vector3(x,.3,0),Vector3.LEFT*signf(x))
            check(absf(absf(divider.point.x)-.31)<.001,"drawer separated from side bay")
            var roof:=first_hit(unit,Vector3(x,.30,.08),Vector3.UP)
            check(absf(roof.point.y-.446)<.001,"solid top panel")
        var center:=first_hit(unit,Vector3(.018,.23,.7),Vector3.FORWARD)
        check(center.point.z>.228,"original central drawer front remains visible")
        check(G.tri_count(unit)<=450,"complete factory stays within declared 450-triangle cap")
        print("Full console triangles: ",G.tri_count(unit));unit.free()
    print("Console shelves: ",passed," passed ",failed," failed");quit(int(failed>0))
