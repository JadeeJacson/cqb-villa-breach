extends Node3D
const Builder=preload("res://scripts/world/villa_exterior_builder.gd")
var checked:=0
var failed:=0
var lenses:=0
var opaque:=0
func check(ok: bool,label: String) -> void:
    checked+=1
    if not ok:failed+=1
    print("  OK   " if ok else "[FAIL] ",label)
func scan(node: Node) -> void:
    if node is MeshInstance3D and node.mesh!=null:
        var only_emitter: bool=node.mesh.get_surface_count()>0
        for index in node.mesh.get_surface_count():
            var m=node.get_active_material(index)
            only_emitter=only_emitter and m is StandardMaterial3D and m.emission_enabled
        if only_emitter:
            lenses+=1
            check(node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"transmitting opal/diffuser is not an opaque shadow card: "+str(node.get_path()))
        elif ("/living_floorlamp/" in str(node.get_path()) or "/dining_practical/" in str(node.get_path())) and ("BlackMetal" in String(node.name) or "Brass" in String(node.name)):
            opaque+=1
            check(node.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"opaque fixture housing still occludes")
    for child in node.get_children():scan(child)
func _ready() -> void:
    var s: Dictionary=Builder.create(self)
    check(s.ok,"production intact full villa builds")
    scan(s.visual)
    check(lenses>=23,"all authored emitter families covered")
    check(opaque>=4,"actual imported floor-lamp and dining metal casters covered")
    for light in s.lights:
        if String(light.name).begins_with("B1Light_") or String(light.name).begins_with("M1Fill_upper_") or String(light.name) in ["M1Fill_west_hall","M1Fill_west_study","M1Fill_west_storage"]:
            check(is_equal_approx(light.light_size,.04),"compact LED source uses selected 4cm area radius: "+String(light.name))
    for light in s.lights+s.exterior_lights:
        if light.get_meta("base_shadow",false):check(light.shadow_enabled,"authored light shadows retained: "+String(light.name))
    if s.has("luminaire_finish"):negative_fixture()
    s.root.free();Effects.level_root=null;AudioManager.stop_all()
    await get_tree().process_frame
    print("[VILLA-LUMINAIRE] checks=%d failed=%d lenses=%d opaque=%d"%[checked,failed,lenses,opaque]);get_tree().quit(1 if failed else 0)

func negative_fixture() -> void:
    var root:=Node3D.new()
    add_child(root)
    var lens:=MeshInstance3D.new()
    lens.mesh=BoxMesh.new()
    var diffuser:=StandardMaterial3D.new()
    diffuser.emission_enabled=true
    lens.material_override=diffuser
    root.add_child(lens)
    var housing:=MeshInstance3D.new()
    housing.mesh=BoxMesh.new()
    housing.material_override=StandardMaterial3D.new()
    root.add_child(housing)
    var result: Dictionary=load("res://scripts/world/villa_luminaire_finish.gd").apply({"visual":root})
    check(result.lenses==1 and result.changed==1,"negative control: only actual emissive lens classified")
    check(lens.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"opal lens transmits instead of opaque card")
    check(housing.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON,"negative control: opaque housing shadow NOT removed")
    var again: Dictionary=load("res://scripts/world/villa_luminaire_finish.gd").apply({"visual":root})
    check(again.changed==0,"diffuser finish idempotent")
    root.free()
