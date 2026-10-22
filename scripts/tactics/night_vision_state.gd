extends RefCounted
## Pure temporal adaptation. Sensor luminance comes from a tiny real-world viewport.
var gain := 1.0
var flash_guard := 0.0

func reset() -> void:
    gain = 1.0
    flash_guard = 0.0

func update(luminance: float, blind: float, delta: float, strength: float) -> void:
    if not is_finite(luminance) or not is_finite(delta) or delta <= 0.0:
        return
    flash_guard = maxf(clampf(blind, 0.0, 1.0), maxf(0.0, flash_guard - delta * 0.42))
    var target := clampf(0.24 / maxf(luminance, 0.02), 0.65, 12.0)
    target *= clampf(strength, 0.6, 1.4)
    # Fast bright-light protection, slower return to dark adaptation; no white-light immunity.
    target = lerpf(target, 0.65, flash_guard)
    var speed := 9.0 if target < gain else 1.8
    gain = lerpf(gain, target, 1.0 - exp(-speed * minf(delta, 0.25)))
