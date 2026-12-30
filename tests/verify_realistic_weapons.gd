extends Node
const Asset = preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
var checks := 0
var failures: Array[String] = []
var summary: Dictionary = {}
func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok: failures.append(label)

func meshes(node: Node) -> Array[MeshInstance3D]:
    var result: Array[MeshInstance3D] = []
    if node is MeshInstance3D: result.append(node)
    for child in node.get_children(): result.append_array(meshes(child))
    return result

func _ready() -> void:
    for family in ["ar","ak","smg","qbz"]:
        var result := Asset.instantiate_checked(family)
        check(result["root"] != null,"load " + family)
        if result["root"] == null:
            failures.append_array(result["failures"])
            continue
        var root: Node3D = result["root"]
        add_child(root)
        var all := meshes(root)
        var triangle_count := 0
        var textured := 0
        var bounds := AABB()
        var initialized := false
        check(all.size() == int(result["contract"]["mesh_count"]),"actual mesh count " + family)
        for instance in all:
            check(instance.mesh is ArrayMesh,"real ArrayMesh " + str(instance.name))
            check(instance.scale.is_equal_approx(Vector3.ONE),"unit scale " + str(instance.name))
            check(instance.get_aabb().size.length() > .0001,"nonempty bounds " + str(instance.name))
            var item := instance.global_transform * instance.get_aabb()
            bounds = bounds.merge(item) if initialized else item
            initialized = true
            for surface in instance.mesh.get_surface_count():
                var arrays := instance.mesh.surface_get_arrays(surface)
                var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
                var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
                var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
                var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
                check(vertices.size() > 0 and normals.size() == vertices.size(),"vertices/normals " + str(instance.name))
                check(uv.size() == vertices.size(),"runtime UV " + str(instance.name))
                var good := true
                for i in vertices.size():
                    if not vertices[i].is_finite() or not normals[i].is_finite() or absf(normals[i].length()-1) > .025 or not uv[i].is_finite(): good = false
                check(good,"finite unit normals " + str(instance.name))
                good = indices.size() > 0 and indices.size()%3 == 0
                for i in range(0,indices.size(),3):
                    var a := indices[i]
                    var b := indices[i+1]
                    var c := indices[i+2]
                    if mini(a,mini(b,c)) < 0 or maxi(a,maxi(b,c)) >= vertices.size():
                        good = false
                    elif (vertices[b]-vertices[a]).cross(vertices[c]-vertices[a]).length() < 1e-12:
                        good = false
                check(good,"indexed nondegenerate triangles " + str(instance.name))
                triangle_count += indices.size()/3
                var material := instance.mesh.surface_get_material(surface)
                check(material is BaseMaterial3D,"runtime PBR " + str(instance.name))
                if material is BaseMaterial3D and material.albedo_texture != null:
                    textured += 1
                    check(material.albedo_texture.get_width() >= 128,"real albedo texture " + str(instance.name))
        check(textured > 10,"textured surfaces " + family)
        check(triangle_count == int(result["contract"]["triangles"]),"triangle count " + family)
        var length_ok := bounds.size.z > .60 and bounds.size.z < .85 if family == "smg" else bounds.size.z > .75 and bounds.size.z < 1.05
        check(length_ok,"game exterior length " + family)
        if family == "ak":
            var socket := Asset.find_named(root,"WPN_OpticSocket")
            var port := Asset.find_named(root,"WPN_EjectionPort")
            check(socket != null,"AK reusable optic socket")
            check(port != null,"AK casing ejection anchor")
            check(port != null and port.basis.x.is_equal_approx(Vector3.RIGHT),"AK casing direction")
        if family == "smg":
            var socket := Asset.find_named(root,"WPN_OpticSocket")
            var port := Asset.find_named(root,"WPN_EjectionPort")
            var charge := Asset.find_named(root,"WPN_ChargeHandle")
            check(socket != null,"SMG reusable optic socket")
            check(port != null and port.basis.x.is_equal_approx(Vector3.RIGHT),"SMG casing anchor/direction")
            check(charge != null,"SMG visible charge handle")
        # 第一人称 AR 视图把这三件当硬前置（拿不到就整支装配失败回退白盒），
        # 所以新家族必须在素材侧先钉住，别等到导演装配那天才发现少了个节点。
        if family == "qbz":
            var socket := Asset.find_named(root,"WPN_OpticSocket")
            var port := Asset.find_named(root,"WPN_EjectionPort")
            var charge := Asset.find_named(root,"WPN_ChargeHandle")
            var bolt := Asset.find_named(root,"WPN_Bolt")
            check(socket != null,"QBZ reusable optic socket")
            check(port != null and port.basis.x.is_equal_approx(Vector3.RIGHT),"QBZ casing anchor/direction")
            check(charge != null,"QBZ visible charge handle")
            check(bolt != null,"QBZ bolt carrier node")
        var mag := Asset.find_named(root,"WPN_Magazine")
        var body := Asset.find_named(root,"WPN_Body")
        var grip := Asset.find_named(root,"WPN_MagazineGrip")
        var transform := mag.transform
        var before := grip.global_position
        var body_before := body.global_transform
        mag.position += Vector3.DOWN * .24
        check(grip.global_position.is_equal_approx(before + Vector3.DOWN*.24),"mag anchor follows detached geometry " + family)
        check(body.global_transform.is_equal_approx(body_before),"body stays still " + family)
        mag.transform = transform
        check(Asset.validate(root,result["contract"]).is_empty(),"reseat " + family)
        # Negative fixtures on actual loaded nodes, no hardcoded green fallback.
        var hand := Asset.find_named(root,"WPN_Grip_R")
        var saved := hand.position
        hand.position += Vector3(.02,0,0)
        check(not Asset.validate(root,result["contract"]).is_empty(),"reject moved grip " + family)
        hand.position = saved
        var old_name := hand.name
        hand.name = "MissingGrip"
        check(not Asset.validate(root,result["contract"]).is_empty(),"reject missing anchor " + family)
        hand.name = old_name
        var parent := mag.get_parent()
        mag.reparent(body)
        check(not Asset.validate(root,result["contract"]).is_empty(),"reject welded hierarchy " + family)
        mag.reparent(parent)
        check(Asset.validate(root,result["contract"]).is_empty(),"restore real hierarchy " + family)
        summary[family] = {"mesh_count":all.size(),"triangles":triangle_count,"textured_surfaces":textured,"bounds_min":[bounds.position.x,bounds.position.y,bounds.position.z],"bounds_size":[bounds.size.x,bounds.size.y,bounds.size.z]}
        root.free()
    for optic_id in ["none","sq01_frameless","sq02_thinframe"]:
        var configured := Asset.instantiate_checked("ak",Asset.BASE,{"optic":optic_id})
        check(configured.root != null,"AK optic option " + optic_id)
        if configured.root == null:
            failures.append_array(configured.failures)
            continue
        var socket := Asset.find_named(configured.root,"WPN_OpticSocket")
        check(socket != null,"socket retained " + optic_id)
        if optic_id == "none":
            check(configured.optic == null,"no optic selected")
            var embedded := Asset.find_named(configured.root,"ReflexWindowTop")
            check(embedded != null and not embedded.visible,"embedded optic hidden")
        else:
            check(configured.optic != null and configured.optic.get_parent() == socket,"shared optic mounted at socket " + optic_id)
        configured.root.free()
    for optic_id in ["none","sq01_frameless","sq02_thinframe"]:
        var configured := Asset.instantiate_checked("smg",Asset.BASE,{"optic":optic_id})
        check(configured.root != null,"SMG optic option " + optic_id)
        if configured.root == null:
            failures.append_array(configured.failures)
            continue
        var socket := Asset.find_named(configured.root,"WPN_OpticSocket")
        check(socket != null,"SMG socket retained " + optic_id)
        if optic_id == "none":
            check(configured.optic == null,"SMG no optic selected")
        else:
            check(configured.optic != null and configured.optic.get_parent() == socket,"SMG shared optic mounted at socket " + optic_id)
        configured.root.free()
    # QBZ 走的是 AR 视图那条路：嵌入光学、翻 up 瞄具、共享镜座三件事必须互斥得干净，
    # 否则玩家换镜之后枪上会同时挂着两套瞄具。
    for optic_id in ["none","embedded","sq01_frameless"]:
        var configured := Asset.instantiate_checked("qbz",Asset.BASE,{"optic":optic_id})
        check(configured.root != null,"QBZ optic option " + optic_id)
        if configured.root == null:
            failures.append_array(configured.failures)
            continue
        var blade := Asset.find_named(configured.root,"RearApertureBlade")
        var housing := Asset.find_named(configured.root,"OpticHousing")
        var mechanical: bool = optic_id in ["none","embedded"]
        check(blade != null and blade.visible == mechanical,"QBZ flip-up rear sight with " + optic_id)
        check(housing != null and housing.visible == (optic_id == "embedded"),"QBZ embedded housing with " + optic_id)
        if optic_id == "none":
            check(configured.optic == null,"QBZ no optic selected")
        elif optic_id == "sq01_frameless":
            var socket := Asset.find_named(configured.root,"WPN_OpticSocket")
            check(socket != null and configured.optic != null and configured.optic.get_parent() == socket,"QBZ shared optic seated")
        configured.root.free()
    check(Asset.instantiate_checked("unknown")["root"] == null,"reject unknown family")
    check(Asset.instantiate_checked("ar","res://missing_art")["root"] == null,"reject missing assets without fallback")
    # Actual UI scene and real Input propagation. No character or production state.
    var lab = load("res://scenes/labs/realistic_weapon_lab.tscn").instantiate()
    add_child(lab)
    await get_tree().process_frame
    for key in [KEY_K,KEY_A]:
        press(key)
        await get_tree().process_frame
        check(lab.family == ("ak" if key == KEY_K else "ar"),"keyboard family")
        for pair in [[KEY_1,"side"],[KEY_2,"left"],[KEY_3,"top"],[KEY_4,"detail"],[KEY_5,"hero"],[KEY_6,"well"]]:
            press(pair[0])
            await get_tree().process_frame
            check(lab.view_name == pair[1],"keyboard view " + str(pair[1]))
        var start: Vector3 = lab.magazine.position
        press(KEY_M)
        await get_tree().process_frame
        check(lab.out and lab.magazine.position.is_equal_approx(start+Vector3.DOWN*.24),"keyboard detach")
        press(KEY_R)
        await get_tree().process_frame
        check(not lab.out and lab.magazine.position.is_equal_approx(start),"keyboard reset")
        press(KEY_SPACE)
        await get_tree().create_timer(.15).timeout
        check(lab.moving and lab.magazine.position.y < start.y,"real process separation motion")
        press(KEY_R)
        await get_tree().process_frame
    lab.free()
    var report := {"checks":checks,"failures":failures,"assets":summary,"engine":Engine.get_version_info().string,"scope":"independent asset and preview only; not production or human reload"}
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--report="):
            var f := FileAccess.open(arg.trim_prefix("--report="),FileAccess.WRITE)
            f.store_string(JSON.stringify(report,"  "))
    print("REALISTIC_WEAPONS_DONE checks=%d failures=%d" % [checks,failures.size()])
    for message in failures: print("FAIL " + message)
    get_tree().quit(0 if failures.is_empty() else 1)

func press(key: Key) -> void:
    var event := InputEventKey.new()
    event.keycode = key
    event.pressed = true
    Input.parse_input_event(event)
