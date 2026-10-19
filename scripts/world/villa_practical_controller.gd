extends RefCounted
## Preview-owned practical state. Does not change immutable builder/spec hashes.
## Bind once while constructing a fresh sample; never rediscover from the OFF state.
## Only fixture materials are cloned. Imported PackedScenes and concurrent villas
## retain their own states; no rendering/global project settings are changed.
const FIXTURE_GROUPS := ["B1VisibleStage1", "WestFurnishedStage1", "UpperMeasuredFurniture", "ExteriorFinishStage1"]
var _lights: Dictionary = {}
var _materials: Dictionary = {}
var _copies: Dictionary = {}
var _environment: Environment
var _ambient_on: float
var _ambient_off: float

func _init(sample: Dictionary) -> void:
    _environment = sample.environment
    _ambient_on = float(sample.definition.data.environment.ambient_energy)
    _ambient_off = float(sample.definition.data.environment.moon_ambient_energy)
    for light in sample.lights + sample.get("exterior_lights", []):
        if light.get_meta("art_light_group", "") == "practical":
            _lights[light] = light.visible
    _bind(sample.visual, false)

func _fixture_copy(material: Material, procedural_fixture: bool) -> StandardMaterial3D:
    if not material is StandardMaterial3D:
        return null
    if material.resource_name != "VL_Practical" and not (procedural_fixture and material.emission_enabled):
        return null
    if not _copies.has(material):
        var copy: StandardMaterial3D = material.duplicate()
        _copies[material] = copy
        _materials[copy] = material.emission_enabled
    return _copies[material]

func _bind(node: Node, procedural_fixture: bool) -> void:
    procedural_fixture = procedural_fixture or String(node.name) in FIXTURE_GROUPS
    if node is MeshInstance3D and node.mesh != null:
        if node.material_override != null:
            var copy := _fixture_copy(node.material_override, procedural_fixture)
            if copy != null: node.material_override = copy
        else:
            for surface in node.mesh.get_surface_count():
                var copy := _fixture_copy(node.get_active_material(surface), procedural_fixture)
                if copy != null: node.set_surface_override_material(surface, copy)
    for child in node.get_children(): _bind(child, procedural_fixture)

func set_enabled(enabled: bool) -> void:
    for light in _lights:
        if is_instance_valid(light): light.visible = enabled and bool(_lights[light])
    for material in _materials:
        material.emission_enabled = enabled and bool(_materials[material])
    _environment.ambient_light_energy = _ambient_on if enabled else _ambient_off
