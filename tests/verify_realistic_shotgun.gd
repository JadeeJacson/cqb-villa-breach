extends Node

const Asset := preload("res://scripts/weapons/labs/realistic_shotgun_asset.gd")
const Profile := preload("res://scripts/fps/shotgun/fps_shotgun_profile.gd")

var checks := 0
var failures: Array[String] = []


func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures.append(label)


func meshes(node: Node) -> Array[MeshInstance3D]:
    var result: Array[MeshInstance3D] = []
    if node is MeshInstance3D:
        result.append(node)
    for child in node.get_children():
        result.append_array(meshes(child))
    return result


func _ready() -> void:
    var result := Asset.instantiate_checked()
    check(result["root"] != null, "load shotgun")
    if result["root"] == null:
        failures.append_array(result["failures"])
        _finish()
        return
    var root: Node3D = result["root"]
    add_child(root)
    var contract: Dictionary = result["contract"]
    check(contract["interface_version"] == "realism-shotgun-v1", "versioned interface")
    check(contract["unit"] == "metre", "metre unit")
    check(root.transform.is_equal_approx(Transform3D.IDENTITY), "identity root")
    check(Asset.SharedAsset.find_named(root, "WPN_Magazine") == null, "no false box magazine")
    check(String(contract["capabilities"]["detachable_magazine"]).begins_with("not_applicable"),
            "box magazine not-applicable reason")
    check(contract["loading"]["type"] == "tube_per_shell", "tube loading declared")
    check(contract["loading"]["commit_marker"] == "shell_insert", "per-shell commit declared")
    check(bool(contract["first_person"]["ak_magazine_timeline_forbidden"]), "AK reload explicitly rejected")

    var all := meshes(root)
    var triangle_count := 0
    check(all.size() == int(contract["mesh_count"]), "runtime mesh count")
    for instance in all:
        check(instance.mesh is ArrayMesh, "ArrayMesh " + str(instance.name))
        check(instance.scale.is_equal_approx(Vector3.ONE), "unit mesh scale " + str(instance.name))
        check(instance.get_aabb().size.length() > 0.0001, "nonempty mesh " + str(instance.name))
        for surface in instance.mesh.get_surface_count():
            var arrays := instance.mesh.surface_get_arrays(surface)
            var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
            var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
            var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
            var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
            check(vertices.size() > 0 and normals.size() == vertices.size(),
                    "vertices/normals " + str(instance.name))
            check(uv.size() == vertices.size(), "UV " + str(instance.name))
            var good := indices.size() > 0 and indices.size() % 3 == 0
            for i in range(0, indices.size(), 3):
                var a := indices[i]
                var b := indices[i + 1]
                var c := indices[i + 2]
                if mini(a, mini(b, c)) < 0 or maxi(a, maxi(b, c)) >= vertices.size():
                    good = false
                elif (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a]).length() < 1.0e-12:
                    good = false
            check(good, "indexed nondegenerate triangles " + str(instance.name))
            check(instance.mesh.surface_get_material(surface) is BaseMaterial3D,
                    "runtime PBR " + str(instance.name))
            triangle_count += indices.size() / 3
    check(triangle_count == int(contract["triangles"]), "runtime triangle count")

    var muzzle := Asset.SharedAsset.find_named(root, "WPN_Muzzle")
    var port := Asset.SharedAsset.find_named(root, "WPN_EjectionPort")
    var pump := Asset.SharedAsset.find_named(root, "WPN_Pump")
    var bolt := Asset.SharedAsset.find_named(root, "WPN_Bolt")
    check(muzzle != null, "muzzle anchor")
    check(port != null, "ejection anchor")
    check(port != null and port.basis.x.is_equal_approx(Vector3.RIGHT), "ejection local +X")
    check(pump != null and Asset.SharedAsset.find_named(pump, "ART_foreend") != null, "pump owns foreend")
    check(bolt != null and Asset.SharedAsset.find_named(bolt, "ART_bolt") != null, "bolt semantic node")
    var pump_before := pump.position
    pump.position += Vector3(0, 0, 0.105)
    check(Asset.SharedAsset.find_named(pump, "ForeendWalnut").global_position.z > -0.30,
            "foreend follows pump")
    check(muzzle.position.is_equal_approx(_v(contract["anchors"]["WPN_Muzzle"]["position"])),
            "muzzle unaffected by pump")
    pump.position = pump_before
    check(Asset.validate(root, contract).is_empty(), "pump reset validates")

    var grip := Asset.SharedAsset.find_named(root, "WPN_Grip_R")
    var saved := grip.position
    grip.position += Vector3(0.02, 0, 0)
    check(not Asset.validate(root, contract).is_empty(), "reject moved grip")
    grip.position = saved
    var socket := Asset.SharedAsset.find_named(root, "WPN_OpticSocket")
    var socket_name := socket.name
    socket.name = "MissingOpticSocket"
    check(not Asset.validate(root, contract).is_empty(), "reject missing socket")
    var missing_optic := Asset.SharedAsset.set_optic(root, "sq01_frameless")
    check(not missing_optic["failures"].is_empty(), "optic installer rejects missing socket")
    socket.name = socket_name
    check(Asset.validate(root, contract).is_empty(), "restore semantic anchors")
    root.free()

    for optic_id in ["none", "sq01_frameless", "sq02_thinframe"]:
        var configured := Asset.instantiate_checked(Asset.BASE, {"optic": optic_id})
        check(configured["root"] != null, "optic option " + optic_id)
        if configured["root"] == null:
            failures.append_array(configured["failures"])
            continue
        var optic_socket := Asset.SharedAsset.find_named(configured["root"], "WPN_OpticSocket")
        check(optic_socket != null, "socket retained " + optic_id)
        if optic_id == "none":
            check(configured["optic"] == null, "no optic state")
        else:
            check(configured["optic"] != null and configured["optic"].get_parent() == optic_socket,
                    "shared optic identity mount " + optic_id)
            check(configured["optic"].transform.is_equal_approx(Transform3D.IDENTITY),
                    "identity optic transform " + optic_id)
        configured["root"].free()

    check(Asset.instantiate_checked("res://missing-shotgun/")["root"] == null,
            "reject missing asset without fallback")
    check(Profile.timeline_failures().is_empty(), "timeline self validation")
    check(Profile.shells_needed(0, 24) == 6, "empty tube loads six")
    check(Profile.shells_needed(4, 1) == 1, "reserve limits shell load")
    check(Profile.shells_needed(6, 24) == 0, "full tube rejects reload")
    check(is_equal_approx(Profile.reload_duration(6, 24), 0.0), "full tube zero duration")
    check(Profile.reload_duration(5, 24) > float(Profile.SHELL_CYCLE["dur"]), "single shell includes enter/exit")
    check(Profile.pump_offset(0.0) == 0.0, "pump starts home")
    check(Profile.pump_offset(float(Profile.PUMP_CYCLE["markers"]["rear"])) >= Profile.PUMP_TRAVEL_M * 0.99,
            "pump reaches rear stop")
    check(Profile.pump_offset(float(Profile.PUMP_CYCLE["dur"])) == 0.0, "pump ends home")
    _finish()


func _v(row: Array) -> Vector3:
    return Vector3(float(row[0]), float(row[1]), float(row[2]))


func _finish() -> void:
    print("REALISTIC_SHOTGUN_DONE checks=%d failures=%d" % [checks, failures.size()])
    for message in failures:
        print("FAIL " + message)
    get_tree().quit(0 if failures.is_empty() else 1)