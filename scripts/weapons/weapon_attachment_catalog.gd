extends RefCounted
## Shared weapon attachment registry. A weapon only owns a semantic socket;
## reusable sights own their geometry and optical behavior.
const OPTIC_SLOT := "WPN_OpticSocket"
const OPTICS := {
    "none": {"scene": "", "label": "No optic"},
    "embedded": {"scene": "", "label": "Weapon-authored optic"},
    "sq01_frameless": {
        "scene": "res://assets/models/optics/square_reflex_v1/sq01_frameless.tscn",
        "label": "Square reflex / frameless"
    },
    "sq02_thinframe": {
        "scene": "res://assets/models/optics/square_reflex_v1/sq02_thinframe.tscn",
        "label": "Square reflex / thin frame"
    },
}

static func optic_ids(include_none := true, include_embedded := true) -> Array[String]:
    var result: Array[String] = []
    for key in OPTICS.keys():
        var id := String(key)
        if id == "none" and not include_none: continue
        if id == "embedded" and not include_embedded: continue
        result.append(id)
    result.sort()
    return result

static func optic_definition(id: String) -> Dictionary:
    return (OPTICS.get(id, {}) as Dictionary).duplicate(true)

static func instantiate_optic(id: String) -> Node3D:
    var definition := optic_definition(id)
    if definition.is_empty():
        return null
    var path := String(definition.get("scene", ""))
    if path.is_empty():
        return null
    if not ResourceLoader.exists(path):
        push_error("WeaponAttachmentCatalog: missing optic scene " + path)
        return null
    var resource = load(path)
    if not resource is PackedScene:
        push_error("WeaponAttachmentCatalog: optic is not a PackedScene " + path)
        return null
    return (resource as PackedScene).instantiate() as Node3D
