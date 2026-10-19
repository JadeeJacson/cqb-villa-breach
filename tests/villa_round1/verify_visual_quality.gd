extends Node3D
const Builder=preload("res://scripts/world/villa_exterior_builder.gd")
const Quality=preload("res://scripts/world/villa_visual_quality.gd")
var checks:=0
var failed:=0
func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:failed+=1
    print("  OK   " if ok else "[FAIL] ",label)
func _ready() -> void:
    var view:=get_viewport()
    var original:=view.positional_shadow_atlas_size
    var filter_before:=int(ProjectSettings.get_setting("rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality",2))
    var s: Dictionary=Builder.create(self)
    check(s.ok,"full M1 production builder constructs")
    check(view.positional_shadow_atlas_size==4096,"production scene, not just photographer, allocates4096 shadow atlas")
    check(int(ProjectSettings.get_setting("rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality",2))==4,"production M1 uses high soft-shadow filtering")
    check(is_equal_approx(s.environment.ambient_light_energy,.32),"normal night ambient unchanged")
    var retained:=true
    for l in s.lights:retained=retained and l.shadow_enabled==(bool(l.get_meta("base_shadow",false)) or String(l.name) in preload("res://scripts/world/villa_light_policy.gd").GUARDED_WALL_LIGHTS)
    for l in s.exterior_lights:retained=retained and l.shadow_enabled
    check(retained,"all production shadow sources retained, no light disabled to hide artifacts")
    var other:=Node3D.new();add_child(other)
    var second:=Quality.apply(other)
    s.root.free();Effects.level_root=null;AudioManager.stop_all()
    check(view.positional_shadow_atlas_size==4096,"overlapping M1 owner keeps atlas after first release")
    other.free()
    check(view.positional_shadow_atlas_size==original,"last release restores previous viewport atlas")
    check(int(ProjectSettings.get_setting("rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality",2))==filter_before,"last release restores original project filter for other maps")
    await get_tree().process_frame
    print("[VISUAL-QUALITY] checks=%d failed=%d"%[checks,failed]);get_tree().quit(1 if failed else 0)
