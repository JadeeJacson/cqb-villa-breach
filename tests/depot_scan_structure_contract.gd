extends Node3D
const Geometry := preload("res://scripts/world/depot_reset/geometry.gd")
const LegacyShader := preload("res://scripts/world/depot_reset/surface.gdshader")
const ScanShader := preload("res://scripts/world/depot_reset/surface_scan.gdshader")
var checks := 0
var failures := 0
func check(ok: bool,label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        printerr("DEPOT_SCAN_FAIL ",label)

# This test exercises the actual pure environment builder (no actors or
# navigation bake). The unrelated door host is replaced with empty nodes
# in both arms; real 15 library GLTF assets and all dressing are retained.
func door_placeholder(parent: Node3D,record: Dictionary) -> void:
    var placeholder := Node3D.new()
    placeholder.name = record.id
    parent.add_child(placeholder)

func collision_snapshot(world: Node3D) -> Array:
    var out := []
    for shape: CollisionShape3D in world.find_children("*","CollisionShape3D",true,false):
        var body := shape.get_parent() as CollisionObject3D
        var value: Variant = shape.shape.get_class()
        if shape.shape is BoxShape3D:
            value = shape.shape.size
        elif shape.shape is CylinderShape3D:
            value = Vector2(shape.shape.radius,shape.shape.height)
        out.append([shape.global_transform,value,body.collision_layer,body.collision_mask])
    return out

func visual_snapshot(world: Node3D) -> Array:
    var out := []
    for mi: MeshInstance3D in world.find_children("*","MeshInstance3D",true,false):
        var mats := []
        for i in mi.mesh.get_surface_count():
            mats.append(mi.get_active_material(i))
        out.append({"pose":mi.global_transform,"bounds":mi.mesh.get_aabb(),"triangles":mi.mesh.get_faces().size()/3,"mats":mats})
    return out

func visit(current: bool) -> Dictionary:
    OS.set_environment("CQB_DEPOT_SCAN_STRUCTURE","1" if current else "0")
    var world := Node3D.new()
    add_child(world)
    var data := Geometry.build(world,door_placeholder)
    check(not data.is_empty(),"actual source build")
    var originals := visual_snapshot(world)
    var colliders := collision_snapshot(world)
    var imported := {}
    for node: Node3D in world.find_children("*","Node3D",true,false):
        if node.has_meta("depot_library_asset"):
            imported[node.get_meta("depot_library_asset")] = true
    check(imported.size()==15,"all actual library models instantiated")
    var batch: Dictionary = world.get_meta("depot_visual_batch",{})
    check(not batch.is_empty() and batch.after==originals.size(),"actual production builder batch output")
    var triangles := 0
    for row in originals:
        triangles += row.triangles
    world.free()
    return {"visuals":originals,"colliders":colliders,"batch":batch,"triangles":triangles}

func _ready() -> void:
    var original_env := OS.get_environment("CQB_DEPOT_SCAN_STRUCTURE")
    var legacy := visit(false)
    var enhanced := visit(true)
    check(legacy.colliders==enhanced.colliders,"source colliders same across both profiles")
    check(legacy.visuals.size()==enhanced.visuals.size(),"same visual count")
    check(legacy.batch==enhanced.batch,"same chunked batches")
    check(legacy.triangles==enhanced.triangles,"same batched triangle budget")
    var changed := 0
    var mismatches := 0
    for idx in legacy.visuals.size():
        var before: Dictionary = legacy.visuals[idx]
        var after: Dictionary = enhanced.visuals[idx]
        if before.pose!=after.pose or before.bounds!=after.bounds or before.triangles!=after.triangles or before.mats.size()!=after.mats.size():
            mismatches += 1
            continue
        for i in before.mats.size():
            var m: Material = before.mats[i]
            var n: Material = after.mats[i]
            if m==n:
                continue
            if not (m is ShaderMaterial and n is ShaderMaterial and m.shader==LegacyShader and n.shader==ScanShader and m.get_shader_parameter("surface_kind")==n.get_shader_parameter("surface_kind") and n.get_shader_parameter("surface_kind") in [0,1]):
                mismatches += 1
                continue
            if m.get_shader_parameter("tint")!=n.get_shader_parameter("tint"):
                mismatches += 1
            changed += 1
    check(mismatches==0,"only structural concrete/painted-wall materials changed")
    check(changed>0 and changed<enhanced.visuals.size(),"targeted real structure batches changed")
    for role in ["concrete","wall"]:
        var mat: ShaderMaterial = Geometry.material(role)
        check(mat.shader==ScanShader and mat.get_shader_parameter("surface_albedo")!=null and mat.get_shader_parameter("surface_normal")!=null and mat.get_shader_parameter("surface_orm")!=null,"actual three texture inputs: "+role)
        check(Geometry.material(role)==mat,"shared material handle")
    for role in ["metal_dark","grey_steel","wood","cardboard"]:
        check(Geometry.material(role).shader==LegacyShader,"other industrial finishes preserved")
    OS.set_environment("CQB_DEPOT_SCAN_STRUCTURE","0")
    check(Geometry.material("wall").shader==LegacyShader and Geometry.material("concrete").shader==LegacyShader,"legacy switch works in same process")
    OS.set_environment("CQB_DEPOT_SCAN_STRUCTURE","1")
    check(Geometry.material("wall").shader==ScanShader,"candidate switch works in same process")
    if original_env.is_empty(): OS.unset_environment("CQB_DEPOT_SCAN_STRUCTURE")
    else: OS.set_environment("CQB_DEPOT_SCAN_STRUCTURE",original_env)
    print("DEPOT_SCAN_EVIDENCE ",JSON.stringify({"changed_surfaces":changed,"visuals":enhanced.visuals.size(),"colliders":enhanced.colliders.size(),"batch":enhanced.batch,"triangles":enhanced.triangles}))
    print("DEPOT_SCAN_CONTRACT checks=%d failures=%d" % [checks,failures])
    get_tree().quit(0 if failures==0 else 1)
