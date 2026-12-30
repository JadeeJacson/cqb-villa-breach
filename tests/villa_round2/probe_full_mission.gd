extends Node3D
const B=preload("res://scripts/world/villa_exterior_builder.gd")
const D=preload("res://scripts/world/level_definition.gd")
func _ready() -> void:_run.call_deferred()
func _run() -> void:
    var s: Dictionary=B.create(self)
    if not s.ok:print(s);AudioManager.request_quit(1);return
    var n: Dictionary=await B.bake(s.root)
    if not n.ready:print(n);AudioManager.request_quit(1);return
    var rows: Array=[]
    for id in s.definition.anchors:
        var a: Dictionary=s.definition.anchors[id]
        var at: Vector3=D.vec3(a.position)+Vector3.UP*.03
        var cap:=CapsuleShape3D.new();cap.height=1.8;cap.radius=.34
        var q:=PhysicsShapeQueryParameters3D.new();q.shape=cap;q.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*.9);q.collision_mask=1|4
        var hits:=get_world_3d().direct_space_state.intersect_shape(q,1)
        var snap:=NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map,at)
        rows.append({"id":id,"room":a.room,"position":a.position,"occupied":not hits.is_empty(),"snap":str(snap),"gap":snap.distance_to(at)})
    print("[ANCHORS] ",JSON.stringify(rows))
    print("[ROUTES] ",JSON.stringify(s.definition.data.routes))
    s.root.free();AudioManager.request_quit()
