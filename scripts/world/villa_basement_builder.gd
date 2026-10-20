extends RefCounted
## Additive B1 preview. Baseline full M1 and original four maps remain unchanged.
const Geometry = preload("res://scripts/world/villa_basement_geometry.gd")
const FULL_SPEC := "res://data/levels/villa_full_m1.json"

static func _door(parent: Node3D, row: Dictionary) -> Node3D:
    var implementation: Script = load("res://scripts/world/door.gd")
    var door: Node3D = implementation.create(parent, parent.to_global(Geometry.Definition.vec3(row.hinge)),
        row.width, deg_to_rad(row.yaw_degrees), row.open_sign, false, row.panel_gap, row.panel_height)
    door.set_meta("portal_id", row.portal)
    door.name = String(row.portal).replace(".", "_")
    # Existing production door visual/collision; imported art replacement is later.
    return door

static func create(parent: Node3D) -> Dictionary:
    var spec: Dictionary = Geometry.read()
    if spec.get("base_sha256") != FileAccess.get_sha256(FULL_SPEC):
        return {"ok": false, "error": "b1_full_baseline_changed_regenerate_spec"}
    var full: Script = load("res://scripts/world/villa_full_builder.gd")
    var effects: Script = load("res://scripts/world/effects.gd")
    var previous: Node3D = effects.level_root if is_instance_valid(effects.level_root) else null
    var sample: Dictionary = full.create(parent)
    if not sample.ok:
        return sample
    var parsed: Dictionary = Geometry.merge_definition(sample.definition, spec)
    if not parsed.ok:
        sample.root.free()
        effects.level_root = previous if is_instance_valid(previous) else null
        return {"ok": false, "error": "invalid_b1_definition: " + str(parsed.errors)}
    var result: Dictionary = Geometry.apply(sample, spec, _door)
    if not result.ok:
        sample.root.free()
        effects.level_root = previous if is_instance_valid(previous) else null
        return result
    sample.definition = parsed.definition
    sample.root.set_meta("level_definition", parsed.definition)
    sample.root.name = "VillaFullM1WithBasement"
    sample["b1_spec"] = spec
    var service: Script = load("res://scripts/world/villa_service_builder.gd")
    sample["lighting_policy"] = service.apply_quality(sample.environment, sample.lights, false)
    load("res://scripts/world/villa_basement_dressing.gd").apply(sample)
    return sample

static func bake(root: Node3D, budget_ms: int = 30000) -> Dictionary:
    var full: Script = load("res://scripts/world/villa_full_builder.gd")
    return await full.bake(root, budget_ms)
