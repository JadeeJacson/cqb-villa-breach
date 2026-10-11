extends SceneTree
## 一次性 API 自查（第二版）：Shape3D 到底有没有 get_aabb、查询参数到底有哪些属性。
## 用法：../engines/godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/probe_api_check2.gd


static func _methods(obj: Object, label: String, needle: String) -> void:
    var out: Array[String] = []
    for m in obj.get_method_list():
        var n := String(m["name"])
        if needle == "" or n.find(needle) >= 0:
            out.append(n)
    print("[M] %s: %s" % [label, ", ".join(out)])


static func _props(obj: Object, label: String) -> void:
    var out: Array[String] = []
    for p in obj.get_property_list():
        out.append(String(p["name"]))
    print("[P] %s: %s" % [label, ", ".join(out)])


func _init() -> void:
    _methods(BoxShape3D.new(), "BoxShape3D.get_aabb?", "aabb")
    _methods(CapsuleShape3D.new(), "CapsuleShape3D", "aabb")
    _props(PhysicsShapeQueryParameters3D.new(), "Query")
    _props(NavigationMesh.new(), "NavigationMesh")
    quit(0)
