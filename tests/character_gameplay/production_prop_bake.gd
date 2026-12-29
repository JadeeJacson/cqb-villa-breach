extends Node3D
## Frozen pre-optimization reference. Full vertex/normal comparison; no physics changes.
var checks := 0
var failures := 0
func expect(ok: bool, label: String) -> void:
    checks += 1
    if not ok: failures += 1; push_error("FAIL " + label)
func _ready() -> void: run.call_deferred()
func run() -> void:
    Effects.level_root = self
    var enemy := Enemy.new(); add_child(enemy); enemy.set_process(false); enemy.set_physics_process(false)
    var rig: Node = enemy._rig
    var bones := PackedInt32Array([2,0,0,0,2,0,0,0])
    var weights := PackedFloat32Array([1,0,0,0,1,0,0,0])
    expect(rig._rigid_bind(bones,weights,2)==2,"single bind accepted")
    weights[7]=.001
    expect(rig._rigid_bind(bones,weights,2)==-1,"secondary weight on last vertex uses blend")
    weights[7]=0
    bones[4]=3
    expect(rig._rigid_bind(bones,weights,2)==-1,"different final bind uses blend")
    var max_point_error := 0.0; var max_normal_error := 0.0
    var optimized_times: Array[float] = []; var reference_times: Array[float] = []
    for pose in 4:
        enemy.rotation.y = pose*.7; rig.turn.reset()
        rig.crouch = 1.0 if pose == 1 else 0.0
        rig.set_pose_named("aim" if pose == 1 else "relaxed")
        enemy.velocity = Vector3(.4,0,-1) if pose == 2 else Vector3.ZERO
        if pose == 3: rig.begin_surrender(true)
        for i in 20: rig.update(1.0/60,enemy.velocity.length())
        var sk: Skeleton3D = rig.actor.skeleton
        var bake := Transform3D(Basis(Vector3.UP,.37),Vector3(1,-.8,2))
        for mesh: MeshInstance3D in rig.actor.weapon_meshes:
            var begin := Time.get_ticks_usec()
            var expected := reference(mesh,sk,bake)
            reference_times.append((Time.get_ticks_usec()-begin)/1000.0)
            begin = Time.get_ticks_usec()
            var actual: ArrayMesh = rig._bake_prop_cpu(mesh,bake)
            optimized_times.append((Time.get_ticks_usec()-begin)/1000.0)
            expect(actual.get_surface_count() == expected.get_surface_count(), "surface count preserved")
            for surface in expected.get_surface_count():
                var a := actual.surface_get_arrays(surface); var b := expected.surface_get_arrays(surface)
                var av: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var bv: PackedVector3Array = b[Mesh.ARRAY_VERTEX]
                var an: PackedVector3Array = a[Mesh.ARRAY_NORMAL]; var bn: PackedVector3Array = b[Mesh.ARRAY_NORMAL]
                var points_ok := av.size() == bv.size(); var normals_ok := an.size() == bn.size()
                if points_ok:
                    for i in av.size():
                        var error := av[i].distance_to(bv[i]); max_point_error = maxf(max_point_error,error)
                        points_ok = points_ok and error < .00001
                if normals_ok:
                    for i in an.size():
                        var error := an[i].distance_to(bn[i]); max_normal_error = maxf(max_normal_error,error)
                        normals_ok = normals_ok and error < .00001
                expect(points_ok,"all baked vertices preserve frozen reference")
                expect(normals_ok,"all baked normals preserve frozen reference")
                expect(a[Mesh.ARRAY_INDEX] == b[Mesh.ARRAY_INDEX],"triangle indices preserved")
                expect(a[Mesh.ARRAY_TEX_UV] == b[Mesh.ARRAY_TEX_UV],"UVs preserved")
            actual = null; expected = null
    optimized_times.sort(); reference_times.sort()
    print("PROP_BAKE_METRICS max_point_error=",max_point_error," max_normal_error=",max_normal_error," cached_p50_ms=",optimized_times[optimized_times.size()/2]," reference_p50_ms=",reference_times[reference_times.size()/2])
    print("PRODUCTION_PROP_BAKE_DONE checks=%d failures=%d" % [checks,failures])
    enemy.free(); AudioManager.request_quit(failures)
func reference(mesh:MeshInstance3D,sk:Skeleton3D,bake_space:Transform3D) -> ArrayMesh:
    # CPU skinning also works before rendering / on headless servers.
    var result:=ArrayMesh.new()
    for surface in mesh.mesh.get_surface_count():
        var arrays:=mesh.mesh.surface_get_arrays(surface)
        var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
        var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
        var bones:PackedInt32Array=arrays[Mesh.ARRAY_BONES]
        var weights:PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
        var influences:=bones.size()/vertices.size()
        for v in vertices.size():
            var point:=Vector3.ZERO;var normal:=Vector3.ZERO
            for k in int(influences):
                var index:int=v*int(influences)+k;var weight:=weights[index]
                if weight<=0.0:continue
                var bind:=bones[index]
                var bone:=mesh.skin.get_bind_bone(bind)
                if bone<0:bone=sk.find_bone(mesh.skin.get_bind_name(bind))
                var transform:=sk.get_bone_global_pose(bone)*mesh.skin.get_bind_pose(bind)
                point+=(transform*vertices[v])*weight
                if not normals.is_empty():normal+=transform.basis*normals[v]*weight
            vertices[v]=bake_space*point
            if not normals.is_empty():normals[v]=(bake_space.basis*normal).normalized()
        arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_NORMAL]=normals
        arrays[Mesh.ARRAY_BONES]=null;arrays[Mesh.ARRAY_WEIGHTS]=null;arrays[Mesh.ARRAY_TANGENT]=null
        result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return result
