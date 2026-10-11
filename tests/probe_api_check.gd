extends SceneTree
## 一次性 API 自查：审计探针要用的那些方法/属性到底有没有（照文档猜会烧一整轮，见项目记忆）。
## 用法：../engines/godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/probe_api_check.gd


static func _dump(label: String, obj: Object, names: Array) -> void:
    var have: Array[String] = []
    var missing: Array[String] = []
    for m in names:
        if obj.has_method(String(m)):
            have.append(String(m))
        else:
            missing.append(String(m))
    print("[API] %s 方法 有=[%s] 无=[%s]" % [label, ", ".join(have), ", ".join(missing)])
    var plist: Array = obj.get_property_list()
    var props: Array[String] = []
    var pmiss: Array[String] = []
    for p in names:
        var found := false
        for pi in plist:
            if String(pi["name"]) == String(p):
                found = true
                break
        if found:
            props.append(String(p))
        else:
            pmiss.append(String(p))
    print("[API] %s 属性 有=[%s] 无=[%s]" % [label, ", ".join(props), ", ".join(pmiss)])


func _init() -> void:
    _dump("NavigationMesh", NavigationMesh.new(), [
        "get_vertices", "get_polygon_count", "get_polygon", "get_outline",
        "get_outline_polygon", "get_outline_polygon_count"])
    _dump("CollisionShape3D", CollisionShape3D.new(), [
        "get_aabb", "get_global_aabb", "get_shape", "shape", "global_position"])
    _dump("Shape3D", BoxShape3D.new(), ["get_aabb", "size"])
    _dump("CapsuleShape3D", CapsuleShape3D.new(), ["radius", "height", "get_aabb"])
    _dump("Query", PhysicsShapeQueryParameters3D.new(), [
        "shape", "transform", "collision_mask", "exclude", "collide_with_bodies",
        "collide_with_areas", "recover_from_collision", "hit_from_inside", "margin"])
    _dump("Ray", PhysicsRayQueryParameters3D.new(), [
        "from", "to", "collision_mask", "exclude", "collide_with_bodies",
        "collide_with_areas", "hit_from_inside"])
    _dump("NavRegion", NavigationRegion3D.new(), [
        "bake_navigation_mesh", "get_navigation_mesh", "navigation_mesh",
        "is_baking", "get_navigation_map"])
    _dump("Body", StaticBody3D.new(), ["get_rid", "collision_layer", "collision_mask"])
    _dump("Door", preload("res://scripts/world/door.gd").new(), [
        "opening_center", "side_of", "tip_world", "_width", "_base_rot", "_open_sign"])
    quit(0)
