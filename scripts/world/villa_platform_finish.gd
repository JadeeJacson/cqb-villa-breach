extends RefCounted
## Supported perimeter parapets, entirely INSIDE the three original M1 platforms.
## No extended floors, new rooms, portals, routes, lights or altered old colliders.
const D=preload("res://scripts/world/level_definition.gd")
static func segments() -> Array:
    return [
        ["FrontOuter","exterior.front",Vector3(-2,.55,10.2),Vector3(4,1.10,.14)],
        ["FrontWest","exterior.front",Vector3(-3.9,.55,9.135),Vector3(.14,1.10,1.99)],
        ["FrontEast","exterior.front",Vector3(-.1,.55,9.135),Vector3(.14,1.10,1.99)],
        ["RearOuter","exterior.rear",Vector3(3,.60,-15.96),Vector3(6,1.20,.08)],
        ["RearEast","exterior.rear",Vector3(5.96,.60,-15.04),Vector3(.08,1.20,1.76)],
        # Rear west edge MUST stay open: original connection to rear_west.
        ["SideOuter","exterior.side",Vector3(10.96,.60,-5),Vector3(.08,1.20,4)],
        ["SideNorth","exterior.side",Vector3(10.05,.60,-6.96),Vector3(1.74,1.20,.08)],
        ["SideSouth","exterior.side",Vector3(10.05,.60,-3.04),Vector3(1.74,1.20,.08)]
    ]
static func _part(root: Node3D, body: StaticBody3D, id: String, at: Vector3,size: Vector3,material: Material) -> void:
    var mesh:=MeshInstance3D.new()
    mesh.name=id
    mesh.position=at
    var cube:=BoxMesh.new()
    cube.size=size
    mesh.mesh=cube
    mesh.material_override=material
    root.add_child(mesh)
    var cs:=CollisionShape3D.new()
    cs.name=id+"_Shape"
    cs.position=at
    var shape:=BoxShape3D.new()
    shape.size=size
    cs.shape=shape
    body.add_child(cs)
static func apply(s: Dictionary) -> Dictionary:
    var root:=Node3D.new()
    root.name="SupportedPlatformParapets"
    s.visual.add_child(root)
    var stone: StandardMaterial3D=s.materials.shared.VL_Stone.duplicate()
    stone.uv1_triplanar=true
    stone.uv1_world_triplanar=true
    stone.uv1_scale=Vector3.ONE*.7
    stone.albedo_color=Color("939488")
    var coping: StandardMaterial3D=stone.duplicate()
    coping.albedo_color=Color("b4b4a5")
    coping.roughness=.82
    for row in segments():
        var group:=Node3D.new()
        group.name=row[0]
        group.set_meta("room_id",row[1])
        root.add_child(group)
        var body:=StaticBody3D.new()
        body.name="PlatformParapet_"+row[0]
        body.collision_layer=1
        body.collision_mask=0
        body.set_meta("platform_finish",true)
        body.set_meta("room_id",row[1])
        body.set_meta("source_id",body.name)
        body.set_meta("surf","stone")
        s.nav_region.add_child(body)
        var at: Vector3=row[2]
        var size: Vector3=row[3]
        _part(group,body,"Wall",at,size,stone)
        var cap_width:=.08 if row[1]!="exterior.front" else .20
        var cap_size:=Vector3(size.x if size.x>.2 else cap_width,.06,size.z if size.z>.2 else cap_width)
        var cap_at:=at+Vector3.UP*(size.y*.5+.03)
        if row[0] in ["FrontWest","FrontEast"]:
            cap_size.z-=.03
            cap_at.z-=.015
        _part(group,body,"Coping",cap_at,cap_size,coping)
    return {"root":root,"walls":8,"new_colliders":16,"extended_floor_area":0}
