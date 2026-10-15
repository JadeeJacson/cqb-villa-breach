extends SceneTree
const Policy = preload("res://scripts/world/villa_light_policy.gd")
var checks := 0
var failed := 0
func check(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        push_error(label)
func _initialize() -> void:
    var lights: Array[OmniLight3D] = []
    var saved: Array = []
    for path in ["res://data/levels/villa_living_wing.json","res://data/levels/villa_service_runtime.json"]:
        var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
        for row in source.lighting:
            var light := OmniLight3D.new()
            light.name = row.id
            light.position = Vector3(row.position[0],row.position[1],row.position[2])
            light.light_energy = row.energy
            light.omni_range = row.range
            light.set_meta("base_shadow",row.shadow)
            light.set_meta("art_light_group",row.group)
            light.visible = row.id != "ServiceKitchen" # policy must not turn an extinguished light on
            lights.append(light)
            saved.append([light.position,light.light_energy,light.omni_range,light.visible,row.shadow])
    var environment := Environment.new()
    for low in [false,true,false,true,false]:
        var result: Dictionary = Policy.apply_quality(environment,lights,low)
        check(result.world_lights == 15,"all authored world lights retained")
        check(result.shadow_world_lights == 9,"exactly nine shadow world lights, no hidden extra light")
        check(result.guarded_wall_lights.size() == 2,"exactly two upper wall guards")
        check(environment.ssao_enabled == not low and environment.glow_enabled == not low,"Low disables screen-space effects only")
        for i in lights.size():
            var light := lights[i]
            var guard: bool = String(light.name) in Policy.GUARDED_WALL_LIGHTS
            check(light.shadow_enabled == (saved[i][4] or guard),"authored blockers and upper wall shadow survive quality toggle")
            check(light.position == saved[i][0] and light.light_energy == saved[i][1] and light.omni_range == saved[i][2],"policy does not hide bug by moving/dimming lights")
            check(light.visible == saved[i][3] and light.get_meta("base_shadow") == saved[i][4],"visibility and authored metadata preserved")
    for light in lights:
        light.free()
    print("[VILLA-LIGHT-POLICY] checks=%d failed=%d" % [checks,failed])
    quit(failed)
