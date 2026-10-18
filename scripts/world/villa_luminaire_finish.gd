extends RefCounted
## Opal/emissive diffuser surfaces transmit their own fixture light. As in the
## original imported VL_Practical policy, they must not become opaque shadow
## cards. Metal housings, other geometry and every shadow-enabled source remain.
static func apply(sample: Dictionary) -> Dictionary:
    var result: Dictionary={"lenses":0,"changed":0}
    _visit(sample.visual,result)
    return result
static func _visit(node: Node,result: Dictionary) -> void:
    if node is MeshInstance3D and node.mesh!=null:
        var only_diffuser: bool=node.mesh.get_surface_count()>0
        for index in node.mesh.get_surface_count():
            var material: Material=node.get_active_material(index)
            only_diffuser=only_diffuser and material is StandardMaterial3D and material.emission_enabled
        if only_diffuser:
            result.lenses+=1
            if node.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:result.changed+=1
            node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            node.set_meta("transmitting_diffuser",true)
    for child in node.get_children():_visit(child,result)
