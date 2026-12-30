extends Node
## Inspect the exact imported prototypes and bound production materials.
const Builder := preload("res://scripts/world/villa_living_builder.gd")
const TARGETS := {
    "coffee_table": [["coffee_table__VL_Walnut", "VL_Walnut", 1.3, 104]],
    "side_table": [["side_table__VL_Walnut", "VL_Walnut", 1.3, 60],
        ["side_table__VL_Stone", "VL_HonedSlab", 3.2, 76]],
    "floor_lamp": [["floor_lamp__VL_FabricOat", "VL_FabricOat", .65, 0]],
}
var checks := 0
var failed := 0

func _ready() -> void:
    _run.call_deferred()

func _ok(condition: bool, label: String) -> void:
    checks += 1
    if not condition:
        failed += 1
        print("VILLA_LATHE_UV_FAIL ", label)

func _mesh_check(mi: MeshInstance3D,row: Array) -> void:
    var a: Array = mi.mesh.surface_get_arrays(0)
    var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
    var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
    var ids := PackedInt32Array()
    if a[Mesh.ARRAY_INDEX] != null: ids = a[Mesh.ARRAY_INDEX]
    if ids.is_empty():
        for i in pos.size(): ids.append(i)
    var collapsed := 0
    var seams := 0
    var cap_count := 0
    var cap_error := 0.0
    var physical_degenerate := 0
    for i in range(0,ids.size(),3):
        var j := ids[i]
        var k := ids[i+1]
        var l := ids[i+2]
        var x := pos[k] - pos[j]
        var y := pos[l] - pos[j]
        if x.cross(y).length_squared() < 1e-15:
            physical_degenerate += 1
            continue
        if absf((uv[k]-uv[j]).cross(uv[l]-uv[j])) < 1e-10:
            collapsed += 1
        var cap := absf(x.y) < .0000001 and absf(y.y) < .0000001
        if cap:
            cap_count += 1
            cap_error = maxf(cap_error,absf((uv[k]-uv[j]).length()-x.length()/float(row[2])))
            cap_error = maxf(cap_error,absf((uv[l]-uv[j]).length()-y.length()/float(row[2])))
        elif maxf(uv[j].x,maxf(uv[k].x,uv[l].x))-minf(uv[j].x,minf(uv[k].x,uv[l].x)) > .5:
            seams += 1
    var label := str(row[0])
    _ok(collapsed == 0 and physical_degenerate == 0,label + ": no collapsed UV or geometric face")
    _ok(seams == 0,label + ": no single side triangle spans half the texture around the seam")
    _ok(cap_count == int(row[3]) and cap_error < .0001,label + ": planar caps at the source metre scale")
    var m := mi.get_active_material(0) as StandardMaterial3D
    _ok(m != null and m.resource_name == str(row[1]) and m.albedo_texture != null and
        m.roughness_texture != null and m.texture_repeat,label + ": complete actual repeating PBR material")
    print("VILLA_LATHE_UV ",label," triangles=",ids.size()/3," caps=",cap_count,
        " uv_collapsed=",collapsed," wide_seams=",seams," cap_metric_error=",cap_error)

func _run() -> void:
    var spec := Builder._json(Builder.SPEC)
    var assets := Builder._resources(spec)
    _ok(assets.ok,"real imported manifest and all assets")
    if not assets.ok:
        print(assets)
        get_tree().quit(1)
        return
    var registry := Builder._materials(assets.scenes, spec.material_bindings)
    _ok(registry.ok,"real shared Villa materials")
    if not registry.ok:
        print(registry)
        get_tree().quit(1)
        return
    var args := OS.get_cmdline_user_args()
    for key: String in TARGETS:
        var placements := 0
        for row in spec.instances:
            if row.asset==key: placements += 1
        _ok(placements > 0,key + ": production placements exist")
        var item: Node3D = assets.scenes[key].instantiate()
        add_child(item)
        var before := Builder.geometry_statistics(item)
        Builder._apply_materials(item,registry.shared,{})
        _ok(Builder.geometry_statistics(item)==before,key + ": unchanged mesh and triangle totals under material binding")
        for row: Array in TARGETS[key]:
            var mi := item.find_child(row[0],true,false) as MeshInstance3D
            _ok(mi != null,row[0] + ": actual named mesh")
            if mi != null: _mesh_check(mi,row)
        print("VILLA_LATHE_PLACEMENTS ",key," count=",placements," geometry=",before)
        if args.size()==1:
            var doc := GLTFDocument.new()
            var state := GLTFState.new()
            var err := doc.append_from_scene(item,state)
            if err==OK:err=doc.write_to_filesystem(state,args[0].path_join(key+".glb"))
            if err!=OK:
                push_error("review export failed " + error_string(err))
                failed+=1
        item.free()
    print("[VILLA-LATHE-UV] checks=%d failed=%d"%[checks,failed])
    get_tree().quit(1 if failed else 0)
