extends SceneTree
## Inspect the actual swept handle and both sides of the lathed ceramic wall.
const Clutter = preload("res://scripts/props/prop_clutter.gd")
const Furniture = preload("res://scripts/props/prop_furniture.gd")
const Hotel = preload("res://scripts/props/prop_hotel.gd")
const Mall = preload("res://scripts/props/prop_mall.gd")
var checks := 0
var failed := 0

func _initialize() -> void:
    _run.call_deferred()

func _ok(condition: bool, label: String) -> void:
    checks += 1
    if not condition:
        failed += 1
        print("MUG_HANDLE_FAIL ", label)

func _point_key(p: Vector3) -> Vector3i:
    return Vector3i((p * 1000000.0).round())  # weld only numerical duplicates

func _edge_key(a: Vector3i, b: Vector3i) -> String:
    return str(a) + "/" + str(b) if a < b else str(b) + "/" + str(a)

func _boundary(faces: PackedVector3Array) -> Array[Vector3]:
    var counts := {}
    var endpoints := {}
    for i in range(0, faces.size(), 3):
        for side in 3:
            var a := faces[i + side]
            var b := faces[i + (side + 1) % 3]
            var key := _edge_key(_point_key(a), _point_key(b))
            counts[key] = counts.get(key, 0) + 1
            endpoints[key] = [a,b]
    var unique := {}
    for key in counts:
        if counts[key] == 1:
            for p: Vector3 in endpoints[key]:
                unique[_point_key(p)] = p
    var result: Array[Vector3] = []
    for p: Vector3 in unique.values(): result.append(p)
    return result

func _wall(faces: PackedVector3Array, y: float, z: float) -> Vector2:
    var inner := INF
    var outer := -INF
    var start := Vector3(0, y, z)
    for i in range(0, faces.size(), 3):
        var hit: Variant = Geometry3D.ray_intersects_triangle(start, Vector3.RIGHT,
            faces[i], faces[i+1], faces[i+2])
        if hit is Vector3:
            inner = minf(inner, hit.x)
            outer = maxf(outer, hit.x)
    return Vector2(inner, outer)

func _surface_check(part: MeshInstance3D) -> Vector3i:
    var a := part.mesh.surface_get_arrays(0)
    var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
    var nrm: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
    var ids := PackedInt32Array()
    if a[Mesh.ARRAY_INDEX] != null: ids = a[Mesh.ARRAY_INDEX]
    if ids.is_empty():
        for i in pos.size(): ids.append(i)
    var result := Vector3i.ZERO  # clockwise front, reversed, collapsed
    for j in range(0, ids.size(), 3):
        var i0 := ids[j]
        var i1 := ids[j + 1]
        var i2 := ids[j + 2]
        var area := (pos[i1]-pos[i0]).cross(pos[i2]-pos[i0])
        var signed_area := area.dot((nrm[i0] + nrm[i1] + nrm[i2]) / 3.0)
        if signed_area < -1e-9: result.x += 1
        elif signed_area > 1e-9: result.y += 1
        else: result.z += 1
    return result

func _directions(part: MeshInstance3D) -> Array[Vector2]:
    var result: Array[Vector2] = []
    for p in part.mesh.get_faces():
        var v := Vector2(p.x, p.z)
        if v.length() < .030: continue
        v = v.normalized()
        if not result.any(func(other: Vector2) -> bool: return other.dot(v) > .999995):
            result.append(v)
    return result

func _smooth_at_shared_points(part: MeshInstance3D) -> bool:
    var a := part.mesh.surface_get_arrays(0)
    var positions: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
    var seen := {}
    var repeated := 0
    for i in positions.size():
        var point := _point_key(positions[i])
        if seen.has(point):
            if (seen[point] as Vector3).dot(normals[i]) < .9999: return false
            repeated += 1
        else: seen[point] = normals[i]
    return repeated >= 6

func _run() -> void:
    var known_body := PackedVector3Array()
    var known_handle := PackedVector3Array()
    for seed_value in [631, 1187]:
        var mug := Clutter.mug_ceramic({"seed":seed_value})
        root.add_child(mug)
        var body := mug.get_child(0) as MeshInstance3D
        var handle := mug.get_child(2) as MeshInstance3D
        var rim := mug.get_child(3) as MeshInstance3D
        var shell_quality := _surface_check(body)
        var grip_quality := _surface_check(handle)
        var rim_quality := _surface_check(rim)
        _ok(shell_quality.x >= 140 and shell_quality.y == 0, "single-sided ceramic faces match their shading normals")
        _ok(shell_quality.z == 0, "cap poles have no collapsed triangles")
        _ok(grip_quality.y == 0 and grip_quality.z == 0, "visible grip surfaces face out")
        _ok(rim_quality.y == 0 and rim_quality.z == 0, "visible rim faces out")
        var body_dirs := _directions(body)
        var rim_dirs := _directions(rim)
        var aligned := body_dirs.size() >= 12 and body_dirs.size() == rim_dirs.size()
        for dir in rim_dirs:
            aligned = aligned and body_dirs.any(func(v: Vector2) -> bool: return dir.dot(v) > .999995)
        _ok(aligned, "rim follows the body sectors rather than cutting in and out")
        _ok(_smooth_at_shared_points(handle), "continuous ceramic highlight around the swept grip")
        print("MUG_WINDING front/reversed/collapsed shell=%s, rim=%s, grip=%s" % [shell_quality,rim_quality,grip_quality])
        var body_faces := body.mesh.get_faces()
        var grip_faces := handle.mesh.get_faces()
        known_body = body_faces
        known_handle = grip_faces
        var ends := _boundary(grip_faces)
        var counts := [0,0]
        var inset: Array[float] = [INF,INF]
        var cavity: Array[float] = [INF,INF]
        var valid_samples := true
        for p in ends:
            var side := int(p.y >= .050)
            var shell := _wall(body_faces, p.y, p.z)
            valid_samples = valid_samples and is_finite(shell.x) and is_finite(shell.y) and shell.y-shell.x > .002
            counts[side] += 1
            inset[side] = minf(inset[side], shell.y - p.x)
            cavity[side] = minf(cavity[side], p.x - shell.x)
        _ok(mug.get_child_count() == 4, "original four render parts")
        _ok(body.material_override == handle.material_override, "handle and body share the actual glaze")
        _ok(ends.size() >= 8 and counts[0] == counts[1] and counts[0] > 0, "two complete end rings")
        _ok(valid_samples, "rays resolve distinct inner and outer ceramic on both ends")
        for side in 2:
            _ok(inset[side] > .00015, "entire attachment buried under outer wall: " + str(side))
            _ok(cavity[side] > .00015, "attachment stays out of cup interior: " + str(side))
        var nearest := [INF, INF]
        for pt in grip_faces:
            var side := int(pt.y >= .050)
            var current_shell := _wall(body_faces, pt.y, pt.z)
            nearest[side] = minf(nearest[side], pt.x - current_shell.y)
        print("MUG_GEOMETRY nearest_signed_outer_gap_mm=(%.3f,%.3f)" % [nearest[0]*1000,nearest[1]*1000])
        var min_handle_x := INF
        for p in grip_faces:
            if absf(p.y - .051) < .006:
                min_handle_x = minf(min_handle_x, p.x)
        var middle := _wall(body_faces, .051, 0.0)
        _ok(is_finite(min_handle_x) and min_handle_x - middle.y > .018, "open space remains under the grip")
        var same_anchor := mug.transform == Transform3D.IDENTITY and handle.position == Vector3.ZERO
        _ok(same_anchor, "same surface anchor")
        var tris := 0
        for item: MeshInstance3D in mug.get_children():
            tris += item.mesh.get_faces().size() / 3
        _ok(tris <= 520, "within the catalog triangle allowance")
        _ok(mug.find_children("*","CollisionObject3D",true,false).is_empty(), "visual prop has no new collision")
        print("MUG_HANDLE_MEASURE seed=%d rings=%s min_outer_overlap_mm=(%.3f,%.3f) min_inner_clearance_mm=(%.3f,%.3f) grip_gap_mm=%.2f triangles=%d" %
            [seed_value, counts, inset[0]*1000, inset[1]*1000, cavity[0]*1000, cavity[1]*1000,
             (min_handle_x-middle.y)*1000, tris])
        if seed_value == 631 and not OS.get_environment("CQB_MUG_EXPORT_PATH").is_empty():
            var gltf := GLTFDocument.new()
            var state := GLTFState.new()
            var err := gltf.append_from_scene(mug, state)
            if err == OK:
                err = gltf.write_to_filesystem(state, OS.get_environment("CQB_MUG_EXPORT_PATH"))
            if err != OK:
                push_error("Requested mesh export failed: " + error_string(err))
                failed += 1
        mug.free()
    # Verify the unchanged production assemblies actually use the corrected mesh,
    # rather than testing an object that only exists in isolation.
    for row in [[Furniture.table_dining, 2], [Hotel.room_service_tray, 1], [Mall.food_court_table, 1]]:
        var build: Callable = row[0]
        var assembly: Node3D = build.call({})
        var count := 0
        var all_match := true
        for n in assembly.find_children("*", "Node3D", true, false):
            if n.get_child_count() != 4:
                continue
            var shell := n.get_child(0) as MeshInstance3D
            var grip := n.get_child(2) as MeshInstance3D
            if shell == null or grip == null or shell.mesh == null or shell.mesh.get_faces() != known_body:
                continue
            count += 1
            all_match = all_match and grip.mesh.get_faces() == known_handle and grip.material_override == shell.material_override
        _ok(count == int(row[1]), str(build.get_method()) + ": assembled cup count")
        _ok(all_match and count > 0, str(build.get_method()) + ": same real handle and glaze")
        assembly.free()
    print("[MUG-HANDLE] checks=%d failed=%d" % [checks, failed])
    quit(1 if failed else 0)
