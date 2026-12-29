extends Node3D
## The existing P6 planter appearance stays identical; only the resource
## identity of ordinary decorative vessel/rim meshes is shared.
const Finish := preload("res://scripts/motel_ring/art_finish.gd")
const Planter := preload("res://scripts/motel_ring/planter_visual.gd")
const Factory := preload("res://scripts/motel_ring/prop_factory.gd")
const SPEC := "res://data/levels/motel_ring/motel.props.json"
var checks := 0
var failures := 0
class Props extends RefCounted:
    var by_id: Dictionary={}
class Host extends Node3D:
    var props:=Props.new()
    func mat(hex: String)->StandardMaterial3D:
        var m:=StandardMaterial3D.new()
        m.albedo_color=Color(hex)
        return m

func check(ok: bool, label: String) -> void:
    checks+=1
    if not ok:
        failures+=1
        printerr("PLANTER_MESH_FAIL ",label)

func build() -> Host:
    var host := Host.new()
    add_child(host)
    var spec: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(SPEC))
    for rec in spec.props:
        if rec.kind!="motel_planter": continue
        var node:=Factory.create(rec.kind,rec.params)
        node.position=Vector3(rec.position[0],rec.position[1],rec.position[2])
        node.rotation.y=deg_to_rad(float(rec.yaw_deg))
        host.add_child(node)
        host.props.by_id[rec.id]=node
    return host

func bytes(mesh: ArrayMesh) -> int:
    var count := 0
    for i in mesh.get_surface_count():
        for array in mesh.surface_get_arrays(i):
            if typeof(array) in [TYPE_PACKED_BYTE_ARRAY,TYPE_PACKED_INT32_ARRAY,TYPE_PACKED_FLOAT32_ARRAY,TYPE_PACKED_VECTOR2_ARRAY,TYPE_PACKED_VECTOR3_ARRAY,TYPE_PACKED_COLOR_ARRAY,TYPE_PACKED_VECTOR4_ARRAY]:
                count+=array.to_byte_array().size()
    return count

func snapshot(host: Host) -> Dictionary:
    var rows := []
    var unique := {}
    var plants := {}
    var total_bytes := 0
    for id in host.props.by_id:
        var node: Node3D=host.props.by_id[id]
        var visual: MeshInstance3D=node.get_node("Visual")
        if not unique.has(visual.mesh):
            unique[visual.mesh]=true
            total_bytes+=bytes(visual.mesh)
        var children := []
        for child in node.get_children():
            if child is MeshInstance3D:
                var arrays := []
                var materials := []
                for surface in child.mesh.get_surface_count():
                    arrays.append(child.mesh.surface_get_arrays(surface))
                    materials.append(child.mesh.surface_get_material(surface))
                children.append([child.name,child.transform,child.mesh.get_aabb(),arrays,materials,child.material_override])
                if child.has_meta("rooted_leaf_count"):
                    plants[child.mesh]=true
            elif child is CollisionShape3D:
                children.append(["CollisionShape3D",child.transform,child.shape.size])
        rows.append([id,node.transform,children])
    # Weak references only: snapshot does not retain the shared vessel.
    var refs := []
    for mesh in unique:
        refs.append(weakref(mesh))
    return {"rows":rows,"unique":unique.size(),"bytes":total_bytes,"plants":plants.size(),"refs":refs}

func alive(refs: Array) -> int:
    var count := 0
    for reference: WeakRef in refs:
        if reference.get_ref()!=null:
            count+=1
    return count

func _ready() -> void:
    var old_rooted:=OS.get_environment("CQB_MOTEL_ROOTED_PLANTERS")
    var old_shared:=OS.get_environment("CQB_MOTEL_SHARED_PLANTER_MESH")
    OS.set_environment("CQB_MOTEL_ROOTED_PLANTERS","1")
    OS.set_environment("CQB_MOTEL_SHARED_PLANTER_MESH","0")
    var baseline := build()
    var source: ArrayMesh=baseline.props.by_id.values()[0].get_node("Visual").mesh
    check(baseline.props.by_id.size()==4,"actual four planter records")
    for node in baseline.props.by_id.values():
        check(node.get_node("Visual").mesh==source,"common original source mesh")
    check(Finish.apply_planters(baseline)==4,"legacy P6 builds")
    var old:=snapshot(baseline)
    check(old.unique==4 and old.plants==8,"original four copies and eight independent plants")
    check(old.bytes>0,"actual mesh array storage")
    baseline.free()
    check(alive(old.refs)==0,"legacy trimmed meshes released")
    OS.set_environment("CQB_MOTEL_SHARED_PLANTER_MESH","1")
    var candidate:=build()
    check(Finish.apply_planters(candidate)==4,"shared P6 builds")
    var next:=snapshot(candidate)
    check(next.unique==1 and next.plants==8,"one shared vessel; plants unchanged in diversity")
    check(next.rows==old.rows,"exact same mesh arrays materials AABB transforms and four original shapes")
    check(next.bytes*4==old.bytes,"one fourth logical unique vessel array bytes")
    check(source.get_surface_count()==3 and source.surface_get_material(2)==MotelRingMaterials.default().fabric_dark,"original source intact")
    var other:=build()
    check(Finish.apply_planters(other)==4,"separate build")
    var other_snapshot:=snapshot(other)
    check(other_snapshot.unique==1 and other_snapshot.refs[0].get_ref()!=next.refs[0].get_ref(),"no cross-scene trim ownership")
    check(other_snapshot.rows==next.rows,"separate builds deterministic")
    other.free()
    check(alive(other_snapshot.refs)==0 and alive(next.refs)==1,"separate scene lifecycle")
    candidate.free()
    check(alive(next.refs)==0,"last scene releases shared vessel")

    # A distinct but valid source handle must never receive the cached trim
    # from another source resource. This covers future authored variations.
    var mixed:=build()
    var first: Node3D=mixed.props.by_id.values()[0]
    var first_visual: MeshInstance3D=first.get_node("Visual")
    var separate_source: ArrayMesh=first_visual.mesh.duplicate()
    first_visual.mesh=separate_source
    check(Finish.apply_planters(mixed)==4,"valid alternate source builds")
    var mixed_snapshot:=snapshot(mixed)
    check(mixed_snapshot.unique==2 and mixed_snapshot.rows==next.rows,"exact source identity gates sharing")
    check(separate_source.get_surface_count()==3,"alternate source intact")
    mixed.free()
    check(alive(mixed_snapshot.refs)==0,"mixed trim releases")
    if old_rooted.is_empty(): OS.unset_environment("CQB_MOTEL_ROOTED_PLANTERS")
    else: OS.set_environment("CQB_MOTEL_ROOTED_PLANTERS",old_rooted)
    if old_shared.is_empty(): OS.unset_environment("CQB_MOTEL_SHARED_PLANTER_MESH")
    else: OS.set_environment("CQB_MOTEL_SHARED_PLANTER_MESH",old_shared)
    print("MOTEL_PLANTER_MESH_EVIDENCE ",JSON.stringify({"old_unique_vessels":old.unique,"new_unique_vessels":next.unique,"old_logical_bytes":old.bytes,"new_logical_bytes":next.bytes,"distinct_plants":next.plants,"retained_after_free":alive(next.refs)}))
    print("MOTEL_PLANTER_MESH_CONTRACT checks=%d failures=%d"%[checks,failures])
    get_tree().quit(0 if failures==0 else 1)
