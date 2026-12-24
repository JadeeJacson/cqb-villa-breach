extends SceneTree
const Hotel := preload("res://scripts/props/prop_hotel.gd")
var checks := 0
var errors := 0

func check(condition:bool, message:String)->void:
    checks += 1
    if not condition:
        errors += 1
        print("SINK_FAIL ", message)

func top_hit(faces:PackedVector3Array, x:float, z:float)->float:
    var y := -INF
    for i in range(0, faces.size(), 3):
        var a:=faces[i]; var b:=faces[i+1]; var c:=faces[i+2]
        if (c-a).cross(b-a).y <= 0.0: continue
        var point = Geometry3D.ray_intersects_triangle(Vector3(x,2,z),Vector3.DOWN,a,b,c)
        if point != null: y=maxf(y,point.y)
    return y

func _initialize()->void:
    for width in [0.72,0.92,1.16]:
        var sink:=Hotel.bathroom_sink({"w":width})
        root.add_child(sink)
        var count:=0
        var bowl:MeshInstance3D
        var cloth:MeshInstance3D
        var deck:MeshInstance3D=sink.get_child(1)
        for m:MeshInstance3D in sink.find_children("*","MeshInstance3D",true,false):
            count += m.mesh.get_faces().size()/3
            if m.mesh is ArrayMesh and absf(m.position.y-0.768)<0.001: bowl=m
            if m.name=="GuestTowel" or (m.mesh is ArrayMesh and absf(m.position.y-0.52)<0.001): cloth=m
        print("SINK triangles: ",count)
        check(count<=800, "real catalog budget")
        check(bowl!=null and cloth!=null, "porcelain and textile are instantiated")
        if bowl and cloth:
            var f:=bowl.transform*bowl.mesh.get_faces()
            var degenerate:=0
            for i in range(0,f.size(),3):
                if (f[i+1]-f[i]).cross(f[i+2]-f[i]).length_squared()<0.00000000000001: degenerate+=1
            check(degenerate==0, "no zero-area ceramic triangles")
            check(absf(deck.position.y-deck.get_aabb().size.y/2-0.72)<0.00001, "deck seated on vanity")
            var deck_top:=deck.position.y+deck.get_aabb().end.y
            check(absf(bowl.position.y-deck_top)<0.00001, "bowl foot rests on marble")
            for angle in [0.07,1.21,2.08,3.31,4.51,5.45]:
                var dir:=Vector2.from_angle(angle)
                var floor_y:=top_hit(f,dir.x*.010,dir.y*.010)
                var middle:=top_hit(f,dir.x*.1,dir.y*.1)
                var rim:=top_hit(f,dir.x*.175,dir.y*.175)
                check(absf(floor_y-(deck_top+.055))<.001 and middle>floor_y+.015 and rim>middle+.03, "open front-facing cavity and lip")
            var plug:=sink.get_node_or_null("DrainStopper") as MeshInstance3D
            check(plug!=null and absf(plug.position.y+plug.get_aabb().end.y-deck_top-.056)<.0001, "stopper sits in flat floor")
            var stem:=sink.get_node_or_null("MixerStem") as MeshInstance3D
            check(stem!=null and absf(stem.position.y+stem.get_aabb().position.y-deck_top)<.0001 and stem.position.z+stem.get_aabb().end.z < -.185, "tap seated behind bowl")
            var spout:=sink.get_node_or_null("MixerSpout") as MeshInstance3D
            check(spout!=null and spout.position.y+spout.get_aabb().position.y>deck_top+.135 and absf(spout.position.z+spout.get_aabb().end.z)<.150,"spout reaches across open basin")
            var cf:=cloth.transform*cloth.mesh.get_faces()
            check(cf.to_byte_array().size()>0 and (cloth.transform*cloth.get_aabb()).position.x>width*.5, "whole towel outside cabinet")
            var bar:=sink.get_node_or_null("GuestRail") as MeshInstance3D
            if bar:
                var top:=bar.position.y+bar.get_aabb().end.y
                for z in [-.082,-.046,.021,.060,.089]:
                    check(absf(top_hit(cf,bar.position.x+.001,z)-top)<.002,"fold sits on rail")
            else:
                check(false,"has supported rail")
        sink.free()
    print("[VESSEL-SINK] checks=%d failed=%d" % [checks,errors])
    quit(int(errors>0))
