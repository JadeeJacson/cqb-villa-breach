extends RigidBody3D
## Lab-only frozen skinned weapon -> independent rigid body. No global RNG / gameplay.
const MASS_KG := 3.2
const OUTWARD_SPEED := 1.1
const UP_SPEED := 0.65
var elapsed := 0.0
var registry_owned:=false
var standalone_lifetime_seconds:=20.0
var source_vertex_count := 0
var launch_velocity := Vector3.ZERO
var launch_spin := Vector3.ZERO

static func release(actor: Node3D, world: Node3D, velocity: Vector3, seed_value: int = 1):
    if not is_instance_valid(actor) or not is_instance_valid(world) or not velocity.is_finite():return null
    var rig: Skeleton3D = actor.get("skeleton")
    var sources = actor.get("weapon_meshes")
    if rig == null or not sources is Array or sources.is_empty():return null
    var chest_bone := rig.find_bone("spine01")
    if chest_bone<0 or not rig.global_basis.get_scale().is_equal_approx(Vector3.ONE):return null
    rig.force_update_all_bone_transforms()
    var surfaces := []
    var all_points := PackedVector3Array()
    for source: MeshInstance3D in sources:
        if not source.visible or source.mesh == null or source.skin == null:return null
        for surface in source.mesh.get_surface_count():
            var arrays := source.mesh.surface_get_arrays(surface)
            var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
            var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
            var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
            if vertices.is_empty() or bones.size()!=weights.size() or bones.size()%vertices.size()!=0:return null
            var influences := bones.size()/vertices.size()
            var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
            var posed := PackedVector3Array()
            var posed_normals := PackedVector3Array()
            for v in vertices.size():
                var point := Vector3.ZERO
                var normal := Vector3.ZERO
                var weight_sum := 0.0
                for k in influences:
                    var slot: int = v*influences+k
                    var weight := weights[slot]
                    if weight<=0.0:continue
                    var bind := bones[slot]
                    if bind<0 or bind>=source.skin.get_bind_count():return null
                    var bone_name := source.skin.get_bind_name(bind)
                    var bone := rig.find_bone(bone_name) if not bone_name.is_empty() else source.skin.get_bind_bone(bind)
                    if bone<0 or bone>=rig.get_bone_count():return null
                    var skin_transform := rig.global_transform * rig.get_bone_global_pose(bone) * source.skin.get_bind_pose(bind)
                    point += (skin_transform*vertices[v])*weight
                    if normals.size()==vertices.size():normal += (skin_transform.basis*normals[v])*weight
                    weight_sum += weight
                if absf(weight_sum-1.0)>.01 or not point.is_finite():return null
                posed.append(point)
                posed_normals.append(normal.normalized())
            all_points.append_array(posed)
            arrays[Mesh.ARRAY_VERTEX]=posed
            arrays[Mesh.ARRAY_NORMAL]=posed_normals
            arrays[Mesh.ARRAY_BONES]=null
            arrays[Mesh.ARRAY_WEIGHTS]=null
            arrays[Mesh.ARRAY_TANGENT]=null
            surfaces.append([arrays,source.get_active_material(surface)])
    if all_points.is_empty():return null
    var bounds := AABB(all_points[0],Vector3.ZERO)
    for point in all_points:bounds=bounds.expand(point)
    var center := bounds.get_center()
    var baked := ArrayMesh.new()
    for surface in surfaces:
        var points: PackedVector3Array=surface[0][Mesh.ARRAY_VERTEX]
        for i in points.size():points[i]-=center
        surface[0][Mesh.ARRAY_VERTEX]=points
        baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,surface[0])
        baked.surface_set_material(baked.get_surface_count()-1,surface[1])
    var shape := baked.create_convex_shape(true,true)
    if shape==null:return null
    var body = load("res://scripts/characters/ragdoll/death_weapon.gd").new()
    body.name="DetachedDeathWeapon"
    body.mass=MASS_KG
    body.collision_layer=0
    body.collision_mask=1|4
    body.continuous_cd=true
    body.linear_damp=.15
    body.angular_damp=.8
    var material := PhysicsMaterial.new()
    material.friction=.7
    material.bounce=.025
    body.physics_material_override=material
    var visual := MeshInstance3D.new()
    visual.mesh=baked
    body.add_child(visual)
    var collision := CollisionShape3D.new()
    collision.shape=shape
    body.add_child(collision)
    world.add_child(body)
    body.global_transform=Transform3D(Basis.IDENTITY,center)
    var chest: Vector3=rig.global_transform*rig.get_bone_global_pose(chest_bone).origin
    var away:=center-chest
    away.y=0.0
    if away.length_squared()<.001:away=actor.global_basis.x
    away=away.normalized()
    var rng:=RandomNumberGenerator.new()
    rng.seed=seed_value
    body.launch_velocity=velocity+away*OUTWARD_SPEED+Vector3.UP*UP_SPEED
    body.launch_spin=Vector3(rng.randf_range(-1.8,1.8),rng.randf_range(-1.2,1.2),rng.randf_range(-1.8,1.8))
    body.linear_velocity=body.launch_velocity
    body.angular_velocity=body.launch_spin
    body.source_vertex_count=all_points.size()
    for source:MeshInstance3D in sources:source.visible=false
    return body

func set_registry_owned(value:bool=true)->void:
    registry_owned=value
func _physics_process(delta:float)->void:
    if not is_finite(delta) or delta<=0:return
    elapsed+=delta
    # A scene registry owns gun/corpse/pool lifetime together; legacy standalone TTL stays.
    if not registry_owned and standalone_lifetime_seconds>0 and elapsed>=standalone_lifetime_seconds:queue_free()
