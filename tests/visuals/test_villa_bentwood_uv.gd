extends Node
## Verify the real imported dining chair's isolated curved plywood back.
const Builder := preload("res://scripts/world/villa_living_builder.gd")
const TILE := 1.3
var checks := 0
var failed := 0

func _ready() -> void:
    _run.call_deferred()

func _ok(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("BENTWOOD_FAIL ", label)

func _root(parents: Dictionary, key: Vector3i) -> Vector3i:
    while parents[key] != key:
        parents[key] = parents[parents[key]]
        key = parents[key]
    return key

func _check_back(mi: MeshInstance3D) -> void:
    var arrays: Array = mi.mesh.surface_get_arrays(0)
    var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
    var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    var world := PackedVector3Array()
    var keys: Array[Vector3i] = []
    var parents := {}
    for p in positions:
        var w := mi.global_transform * p
        world.append(w)
        var key := Vector3i(round(w.x * 100000.0), round(w.y * 100000.0), round(w.z * 100000.0))
        keys.append(key)
        parents[key] = key
    for i in range(0, indices.size(), 3):
        var k := keys[indices[i]]
        for j in [1, 2]:
            parents[_root(parents,keys[indices[i+j]])] = _root(parents,k)
    var groups := {}
    for i in range(0,indices.size(),3):
        var r := _root(parents,keys[indices[i]])
        if not groups.has(r): groups[r] = []
        groups[r].append(i)
    var target: Array = []
    for group: Array in groups.values():
        if group.size() == 864:
            _ok(target.is_empty(),"unique curved plywood component")
            target = group
    _ok(target.size() == 864,"all 864 native back triangles found")
    if target.is_empty(): return
    var collapsed := 0
    var metric_low := 0
    var vertices := {}
    var low := 999.0
    var high := 0.0
    var xmin := INF
    var xmax := -INF
    for i: int in target:
        var a := indices[i]
        var b := indices[i+1]
        var c := indices[i+2]
        for j in [a,b,c]:
            vertices[keys[j]] = true
            xmin = minf(xmin,world[j].x)
            xmax = maxf(xmax,world[j].x)
        var physical := (world[b]-world[a]).cross(world[c]-world[a]).length()
        var area := absf((uvs[b]-uvs[a]).cross(uvs[c]-uvs[a]))
        if physical < 1e-9:
            _ok(false,"nonzero physical triangle")
            continue
        if area < 1e-10: collapsed += 1
        var ratio := area * TILE * TILE / physical
        low = minf(low,ratio)
        high = maxf(high,ratio)
        if ratio < .35: metric_low += 1
    _ok(vertices.size()==434,"original curved back welded vertex count")
    _ok(xmin<-.26 and xmax>.26,"same curved back extent")
    _ok(collapsed==0,"no collapsed UV triangles")
    _ok(metric_low==0 and low>.35 and high<1.7,"all UV surface-area ratios retain reasonable physical density")
    var material := mi.get_active_material(0) as StandardMaterial3D
    _ok(material!=null and material.resource_name=="VL_Walnut" and material.albedo_texture!=null and material.normal_texture!=null and material.roughness_texture!=null,"actual bound walnut PBR material")
    print("BENTWOOD native vertices=",vertices.size()," triangles=",target.size()," collapsed=",collapsed," area_ratio_low=",low," high=",high," triangles_below_.35=",metric_low)

func _run() -> void:
    var spec := Builder._json(Builder.SPEC)
    var assets := Builder._resources(spec)
    _ok(assets.ok,"actual production asset manifest")
    if not assets.ok:
        get_tree().quit(1)
        return
    var registry := Builder._materials(assets.scenes,spec.material_bindings)
    _ok(registry.ok,"actual production material binding")
    if not registry.ok:
        get_tree().quit(1)
        return
    var count := 0
    for row in spec.instances:
        if row.asset=="dining_chair": count+=1
    _ok(count==6,"six real dining chair instances")
    var chair: Node3D = assets.scenes["dining_chair"].instantiate()
    add_child(chair)
    var geometry := Builder.geometry_statistics(chair)
    Builder._apply_materials(chair,registry.shared,{})
    _ok(geometry == Builder.geometry_statistics(chair),"actual material binding preserves original geometry")
    print("BENTWOOD chair geometry=",geometry)
    var walnut := chair.find_child("dining_chair__VL_Walnut",true,false) as MeshInstance3D
    _ok(walnut!=null,"real named walnut mesh")
    if walnut!=null: _check_back(walnut)
    var args := OS.get_cmdline_user_args()
    if args.size()==1:
        var doc := GLTFDocument.new()
        var state := GLTFState.new()
        var err := doc.append_from_scene(chair,state)
        if err==OK: err=doc.write_to_filesystem(state,args[0].path_join("chair.glb"))
        _ok(err==OK,"native full chair GLB export")
    chair.free()
    print("[VILLA-BENTWOOD-UV] checks=%d failed=%d"%[checks,failed])
    get_tree().quit(1 if failed else 0)
