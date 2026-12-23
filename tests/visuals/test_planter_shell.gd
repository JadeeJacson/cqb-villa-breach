extends SceneTree
## Read the production meshes, not the profile generator. All rim triangles
## must be front-facing and agree with every vertex normal, not just the mean.
const Plant = preload("res://scripts/props/prop_plant.gd")
var checks := 0
var failed := 0

func _initialize() -> void:
    _run.call_deferred()

func _ok(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("PLANTER_SHELL_FAIL ", label)

func _point_key(p: Vector3) -> Vector3i:
    return Vector3i((p * 1000000.0).round())

func _edge_key(a: Vector3i, b: Vector3i) -> String:
    return str(a) + "/" + str(b) if a < b else str(b) + "/" + str(a)

func _inspect(pot: Node3D, label: String) -> void:
    var shell := pot.get_child(0) as MeshInstance3D
    var soil := pot.get_child(1) as MeshInstance3D
    var a := shell.mesh.surface_get_arrays(0)
    var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
    var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
    var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
    var ids := PackedInt32Array()
    if a[Mesh.ARRAY_INDEX] != null: ids = a[Mesh.ARRAY_INDEX]
    if ids.is_empty():
        for i in p.size(): ids.append(i)
    var collapsed := 0
    var reversed := 0
    var tilted := 0
    var min_alignment := 1.0
    var edges := {}
    var points := {}
    var normals_join := true
    var poles_valid := true
    var unit := true
    var uv_valid := true
    var max_u := -1.0
    var min_u := 2.0
    for i in p.size():
        var key := _point_key(p[i])
        unit = unit and absf(n[i].length() - 1.0) < .001
        uv_valid = uv_valid and uv[i].x >= -.00001 and uv[i].x <= 1.00001
        max_u = maxf(max_u, uv[i].x)
        min_u = minf(min_u, uv[i].x)
        if key.x == 0 and key.z == 0:
            poles_valid = poles_valid and n[i].dot(Vector3.DOWN if p[i].y < .001 else Vector3.UP) > .9999
        if points.has(key):
            normals_join = normals_join and (points[key] as Vector3).dot(n[i]) > .9999
        else:
            points[key] = n[i]
    for i in range(0, ids.size(), 3):
        var j := ids[i]
        var k := ids[i+1]
        var l := ids[i+2]
        var front := -(p[k]-p[j]).cross(p[l]-p[j])  # Godot uses clockwise faces
        if front.length_squared() < 1e-16:
            collapsed += 1
            continue
        front = front.normalized()
        var local_min := minf(front.dot(n[j]), minf(front.dot(n[k]), front.dot(n[l])))
        min_alignment = minf(min_alignment, local_min)
        if front.dot(n[j] + n[k] + n[l]) <= 0.0: reversed += 1
        if local_min <= .05: tilted += 1
        for s in 3:
            var edge := _edge_key(_point_key(p[ids[i+s]]), _point_key(p[ids[i+(s+1)%3]]))
            edges[edge] = int(edges.get(edge, 0)) + 1
    _ok(collapsed == 0, label + ": no zero-area pole triangles")
    _ok(reversed == 0 and tilted == 0, label + ": all faces and all vertex normals agree")
    _ok(edges.values().all(func(m: int) -> bool: return m == 2), label + ": exactly two incident faces per welded edge")
    _ok(unit and poles_valid and normals_join, label + ": smooth unit normals, including seam and poles")
    _ok(uv_valid and min_u < .00001 and max_u > .99999, label + ": exactly one UV revolution")
    _ok(ids.size() / 3 <= 266 and ids.size() / 3 >= 240, label + ": useful shell within existing triangle allowance")

    # Physical directions independent of the triangle/vertex normal agreement.
    # Trace horizontally from the cavity in a middle band of the pot.
    var h := shell.mesh.get_aabb().size.y
    var walls_ok := true
    var min_wall := INF
    for height_fraction in [.14, .46, .76]:
        var hits: Array[Vector2] = []
        var origin := Vector3(0, h * height_fraction, -.011)
        for i in range(0, ids.size(), 3):
            var j := ids[i]
            var k := ids[i+1]
            var l := ids[i+2]
            var hit: Variant = Geometry3D.ray_intersects_triangle(origin, Vector3.RIGHT, p[j],p[k],p[l])
            if hit is Vector3:
                var gn := -(p[k]-p[j]).cross(p[l]-p[j]).normalized()
                hits.append(Vector2(hit.x, gn.x))
        hits.sort_custom(func(x: Vector2,y: Vector2) -> bool: return x.x < y.x)
        if hits.size() != 2:
            walls_ok = false
            continue
        var wall := hits[-1].x - hits[0].x
        min_wall = minf(min_wall, wall)
        walls_ok = walls_ok and wall > .004 and hits[0].y < -.8 and hits[-1].y > .8
    _ok(walls_ok, label + ": lower, middle and upper wall are separated and correctly oriented")
    print("PLANTER_CROSS_SECTION ", label, " minimum_wall_mm=", min_wall * 1000.0)
    _ok(shell.material_override.cull_mode == BaseMaterial3D.CULL_BACK and
        soil.material_override.albedo_texture != null and
        soil.position.y + soil.mesh.get_aabb().size.y * .5 < h - .008,
        label + ": retains single-sided ceramic and soil below the lip")
    print("PLANTER_MESH ", label, " total=", ids.size()/3, " reversed=", reversed,
        " tilted=", tilted, " degenerate=", collapsed, " min_normal_dot=", min_alignment)
    print("PLANTER_UNCHANGED ", label, " soil=", hash(soil.mesh.surface_get_arrays(0)),
        " height=",h," size=",shell.mesh.get_aabb().size,
        " ceramic=", hash(shell.material_override.albedo_texture.get_image().get_data()))

func _run() -> void:
    var factories := [Plant.plant_monstera, Plant.plant_snake, Plant.plant_broadleaf, Plant.plant_hanging, Plant.plant_dead]
    var args := OS.get_cmdline_user_args()
    for factory: Callable in factories:
        for seed_value in [631, 1483]:
            var label := str(factory.get_method()) + "/" + str(seed_value)
            var plant: Node3D = factory.call({"seed":seed_value,"amp":0.0})
            var pot := plant.get_child(3 if factory.get_method() == &"plant_hanging" else 0) as Node3D
            _inspect(pot,label)
            if args.size() == 1 and seed_value == 631:
                # Export the exact ceramic/soil subtree in local pot space.
                var review := Node3D.new()
                review.name = "PlanterReview"
                var copy := pot.duplicate() as Node3D
                copy.transform = Transform3D.IDENTITY
                review.add_child(copy)
                var doc := GLTFDocument.new()
                var state := GLTFState.new()
                var err := doc.append_from_scene(review, state)
                if err == OK: err = doc.write_to_filesystem(state, args[0].path_join(str(factory.get_method()) + ".glb"))
                if err != OK:
                    push_error("Planter export failed: " + str(err))
                    failed += 1
                review.free()
            plant.free()
    print("[PLANTER-SHELL] checks=%d failed=%d" % [checks,failed])
    quit(1 if failed else 0)
