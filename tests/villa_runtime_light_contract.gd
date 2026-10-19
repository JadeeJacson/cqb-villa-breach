extends RefCounted
## Actual imported full-scene fixtures, not an isolated light-only project.
const Policy = preload("res://scripts/world/villa_light_policy.gd")
static func verify(sample: Dictionary, expected_lights: int, expected_shadows: int) -> Array:
    var results: Array = []
    var before: Dictionary = {}
    for light in sample.lights:
        before[String(light.name)] = [light.position, light.light_color, light.light_energy,
            light.omni_range, light.omni_attenuation, light.visible, light.get_meta("base_shadow")]
    results.append([sample.lights.size() == expected_lights, "complete fixture world-light count"])
    var audited := ["UpperSconce","UpperGallery","LivingFloorLamp","EntrySconce",
        "GallerySconce","StairSconceA","StairSconceB","GardenLow"]
    for key in audited:
        results.append([before.has(key), "audited actual guard exists: " + key])
    var expected_guards: Array = audited.duplicate()
    expected_guards.sort()
    var actual_guards: Array = Policy.GUARDED_WALL_LIGHTS.duplicate()
    actual_guards.sort()
    results.append([actual_guards == expected_guards, "guard allowlist matches independent audited names"])
    for low in [false, true, false, true]:
        var report: Dictionary = Policy.apply_quality(sample.environment, sample.lights, low)
        var mode: String = "Low" if low else "Balanced"
        results.append([report.shadow_world_lights == expected_shadows, mode + " actual shadow budget (not hardware FPS)"])
        results.append([report.guarded_wall_lights.size() == 8, mode + " exactly eight independently audited guards"])
        results.append([sample.environment.ssao_enabled == not low and sample.environment.glow_enabled == not low,
            mode + " screen effects follow selected quality"])
        for light in sample.lights:
            var key := String(light.name)
            var state: Array = before[key]
            var expected: bool = bool(state[6]) or key in Policy.GUARDED_WALL_LIGHTS
            results.append([light.shadow_enabled == expected, mode + " preserves necessary occlusion: " + key])
            results.append([[light.position, light.light_color, light.light_energy, light.omni_range,
                light.omni_attenuation, light.visible, light.get_meta("base_shadow")] == state,
                mode + " preserves authored light parameters: " + key])
        print("[FULL-SCENE-LIGHT-POLICY] ", JSON.stringify(report))
    results.append([not sample.environment.sdfgi_enabled and not sample.environment.ssil_enabled
        and not sample.environment.ssr_enabled, "no silent GI/reflection feature escalation"])
    return results
