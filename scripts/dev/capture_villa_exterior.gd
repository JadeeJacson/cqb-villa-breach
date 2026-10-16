extends Node3D
## Environment-only Godot captures at standing eye height, not combat acceptance.
const Builder=preload("res://scripts/world/villa_exterior_builder.gd")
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
    # Full scene and night lighting retained. No photography-only daylight or facade substitutions.
    _decode(sample.visual)
    for id in sample.doors:_decode(sample.doors[id])
    for prop in sample.exterior_visual.get_children():
        if "Courtyard" in String(prop.name):print("[EXT-PROP] ",prop.name," ",prop.global_transform," visible=",prop.is_visible_in_tree()," children=",prop.get_child_count())
    var camera:=Camera3D.new()
    camera.fov=75
    camera.near=.05
    add_child(camera)
    camera.current=true
    get_window().size=Vector2i(960,540)
    get_viewport().positional_shadow_atlas_size=2048
    sample.environment.ssao_enabled=false
    sample.environment.glow_enabled=false
    var output:=OS.get_environment("EXTERIOR_ART_OUTPUT")
    if output.is_empty():output="/data/qa-exterior/art1"
    DirAccess.make_dir_recursive_absolute(output)
    var views: Array=[
        ["courtyard",Vector3(-7.4,1.62,-3.65),Vector3(-4.8,1.1,-5.6)],
        ["west-facade",Vector3(-10.35,1.62,-4.7),Vector3(-8.1,3.0,-9.3)],
        ["rear",Vector3(-5.7,1.62,-15.55),Vector3(-1.4,1.9,-13.5)],
        ["front",Vector3(-3.8,1.62,9.9),Vector3(-2.3,1.4,8)],
        ["side",Vector3(10.6,1.62,-6.7),Vector3(9.2,1.5,-4.6)],
        ["terrace",Vector3(5.25,5.02,5.15),Vector3(1.5,4.3,7.1)],
        ["roof-inspection",Vector3(-10.2,8.2,-15.2),Vector3(-3,6.0,-5)]]
    var filter:=OS.get_environment("EXTERIOR_ART_VIEWS")
    for view in views:
        if not filter.is_empty() and String(view[0]) not in filter.split(","):continue
        camera.position=view[1]
        camera.look_at(view[2])
        RenderingServer.set_render_loop_enabled(true)
        for frame in 3:await get_tree().process_frame
        await RenderingServer.frame_post_draw
        var image:=get_viewport().get_texture().get_image()
        var error:=image.save_png(output+"/"+view[0]+".png")
        print("[EXTERIOR-ART-CAPTURE] ",view[0]," save=",error," size=",image.get_size()," camera=",camera.position)
        RenderingServer.set_render_loop_enabled(false)
    get_tree().quit()
