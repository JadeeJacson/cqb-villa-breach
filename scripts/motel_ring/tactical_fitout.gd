extends RefCounted
## Authored masonry/service piers and garden shelters. Same visible/collision bounds.
static func build(world:Node3D) -> Dictionary:
    var spec:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/motel_ring/motel.tactical.json"))
    var mats:Dictionary={"masonry":world.mat("b7aa90"),"sage":world.mat("627c75")}
    var count:=0
    for row in spec.boxes:
        var mn:=Vector3(row.min[0],row.min[1],row.min[2])
        var mx:=Vector3(row.max[0],row.max[1],row.max[2])
        var body:=StaticBody3D.new();body.name=String(row.id).replace(".","_")
        body.collision_layer=1;body.collision_mask=0
        body.set_meta("pen_mat","masonry");body.set_meta("motel_tactical",row.id)
        world.add_child(body)
        var visual:=MeshInstance3D.new();var mesh:=BoxMesh.new();mesh.size=mx-mn
        visual.mesh=mesh;visual.material_override=mats[row.material];visual.position=(mn+mx)*.5
        body.add_child(visual)
        var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=mx-mn
        shape.shape=box;shape.position=visual.position;body.add_child(shape)
        world.floor_tags[body]=row.floor;count+=1
    return {"solid_boxes":count}
