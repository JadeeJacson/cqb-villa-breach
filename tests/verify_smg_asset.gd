extends SceneTree
const Asset = preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
const Adapter = preload("res://scripts/fps/smg/fps_smg_asset_adapter.gd")
var checks := 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures.append(label)

func collect_meshes(node: Node) -> Array[MeshInstance3D]:
    var out: Array[MeshInstance3D] = []
    if node is MeshInstance3D:
        out.append(node)
    for child in node.get_children():
        out.append_array(collect_meshes(child))
    return out

func _initialize() -> void:
    var result := Asset.instantiate_checked("smg",Asset.BASE,{"optic":"none"})
    check(result.root != null,"SMG loads without fallback")
    if result.root == null:
        failures.append_array(result.failures)
        finish()
        return
    var model: Node3D = result.root
    root.add_child(model)
    check(model.transform.is_equal_approx(Transform3D.IDENTITY),"identity root")
    check(Asset.validate(model,result.contract).is_empty(),"contract validates")
    check(Adapter.validate_view_asset(model).is_empty(),"first-person anchors complete")
    var mesh_count := 0
    var triangles := 0
    var textured := 0
    for instance in collect_meshes(model):
        mesh_count += 1
        check(instance.scale.is_equal_approx(Vector3.ONE),"unit mesh scale " + str(instance.name))
        check(instance.get_aabb().size.length() > 0.0001,"nonempty mesh " + str(instance.name))
        for surface in instance.mesh.get_surface_count():
            var arrays := instance.mesh.surface_get_arrays(surface)
            var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
            var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
            var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
            var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
            check(vertices.size() > 0 and normals.size() == vertices.size(),"normals " + str(instance.name))
            check(uv.size() == vertices.size(),"UV " + str(instance.name))
            var good := indices.size() > 0 and indices.size() % 3 == 0
            for i in range(0,indices.size(),3):
                var a := indices[i]; var b := indices[i+1]; var c := indices[i+2]
                if mini(a,mini(b,c)) < 0 or maxi(a,maxi(b,c)) >= vertices.size() or (vertices[b]-vertices[a]).cross(vertices[c]-vertices[a]).length() < 1e-12:
                    good = false
            check(good,"indexed nondegenerate triangles " + str(instance.name))
            triangles += indices.size()/3
            var material := instance.mesh.surface_get_material(surface)
            check(material is BaseMaterial3D,"PBR material " + str(instance.name))
            if material is BaseMaterial3D and material.albedo_texture != null:
                textured += 1
    check(mesh_count == int(result.contract.mesh_count),"mesh count")
    check(triangles == int(result.contract.triangles),"triangle count")
    check(textured >= 10,"textured surfaces")
    var port := Asset.find_named(model,"WPN_EjectionPort")
    check(port != null and port.basis.x.is_equal_approx(Vector3.RIGHT),"ejection local +X")
    var magazine := Asset.find_named(model,"WPN_Magazine")
    var grip := Asset.find_named(model,"WPN_MagazineGrip")
    var before := magazine.transform * grip.position
    magazine.position += Vector3.DOWN * .25
    check((magazine.transform * grip.position).is_equal_approx(before + Vector3.DOWN*.25),"detached magazine follows semantic root")
    magazine.position += Vector3.UP * .25
    check(Asset.validate(model,result.contract).is_empty(),"magazine reseats")
    var muzzle := Asset.find_named(model,"WPN_Muzzle")
    var saved := muzzle.position
    muzzle.position += Vector3(0,0,.02)
    check(not Asset.validate(model,result.contract).is_empty(),"reject moved muzzle")
    muzzle.position = saved
    check(Asset.set_optic(model,"unknown").failures.size() == 1,"reject unknown optic")
    check(Asset.set_optic(model,"none").failures.is_empty(),"supports no optic")
    var profile := Adapter.profile()
    check(profile.id == "smg" and is_equal_approx(float(profile.fire_interval),.075),"SMG fire cadence profile")
    check(profile.reload_tac.commit == "mag_seat","tactical reload commit")
    check(profile.reload_empty.markers.has("charge_handle"),"empty reload charge handle")
    check(float(profile.view_fov) == 72.0 and float(profile.eye_relief_m) == .120,"SMG view calibration data")
    model.free()
    finish()

func finish() -> void:
    print("SMG_ASSET_DONE checks=%d failures=%d" % [checks,failures.size()])
    for failure in failures:
        print("FAIL " + failure)
    quit(0 if failures.is_empty() else 1)
