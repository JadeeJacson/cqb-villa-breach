extends Node3D
## Structural regression only. Pixel review and target-GPU sign-off remain separate.
const Builder=preload("res://scripts/world/villa_exterior_builder.gd")
var checks:=0
var failures:=0
func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:failures+=1
    print("  OK   " if ok else "[FAIL] ",label)
func _ready() -> void:
    var s: Dictionary=Builder.create(self)
    check(s.ok,"original complete villa builder constructs")
    if not s.ok:get_tree().quit(1);return
    check(s.exterior_lights.size()==4,"all four exterior practicals retained")
    for light in s.exterior_lights:
        var courtyard: bool=String(light.name)=="ExteriorPractical_Courtyard"
        check(is_equal_approx(light.shadow_bias,.14 if courtyard else .03),"local depth-bias policy: "+String(light.name))
        check(light.shadow_enabled and light.get_meta("base_shadow"),"shadows retained: "+String(light.name))
        check(is_equal_approx(light.shadow_normal_bias,1.0),"no normal-bias inflation: "+String(light.name))
        check(is_equal_approx(light.spot_range,5.5) and is_equal_approx(light.spot_angle,65.0),"original light reach retained: "+String(light.name))
        check(is_equal_approx(light.light_energy,.5 if String(light.name).ends_with("Terrace") else 2.0),"original light energy retained: "+String(light.name))
    s.root.free()
    Effects.level_root=null
    AudioManager.stop_all()
    await get_tree().process_frame
    print("[ROUND1-SHADOW-POLICY] checks=%d failed=%d" % [checks,failures])
    get_tree().quit(failures)
