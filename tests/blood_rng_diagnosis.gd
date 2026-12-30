extends SceneTree
func _initialize() -> void:
    seed(3434)
    var expected := randi()
    seed(3434)
    var gpu := GPUParticles3D.new()
    print("GPU_CONSTRUCTOR_PRESERVES_GLOBAL_RNG=", randi() == expected)
    gpu.free()
    seed(3434)
    var mesh := MeshInstance3D.new()
    print("MESH_CONSTRUCTOR_PRESERVES_GLOBAL_RNG=", randi() == expected)
    mesh.free()
    seed(3434)
    var material := ParticleProcessMaterial.new()
    print("PARTICLE_MATERIAL_PRESERVES_GLOBAL_RNG=", randi() == expected)
    material = null
    quit()
