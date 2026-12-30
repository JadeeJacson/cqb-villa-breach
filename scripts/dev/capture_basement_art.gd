extends Node3D
## Environment-only Godot captures at standing eye height, not combat acceptance.
const Builder=preload("res://scripts/world/villa_basement_builder.gd")
var decoded := {}
func _decode(node: Node) -> void:
    if node is MeshInstance3D and node.mesh!=null:
        var materials: Array=[node.material_override]
        for i in node.mesh.get_surface_count(): materials.append(node.get_active_material(i))
        for mat in materials:
            if not mat is StandardMaterial3D:continue
            for key in ["albedo_texture","normal_texture","roughness_texture","metallic_texture"]:
                var tex: Texture2D=mat.get(key)
                if tex==null:continue
                if decoded.has(tex):mat.set(key,decoded[tex]);continue
                var img:=tex.get_image()
                if img!=null and img.is_compressed() and img.decompress()==OK:
                    var raw:=ImageTexture.create_from_image(img)
                    decoded[tex]=raw
                    mat.set(key,raw)
    for child in node.get_children():_decode(child)
func _ready() -> void:
    RenderingServer.set_render_loop_enabled(false)
    _run.call_deferred()
func _run() -> void:
    var sample: Dictionary=Builder.create(self)
    if not sample.ok:push_error(str(sample));get_tree().quit(1);return
    var spec: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/villa_basement_encounter_m1.json"))
    var art: Script=load("res://scripts/world/villa_basement_dressing.gd")
    for row in spec.props:
        Builder.Geometry.box(sample.nav_region,sample.b1_visual,row,sample.materials.shared)
        art.dress_prop(sample.b1_visual,row,sample.b1_art_materials)
    # Same integrated B1 art. Unrelated floors are outside this photo scope.
    for child in sample.visual.get_children():
        if child is Node3D and child!=sample.b1_visual:child.visible=false
    for id in sample.doors:
        sample.doors[id].visible=String(id).begins_with("b1.")
    for light in sample.lights:
        light.visible=String(light.name).begins_with("B1Light_")
    _decode(sample.b1_visual)
    for id in sample.doors:
        if String(id).begins_with("b1."):_decode(sample.doors[id])
    var camera:=Camera3D.new()
    camera.fov=75
    camera.near=.05
    add_child(camera)
    camera.current=true
    get_window().size=Vector2i(960,540)
    get_viewport().positional_shadow_atlas_size=2048
    sample.environment.ssao_enabled=false
    sample.environment.glow_enabled=false
    var output:=OS.get_environment("B1_ART_OUTPUT")
    if output.is_empty():output="/data/qa-b1/art-stage1"
    DirAccess.make_dir_recursive_absolute(output)
    var views: Array=[
        ["wine",Vector3(-1.5,-1.58,-6.8),Vector3(-1.5,-2.10,-3.15)],
        ["archive",Vector3(-3.9,-1.58,-11.65),Vector3(-1.6,-2.05,-13.3)],
        ["lounge",Vector3(-8.25,-1.58,-4.3),Vector3(-4.35,-2.13,-3.15)],
        ["utility",Vector3(-8.25,-1.58,-11.75),Vector3(-5.8,-2.1,-13.3)],
        ["store",Vector3(-5.05,-1.58,-10.5),Vector3(-7.4,-2.1,-9.55)],
        ["arrival",Vector3(-8.55,-1.58,-8.5),Vector3(-4.4,-1.9,-6.8)],
        ["hall",Vector3(-.5,-1.58,-9.4),Vector3(-3.4,-1.9,-10.3)],
        ["lightwell",Vector3(-10.68,-1.58,-13.30),Vector3(-9.05,-2.05,-13.0)],
        ["lightwell-drain",Vector3(-10.65,-1.58,-12.75),Vector3(-9.9,-3.16,-13.55)],
        ["wine-crouch",Vector3(-1.5,-2.12,-6.8),Vector3(-1.5,-2.18,-3.15)],
        ["archive-crouch",Vector3(-3.9,-2.12,-11.65),Vector3(-1.6,-2.25,-13.3)]]
    var filter:=OS.get_environment("B1_ART_VIEWS")
    for view in views:
        if not filter.is_empty() and String(view[0]) not in filter.split(","):continue
        camera.position=view[1]
        camera.look_at(view[2])
        RenderingServer.set_render_loop_enabled(true)
        for frame in 3:await get_tree().process_frame
        await RenderingServer.frame_post_draw
        var image:=get_viewport().get_texture().get_image()
        var error:=image.save_png(output+"/"+view[0]+".png")
        print("[B1-ART-CAPTURE] ",view[0]," save=",error," size=",image.get_size()," camera=",camera.position)
        RenderingServer.set_render_loop_enabled(false)
    get_tree().quit()
