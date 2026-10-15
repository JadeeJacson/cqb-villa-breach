extends Node3D
const Asset = preload("res://scripts/weapons/labs/carbine_asset.gd")
var checks := 0
var failures: Array[String] = []
func check(good: bool, label: String) -> void:
    checks += 1
    if not good:
        failures.append(label)
        print("FAIL: " + label)

func _ready() -> void:
    var contract: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Asset.CONTRACT))
    var loaded := Asset.instantiate_checked()
    check(loaded["root"] != null and loaded["failures"].is_empty(), "load validated native glTF")
    if loaded["root"] == null:
        finish()
        return
    var root: Node3D = loaded["root"]
    add_child(root)
    check(root.transform.is_equal_approx(Transform3D.IDENTITY), "import root identity")
    var body := Asset.find_named(root, "WPN_Body")
    var magazine := Asset.find_named(root, "WPN_Magazine")
    check(body.get_parent() == magazine.get_parent(), "two independent sibling parts")
    for label: String in contract["anchors"]:
        var node := Asset.find_named(root, label)
        check(node != null, "exported readable anchor " + label)
        check(node != null and node.position.distance_to(Asset.vec(contract["anchors"][label]["position"])) < 0.00001, "anchor exact transform " + label)
    var meshes: Array[MeshInstance3D] = []
    Asset.collect_meshes(root, meshes)
    var triangles := 0
    var material_names: Dictionary = {}
    var part_bounds: Dictionary = {}
    for mesh in meshes:
        check(mesh.mesh is ArrayMesh, "native imported ArrayMesh " + mesh.name)
        for surface in mesh.mesh.get_surface_count():
            var arrays := mesh.mesh.surface_get_arrays(surface)
            var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
            var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
            var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
            triangles += indices.size() / 3
            check(vertices.size() > 0 and normals.size() == vertices.size(), "normal coverage " + mesh.name)
            var valid := true
            for normal in normals:
                if not normal.is_finite() or absf(normal.length() - 1.0) > 0.001:
                    valid = false
            check(valid, "finite unit normals " + mesh.name)
            var material := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
            check(material != null and material.albedo_color.a == 1.0, "opaque native material " + mesh.name)
            if material != null:
                material_names[String(material.resource_name)] = true
            var part := String(mesh.get_parent().name)
            for vertex in vertices:
                var point: Vector3 = root.global_transform.affine_inverse() * (mesh.global_transform * vertex)
                if not part_bounds.has(part):
                    part_bounds[part] = AABB(point, Vector3.ZERO)
                else:
                    part_bounds[part] = (part_bounds[part] as AABB).expand(point)
    check(triangles == int(contract["triangles"]), "native triangle count")
    check(triangles <= 18000, "study triangle budget 18000; not FPS acceptance")
    check(material_names.size() == 5, "five exported PBR materials")
    var serialized: Dictionary = {}
    for part: String in part_bounds:
        var bounds: AABB = part_bounds[part]
        serialized[part] = {"min": [bounds.position.x,bounds.position.y,bounds.position.z], "size": [bounds.size.x,bounds.size.y,bounds.size.z]}
        check(bounds.size.x > 0.03 and bounds.size.x < 0.09, "part width in metres " + part)
    var original := magazine.transform
    var grip := Asset.find_named(root, "WPN_MagazineGrip")
    var before := grip.global_position
    for i in range(12):
        magazine.transform = original
        magazine.position += Vector3.DOWN * (float(i) / 11.0) * 0.22
        check(grip.global_position.distance_to(before + Vector3.DOWN * (float(i) / 11.0) * 0.22) < 0.00001, "magazine grip follows pull sample %d" % i)
        check(body.transform.is_equal_approx(Transform3D.IDENTITY), "body stationary sample %d" % i)
    check(magazine.position.distance_to(Asset.find_named(root, "WPN_MagazineOut").position) < 0.00001, "pull endpoint matches saved anchor")
    magazine.transform = original
    check(Asset.validate(root, contract).is_empty(), "reseat returns exact contract")
    var bad := root.duplicate() as Node3D
    Asset.find_named(bad,"WPN_MagazineGrip").free()
    check(not Asset.validate(bad,contract).is_empty(), "negative missing exported anchor rejected")
    bad.free()
    bad = root.duplicate() as Node3D
    Asset.find_named(bad,"WPN_Grip_R").position.x += 0.01
    check(not Asset.validate(bad,contract).is_empty(), "negative changed grip rejected")
    bad.free()
    bad = root.duplicate() as Node3D
    var bad_mag := Asset.find_named(bad,"WPN_Magazine")
    bad_mag.owner = null
    bad_mag.get_parent().remove_child(bad_mag)
    Asset.find_named(bad,"WPN_Body").add_child(bad_mag)
    check(not Asset.validate(bad,contract).is_empty(), "negative welded hierarchy rejected")
    bad.free()
    check(Asset.instantiate_checked("res://missing_required_weapon.gltf")["root"] == null, "negative missing model refused without fallback")
    var report := {"engine":Engine.get_version_info()["string"],"checks":checks,"failures":failures,"triangles":triangles,"meshes":meshes.size(),"material_names":material_names.keys(),"native_bounds":serialized}
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--report="):
            var file := FileAccess.open(arg.trim_prefix("--report="),FileAccess.WRITE)
            file.store_string(JSON.stringify(report,"  ")+"\n")
    finish()
func finish() -> void:
    print("CARBINE_ASSET_DONE checks=%d failures=%d" % [checks,failures.size()])
    get_tree().quit(0 if failures.is_empty() else 1)
