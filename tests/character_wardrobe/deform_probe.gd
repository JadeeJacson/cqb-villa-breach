extends Node
const Actor = preload("res://scripts/characters/wardrobe/character_wardrobe_study.gd")
var checks := 0
var failures := 0
func check(label: String, ok: bool) -> void:
    checks += 1
    failures += 0 if ok else 1
    print("%s %s" % ["PASS" if ok else "FAIL", label])
func _ready() -> void:
    call_deferred("probe")
func skin_vertices(mesh: MeshInstance3D, sk: Skeleton3D, arrays: Array) -> PackedVector3Array:
    var transforms: Array[Transform3D] = []
    for i in mesh.skin.get_bind_count():
        var bone_name := mesh.skin.get_bind_name(i)
        var bone := sk.find_bone(bone_name) if not bone_name.is_empty() else mesh.skin.get_bind_bone(i)
        transforms.append(sk.global_transform * sk.get_bone_global_pose(bone) * mesh.skin.get_bind_pose(i))
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
    var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
    var influences := weights.size() / vertices.size()
    var result := PackedVector3Array()
    result.resize(vertices.size())
    for i in vertices.size():
        var point := Vector3.ZERO
        for j in influences:
            var k := i * influences + j
            point += (transforms[joints[k]] * vertices[i]) * weights[k]
        result[i] = point
    return result
func position_key(point: Vector3) -> Vector3i:
    return Vector3i(roundi(point.x * 100000), roundi(point.y * 100000), roundi(point.z * 100000))
func create_actor() -> Node3D:
    return Actor.new()
func probe() -> void:
    var actor := create_actor()
    add_child(actor)
    check("isolated garment actor loads", actor.load_failure.is_empty())
    if not actor.load_failure.is_empty():
        finish()
        return
    var entries: Array[Dictionary] = []
    var seam_maps: Array[Dictionary] = []
    for mesh: MeshInstance3D in actor.meshes:
        if not (String(mesh.name).begins_with("Combat_Shirt") or String(mesh.name).begins_with("Combat_Trousers") or String(mesh.name).begins_with("Garment_Edge")):
            continue
        var arrays := mesh.mesh.surface_get_arrays(0)
        var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
        var skin_weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
        check(String(mesh.name)+" actually imports eight skin influences",skin_weights.size()==vertices.size()*8)
        var fabric := mesh.get_active_material(0) as StandardMaterial3D
        check(String(mesh.name)+" keeps fabric PBR",fabric != null and fabric.normal_enabled and fabric.metallic==0.0 and fabric.metallic_specular<=0.16)
        var edges := PackedInt32Array()
        var lengths := PackedFloat32Array()
        for i in range(0, indices.size(), 3):
            for j in 3:
                var a := indices[i + j]
                var b := indices[i + (j + 1) % 3]
                var length := vertices[a].distance_to(vertices[b])
                if length > 0.0002:
                    edges.append(a)
                    edges.append(b)
                    lengths.append(length)
        var map := {}
        for i in vertices.size(): map[position_key(vertices[i])] = i
        entries.append({"mesh":mesh,"arrays":arrays,"edges":edges,"lengths":lengths,"map":map})
        if String(mesh.name).begins_with("Combat_Shirt"): seam_maps.append({"entry":entries.size()-1,"map":map})
    check("all four actual garment meshes tested", entries.size() == 4)
    var pairs: Array[Vector2i] = []
    if seam_maps.size() == 2:
        for key in seam_maps[0]["map"]:
            if seam_maps[1]["map"].has(key): pairs.append(Vector2i(seam_maps[0]["map"][key],seam_maps[1]["map"][key]))
    check("shirt panels share real seam vertices", pairs.size() >= 8)
    for clip in ["ready_idle","aim_idle","crouch_ready","walk_ready","crouch_walk","kneel_hands_up","cuffed_idle","look_scan"]:
        var duration: float = actor.animation_player.get_animation(clip).length
        for fraction in [0.0, 0.33, 0.67]:
            actor.play_study_clip(clip,0.0)
            actor.animation_player.seek(duration * fraction,true)
            actor.animation_player.pause()
            actor.skeleton.force_update_all_bone_transforms()
            var posed: Array[PackedVector3Array] = []
            var finite := true
            var minimum_y := INF
            var maximum_y := -INF
            var max_stretch := 0.0
            for entry in entries:
                var points := skin_vertices(entry["mesh"],actor.skeleton,entry["arrays"])
                posed.append(points)
                for point in points:
                    finite = finite and point.is_finite()
                    minimum_y = minf(minimum_y,point.y)
                    maximum_y = maxf(maximum_y,point.y)
                var edges: PackedInt32Array = entry["edges"]
                var lengths: PackedFloat32Array = entry["lengths"]
                var part_stretch := 0.0
                var part_edge := -1
                for i in lengths.size():
                    var ratio := points[edges[i*2]].distance_to(points[edges[i*2+1]])/lengths[i]
                    if ratio > part_stretch:
                        part_stretch = ratio
                        part_edge = i
                    max_stretch = maxf(max_stretch,ratio)
                if part_stretch >= 3.0:
                    print("STRETCH_DIAG mesh=%s ratio=%.3f edge=%d rest_m=%.6f" % [entry["mesh"].name,part_stretch,part_edge,lengths[part_edge]])
            var seam_gap := 0.0
            if seam_maps.size() == 2:
                for pair in pairs:
                    seam_gap = maxf(seam_gap,posed[seam_maps[0]["entry"]][pair.x].distance_to(posed[seam_maps[1]["entry"]][pair.y]))
            var label := "%s/%.2f" % [clip,fraction]
            print("GARMENT_DEFORM_SAMPLE %s min_y=%.6f max_y=%.6f stretch=%.4f seam_m=%.8f" % [label,minimum_y,maximum_y,max_stretch,seam_gap])
            check(label+" finite skinning",finite)
            check(label+" no ground penetration / exploded bounds",minimum_y>=-0.006 and maximum_y<2.05)
            check(label+" bounded local skin stretch",max_stretch<3.0)
            check(label+" joined shirt seam",seam_gap<0.0001)
    actor.queue_free()
    await get_tree().process_frame
    finish()
func finish() -> void:
    print("GARMENT_DEFORM_DONE checks=%d failures=%d" % [checks,failures])
    get_tree().quit(0 if failures==0 else 1)
