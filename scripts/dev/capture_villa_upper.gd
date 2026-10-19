extends Node3D
## Environment-only Godot captures at standing eye height, not combat acceptance.
const Builder=preload("res://scripts/world/villa_upper_builder.gd")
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
    # Render actual meshes intersecting west1F, retaining adjoining real wall faces.
    # This changes visibility only, never geometry/collision/navigation.
    var authored: Dictionary={}
    var clip:=AABB(Vector3(-8.3,3.29,-10.9),Vector3(14.6,3.42,19.2))
    for mesh in sample.visual.find_children("*","MeshInstance3D",true,false):
        authored[mesh]=mesh.visible
        var bounds: AABB=mesh.global_transform*mesh.get_aabb()
        mesh.visible=mesh.visible and clip.intersects(bounds)  # Never resurrect hidden coarse envelope boxes.
    for id in sample.doors:sample.doors[id].visible=id in sample.upper_doors
    for light in sample.lights:light.visible=String(light.name).begins_with("M1Fill_upper_")
    _decode(sample.visual)
    for id in sample.upper_doors:_decode(sample.doors[id])
    var camera:=Camera3D.new()
    camera.fov=75
    camera.near=.05
    add_child(camera)
    camera.current=true
    get_window().size=Vector2i(960,540)
    get_viewport().positional_shadow_atlas_size=2048
    sample.environment.ssao_enabled=false
    sample.environment.glow_enabled=false
    var output:=OS.get_environment("UPPER_ART_OUTPUT")
    if output.is_empty():output="/data/qa-upper/art1"
    DirAccess.make_dir_recursive_absolute(output)
    var views: Array=[
        ["secondary",Vector3(-3.0,5.02,-3.8),Vector3(-6.6,4.35,-5.5)],
        ["secondary-reverse",Vector3(-7.45,5.02,-4.4),Vector3(-3.7,4.5,-3.5)],
        ["public-bath",Vector3(-2.9,5.02,-7.25),Vector3(-5.9,4.35,-9.9)],
        ["master",Vector3(-.85,5.02,.8),Vector3(-6.0,4.35,-1.15)],
        ["closet",Vector3(-5.9,5.02,2.85),Vector3(-6.0,4.5,4.7)],
        ["master-bath",Vector3(-1.9,5.02,2.85),Vector3(-2.1,4.25,4.4)],
        ["lounge",Vector3(.8,5.02,2.8),Vector3(4.7,4.4,-.4)],
        ["upper-hall",Vector3(-1.15,5.02,-3.6),Vector3(-1.15,4.8,-9.8)]]
    var filter:=OS.get_environment("UPPER_ART_VIEWS")
    for view in views:
        if not filter.is_empty() and String(view[0]) not in filter.split(","):continue
        camera.position=view[1]
        camera.look_at(view[2])
        RenderingServer.set_render_loop_enabled(true)
        for frame in 3:await get_tree().process_frame
        await RenderingServer.frame_post_draw
        var image:=get_viewport().get_texture().get_image()
        var error:=image.save_png(output+"/"+view[0]+".png")
        print("[UPPER-ART-CAPTURE] ",view[0]," save=",error," size=",image.get_size()," camera=",camera.position)
        RenderingServer.set_render_loop_enabled(false)
    get_tree().quit()
