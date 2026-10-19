extends RefCounted
## Scene-scoped B1 utility-door hardware. Never replaces the production latch or collision.
const Art=preload("res://scripts/world/villa_basement_dressing.gd")
static func apply(s: Dictionary) -> Dictionary:
    var count:=0
    var steel:=Art.mat(Color("78756b"))
    steel.metallic=.75
    steel.roughness=.35
    for id in s.doors:
        if not String(id).begins_with("b1."):continue
        var door: Door=s.doors[id]
        var root:=Node3D.new()
        root.name="B1HardwareFinish"
        door._body.add_child(root)
        var rear:=MeshInstance3D.new()
        rear.name="RearKnob"
        rear.mesh=door._latch.mesh
        rear.material_override=door._latch.material_override
        rear.position=Vector3(door._width-.1,1.02,-.06)
        root.add_child(rear)
        var rose:=Art.cyl(root,"RearRose",Vector3(door._width-.1,1.02,-.044),.044,.012,steel)
        rose.rotation.x=PI*.5
        for y in [.35,1.1,1.85]:
            Art.cyl(root,"Hinge",Vector3(-.012,y,0),.022,.11,steel)
        count+=1
    return {"doors":count,"new_colliders":0,"replaces_latch":false}
