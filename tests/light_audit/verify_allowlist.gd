extends SceneTree
const Policy = preload("res://scripts/world/villa_light_policy.gd")
var checks := 0
var failed := 0
func ok(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        push_error(label)
func _initialize() -> void:
    var expected := ["UpperSconce","UpperGallery","LivingFloorLamp","EntrySconce","GallerySconce","StairSconceA","StairSconceB","GardenLow"]
    var lights: Array[OmniLight3D] = []
    for key in expected + ["AuthoredShadow", "NewRoomUnaudited"]:
        var lamp := OmniLight3D.new()
        lamp.name = key
        lamp.set_meta("base_shadow",key == "AuthoredShadow")
        root.add_child(lamp)
        lights.append(lamp)
    var env := Environment.new()
    for low in [false,true,false,true]:
        var report: Dictionary = Policy.apply_quality(env,lights,low)
        ok(report.shadow_world_lights == 9,"eight audited plus one authored shadow only")
        ok(report.guarded_wall_lights.size() == 8,"eight named guards")
        for lamp in lights:
            ok(lamp.shadow_enabled == (String(lamp.name) in expected or lamp.name == "AuthoredShadow"),"independent allowlist: " + String(lamp.name))
            ok(bool(lamp.get_meta("base_shadow")) == (lamp.name == "AuthoredShadow"),"authored metadata unchanged")
        ok(not lights[-1].shadow_enabled,"new room unaudited light NOT silently forced to shadow")
        ok(env.ssao_enabled == not low and env.glow_enabled == not low,"quality effects follow mode")
    print("[LIGHT-ALLOWLIST] checks=",checks," failed=",failed)
    for lamp in lights:
        lamp.free()
    quit(0 if failed == 0 else 1)
