extends Node3D
## Environment-only Godot captures at standing eye height, not combat acceptance.
const Builder=preload("res://scripts/world/villa_west_builder.gd")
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
    var clip:=AABB(Vector3(-8.3,-.3,-14.3),Vector3(8.6,3.66,11.6))
    for mesh in sample.visual.find_children("*","MeshInstance3D",true,false):
        authored[mesh]=mesh.visible
        var bounds: AABB=mesh.global_transform*mesh.get_aabb()
        mesh.visible=mesh.visible and clip.intersects(bounds)  # Never resurrect hidden coarse envelope boxes.
    for id in sample.doors:sample.doors[id].visible=id in sample.west_spec.door_portals
    for light in sample.lights:light.visible=String(light.name) in ["M1Fill_west_hall","M1Fill_west_study","M1Fill_west_storage"]
    _decode(sample.visual)
    for id in sample.west_spec.door_portals:_decode(sample.doors[id])
    var camera:=Camera3D.new()
    camera.fov=75
    camera.near=.05
    add_child(camera)
    camera.current=true
    get_window().size=Vector2i(960,540)
    get_viewport().positional_shadow_atlas_size=2048
    sample.environment.ssao_enabled=false
    sample.environment.glow_enabled=false
    var output:=OS.get_environment("WEST_ART_OUTPUT")
    if output.is_empty():output="/data/qa-west/art1"
    DirAccess.make_dir_recursive_absolute(output)
    var views: Array=[
        ["study",Vector3(-3.2,1.62,-8.75),Vector3(-5.65,1.1,-10.35)],
        ["study-reverse",Vector3(-7.4,1.62,-9.1),Vector3(-3.3,1.25,-9.8)],
        ["storage",Vector3(-1.2,1.62,-11.9),Vector3(-5,1.0,-13.3)],
        ["hall",Vector3(-1.1,1.62,-4),Vector3(-1.1,1.25,-9.8)],
        ["study-stair",Vector3(-2.8,1.62,-7),Vector3(-6.6,-1.4,-7)]]
    var filter:=OS.get_environment("WEST_ART_VIEWS")
    for view in views:
        if not filter.is_empty() and String(view[0]) not in filter.split(","):continue
        if view[0]=="study-stair":
            for mesh in sample.b1_visual.find_children("*","MeshInstance3D",true,false):mesh.visible=authored.get(mesh,false)
            for light in sample.lights:
                if String(light.name).begins_with("B1Light_"):light.visible=true
            _decode(sample.b1_visual)
        camera.position=view[1]
        camera.look_at(view[2])
        RenderingServer.set_render_loop_enabled(true)
        for frame in 3:await get_tree().process_frame
        await RenderingServer.frame_post_draw
        var image:=get_viewport().get_texture().get_image()
        var error:=image.save_png(output+"/"+view[0]+".png")
        print("[WEST-ART-CAPTURE] ",view[0]," save=",error," size=",image.get_size()," camera=",camera.position)
        RenderingServer.set_render_loop_enabled(false)
    get_tree().quit()
