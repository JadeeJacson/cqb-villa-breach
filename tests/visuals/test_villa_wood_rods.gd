extends Node
## The actual decorative furniture walnut rods should use the authored metre scale.
const Builder := preload("res://scripts/world/villa_living_builder.gd")
const EXPECTED := {"armchair":[6,360,1],"dining_chair":[6,328,6]}
const TILE := 1.3
var checks := 0
var failed := 0

func _ready() -> void:
    _run.call_deferred()

func _ok(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("WOOD_ROD_FAIL ", label)

func _root(parents: Dictionary, key: Vector3i) -> Vector3i:
    while parents[key] != key:
        parents[key] = parents[parents[key]]
        key = parents[key]
    return key

func _check_rods(mi: MeshInstance3D, asset: String, expected: Array) -> void:
    var arrays: Array = mi.mesh.surface_get_arrays(0)
    var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
    var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    var keys: Array[Vector3i] = []
    var parents := {}
    for p in positions:
        var key := Vector3i(round(p.x * 100000.0),round(p.y * 100000.0),round(p.z * 100000.0))
        keys.append(key)
        parents[key] = key
    for i in range(0,indices.size(),3):
        var k := keys[indices[i]]
        for j in [1,2]:
            parents[_root(parents,keys[indices[i+j]])] = _root(parents,k)
    var groups := {}
    for i in range(0,indices.size(),3):
        var r := _root(parents,keys[indices[i]])
        if not groups.has(r): groups[r]=[]
        groups[r].append(i)
    var count := 0
    var tris := 0
    var out_of_range := 0
    var minimum := INF
    var maximum := 0.0
    for group: Array in groups.values():
        # 12- and 16-sector original cylinders (2N side and 2(N-2) cap triangles).
        if group.size() not in [44,60]: continue
        var corners := {}
        for i: int in group:
            for j in [0,1,2]: corners[keys[indices[i+j]]]=true
        if corners.size() != (group.size()+4)/2: continue
        count += 1
        tris += group.size()
        for i: int in group:
            var a := indices[i]
            var b := indices[i+1]
            var c := indices[i+2]
            var physical := (positions[b]-positions[a]).cross(positions[c]-positions[a]).length()
            if physical < 1e-10:
                _ok(false,asset+": nonzero physical triangle")
                continue
            var uv_area := absf((uvs[b]-uvs[a]).cross(uvs[c]-uvs[a]))
            var density := uv_area*TILE*TILE/physical
            minimum = minf(minimum,density)
            maximum = maxf(maximum,density)
            if density<.85 or density>1.15: out_of_range+=1
    _ok(count==expected[0],asset+": all original welded rod components")
    _ok(tris==expected[1],asset+": all original rod triangles")
    _ok(out_of_range==0,asset+": meter scale of caps and sides")
    var material := mi.get_active_material(0) as StandardMaterial3D
    _ok(material!=null and material.resource_name=="VL_Walnut" and material.albedo_texture!=null and material.normal_texture!=null and material.roughness_texture!=null and material.texture_repeat,asset+": complete original repeating walnut PBR")
    print("WOOD_RODS ",asset," rods=",count," triangles=",tris," density_min=",minimum," max=",maximum," outside=",out_of_range)

func _run() -> void:
    var spec := Builder._json(Builder.SPEC)
    var assets := Builder._resources(spec)
    _ok(assets.ok,"real Villa assets")
    if not assets.ok:
        get_tree().quit(1)
        return
    var registry := Builder._materials(assets.scenes,spec.material_bindings)
    _ok(registry.ok,"real Villa shared materials")
    if not registry.ok:
        get_tree().quit(1)
        return
    var args := OS.get_cmdline_user_args()
    for asset: String in EXPECTED:
        var expected: Array=EXPECTED[asset]
        var count:=0
        for row in spec.instances:
            if row.asset==asset: count+=1
        _ok(count==expected[2],asset+": actual production placement count")
        var item: Node3D=assets.scenes[asset].instantiate()
        add_child(item)
        var geometry:=Builder.geometry_statistics(item)
        Builder._apply_materials(item,registry.shared,{})
        _ok(geometry==Builder.geometry_statistics(item),asset+": original geometry under real binding")
        print("WOOD_ROD_GEOMETRY ",asset," ",geometry)
        var walnut:=item.find_child(asset+"__VL_Walnut",true,false) as MeshInstance3D
        _ok(walnut!=null,asset+": actual walnut mesh")
        if walnut!=null: _check_rods(walnut,asset,expected)
        if args.size()==1:
            var doc:=GLTFDocument.new()
            var state:=GLTFState.new()
            var err:=doc.append_from_scene(item,state)
            if err==OK: err=doc.write_to_filesystem(state,args[0].path_join(asset+".glb"))
            _ok(err==OK,asset+": native GLB export")
        item.free()
    print("[VILLA-WOOD-RODS] checks=%d failed=%d"%[checks,failed])
    get_tree().quit(1 if failed else 0)
