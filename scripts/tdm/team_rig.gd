extends "res://scripts/characters/locomotion/gameplay_rig.gd"


func _tint(materials: Dictionary) -> void:
    var color: Color = (materials.cloth as StandardMaterial3D).albedo_color
    for mesh: MeshInstance3D in actor.meshes:
        for surface in mesh.mesh.get_surface_count():
            var source := mesh.get_active_material(surface) as StandardMaterial3D
            if source == null:
                continue
            var material := source.duplicate() as StandardMaterial3D
            if source.resource_name in ["Uniform_Slate", "Pants_Charcoal", "Patch_Offwhite"]:
                material.albedo_texture = null
                material.albedo_color = color.darkened(0.25) if source.resource_name == "Pants_Charcoal" else color
            mesh.set_surface_override_material(surface, material)
