extends RefCounted
## Isolated service preview policy, not a silent edit to legacy production maps.
## Low reduces screen-space effects, NOT geometric light occlusion.
# Named allowlist, NOT every unshadowed/new room light. Six additional fixtures
# each have real imported opaque-geometry/off/removal evidence in villa-six-light-audit.
# LivingFloorLamp: CeilingLiving; EntrySconce: EntryWest; GallerySconce: GallerySouth;
# StairSconceA/B: StairEast; GardenLow: opaque LivingWestB (not its window).
const GUARDED_WALL_LIGHTS := ["UpperSconce", "UpperGallery", "LivingFloorLamp",
    "EntrySconce", "GallerySconce", "StairSconceA", "StairSconceB", "GardenLow"]
static func apply_quality(environment: Environment, lights: Array[OmniLight3D], low: bool) -> Dictionary:
    environment.ssao_enabled = not low
    environment.ssao_radius = .55
    environment.ssao_intensity = 1.35
    environment.ssao_light_affect = .18
    environment.glow_enabled = not low
    environment.glow_intensity = .32
    environment.glow_bloom = .035
    var shadow_count := 0
    var guarded: Array[String] = []
    for light in lights:
        var guard: bool = String(light.name) in GUARDED_WALL_LIGHTS
        # Applies only to explicitly audited fixtures; future/new room lights are unaffected.
        # base_shadow remains the authored value for traceability.
        light.shadow_enabled = bool(light.get_meta("base_shadow", false)) or guard
        if light.shadow_enabled:
            shadow_count += 1
        if guard:
            guarded.append(String(light.name))
    return {"world_lights":lights.size(),"shadow_world_lights":shadow_count,"guarded_wall_lights":guarded,
        "quality":"Low" if low else "Balanced","occlusion_preserved_in_low":true}
