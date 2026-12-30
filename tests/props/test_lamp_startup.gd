extends SceneTree
## Cold startup, re-power and material colour on real authored fixtures.
const Lighting := preload("res://scripts/props/prop_light.gd")
const Fx := preload("res://scripts/props/prop_lamp_fx.gd")
const Tex := preload("res://scripts/props/props_tex.gd")
var checks := 0
var failed := 0

func _initialize() -> void:
    _run.call_deferred()

func _ok(value: bool, description: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("LAMP_FAIL ", description)

func _emission(mesh: MeshInstance3D) -> StandardMaterial3D:
    return mesh.material_override as StandardMaterial3D

func _output(m: StandardMaterial3D) -> float:
    return m.emission_energy_multiplier if m.emission_enabled else 0.0

func _run() -> void:
    var cold := Lighting.lamp_table({"on":false, "kelvin":2900.0})
    var hot := Lighting.lamp_table({"on":true, "kelvin":2900.0})
    root.add_child(cold)
    root.add_child(hot)
    var dark := cold.find_child("LampFx",true,false) as Fx
    var lit := hot.find_child("LampFx",true,false) as Fx
    dark.set_process(false)
    lit.set_process(false)
    _ok(dark != null and lit != null, "real table-lamp controllers mounted")
    var bulb := _emission(dark.envelope)
    var shade := _emission(dark.shade)
    _ok(_output(bulb) < .0001 and dark.light.light_energy == 0.0, "initially off even before first update")
    var max_light := 0.0
    var max_filament := 0.0
    var max_shade := 0.0
    for i in 30:
        dark._process(1.0/60.0)
        max_light = maxf(max_light,dark.brightness())
        max_filament = maxf(max_filament,_output(_emission(dark.filament)))
        max_shade = maxf(max_shade,_output(shade))
    _ok(max_light < .0001, "an unpowered light never blooms after startup")
    _ok(max_filament < .0001, "cold filament stays dark without an initial heat pulse")
    _ok(max_shade < .0001, "initially dark shade stays dark")
    _ok(lit.brightness() > .99, "cold fixture does not touch independently powered neighbour")
    _ok(bulb != _emission(lit.envelope), "each lamp has its own emissive shell")
    var wire := _emission(dark.filament)
    _ok(wire.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED and wire.albedo_color.get_luminance() < .2, "unpowered wire is shaded dark metal rather than constantly bright unshaded colour")
    dark.set_on(true)
    dark._process(.016)
    var first := dark.brightness()
    var first_glass := _output(bulb)
    _ok(first < .02 and first > .00001, "switch-on starts gently")
    for i in 8: dark._process(1.0/60.0)
    var mid := dark.brightness()
    var mid_glass := _output(bulb)
    _ok(first < mid and mid < .5, "light warms toward its established level")
    _ok(mid_glass > first_glass and first_glass > 0.0, "initially cold glass responds to partial power")
    for i in 27: dark._process(1.0/60.0)
    _ok(dark.brightness() > .7, "light reaches working output")
    _ok(wire.emission_enabled and _output(wire) > 4.0, "the real powered wire material emits, not only its room light")
    _ok(_output(bulb) > 2.0 and _output(shade) > .5, "restored fixture lights the glass and shade as well as room")
    _ok(bulb.emission.is_equal_approx(_emission(lit.envelope).emission), "restored glass uses its authored glow tint")
    dark.set_on(false)
    dark._process(1.0/60.0)
    _ok(dark.brightness() < .0001 and _output(bulb) < .0001, "switch off returns room and vessel to dark")
    # The fluorescent material is a different technology: the authors painted
    # it blue-green, unlike the incandescent filament. Brightness is animated, not RGB.
    var tube := Lighting.tube_fluorescent({"on":true})
    var fluorescent := tube.find_child("LampFx",true,false) as Fx
    var diffuser := _emission(fluorescent.filament)
    var surface_tint := diffuser.emission
    root.add_child(tube)
    fluorescent.set_process(false)
    _ok(diffuser.emission.is_equal_approx(surface_tint), "cool diffuser keeps its authored colour on entering the scene")
    for i in 48: fluorescent._process(1.0/60.0)
    _ok(diffuser.emission.is_equal_approx(surface_tint), "warmup only changes fluorescent brightness, not hue")
    _ok(fluorescent.brightness() > .9 and _output(diffuser) > 2.6, "tube reaches normal operating energy")
    # A fully energized hotter decorative bulb should not be capped to the hue of a 2700 K lamp.
    dark._write(1.0,1.0)
    _ok(_emission(dark.filament).emission.is_equal_approx(Tex.kelvin_to_rgb(2900.0)), "full incandescent emission reaches this bulb's authored warm-white tint")
    print("[LAMP-SAMPLE] cold_peak=%.4f cold_filament=%.4f cold_shade=%.4f glass_first=%.4f glass_mid=%.4f tube_authored=%s tube_current=%s" % [max_light,max_filament,max_shade,first_glass,mid_glass,surface_tint.to_html(false),diffuser.emission.to_html(false)])
    print("[LAMP-STARTUP] checks=%d failed=%d" % [checks,failed])
    quit(mini(failed,1))
