extends SceneTree
const Gallery := preload("res://scenes/labs/material_calibration.tscn")
const Source := preload("res://scripts/lab/material_calibration/gallery.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
    call_deferred("run")

func check(ok: bool, message: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        printerr("CALIBRATION_FAIL ",message)

func run() -> void:
    var gallery := Gallery.instantiate()
    root.add_child(gallery)
    var cards := gallery.get_node("Cards")
    check(cards.get_child_count()==20,"five real palette rows, four arms")
    check(gallery.find_children("*","CollisionObject3D",true,false).is_empty(),"independent visual only")
    check(gallery.find_children("*","DirectionalLight3D",true,false).size()==1,"one fixed light")
    check(gallery.find_children("*","Camera3D",true,false).size()==1,"one fixed camera")
    var mesh: Mesh = cards.get_child(0).mesh
    var materials := {}
    for row in Source.ROWS.size():
        var first: ShaderMaterial = cards.get_node("Card_%d_0"%row).material_override
        for column in Source.ARMS.size():
            var card: MeshInstance3D = cards.get_node("Card_%d_%d"%[row,column])
            var material: ShaderMaterial = card.material_override
            materials[material] = true
            check(card.mesh==mesh,"identical shared geometry")
            check(material.shader==first.shader,"same shader")
            check(is_equal_approx(material.get_shader_parameter("correction"),Source.ARMS[column]),"isolated albedo arm")
            for key in ["scan_mean","base_color","base_roughness"]:
                check(material.get_shader_parameter(key)==first.get_shader_parameter(key),"same authored row "+key)
            for key in ["scan_albedo","scan_normal","scan_orm"]:
                var map: Texture2D = material.get_shader_parameter(key)
                check(map!=null and map==first.get_shader_parameter(key),"actual shared texture "+key)
    check(materials.size()==20,"independent material handles")
    print("MATERIAL_CALIBRATION_CONTRACT checks=%d failures=%d"%[checks,failures])
    gallery.free()
    quit(0 if failures==0 else 1)
