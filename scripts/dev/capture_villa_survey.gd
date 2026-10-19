extends Node3D
## Courtyard four-view visual QA only; full scene retained, NOT Player/AI acceptance.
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
    # Full scene retained. Standard night views plus explicitly labeled inspection lighting.
    # West/side use a camera inspection torch with production Player light parameters.
    # Roof only raises ambient for mesh/material review, NOT a normal-night acceptance frame.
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
    var inspection:=SpotLight3D.new()
    inspection.light_color=Color(1.0,.95,.82)
    inspection.light_energy=2.4
    inspection.spot_range=24.0
    inspection.spot_angle=33.0
    inspection.shadow_enabled=true
    camera.add_child(inspection)
    inspection.position=Vector3(.22,-.18,0)
    var night_ambient: float=sample.environment.ambient_light_energy
    var output:=OS.get_environment("ROUND1_ART_OUTPUT")
    if output.is_empty():output="/data/qa-exterior/art1"
    DirAccess.make_dir_recursive_absolute(output)
    var views: Array=[
        ["study-overview",Vector3(-5,1.62,-8.5),Vector3(-7,1.0,-10)],
        ["master-overview",Vector3(-4,5.02,-.3),Vector3(-6,4.4,1.5)],
        ["bath-overview",Vector3(-5,5.02,-8.7),Vector3(-7,4.3,-10)],
        ["lounge-overview",Vector3(3,5.02,1.6),Vector3(5,4.4,3.8)],
        ["terrace-overview",Vector3(3,5.02,6.2),Vector3(.8,4.4,7.8)],
        ["b1-wine-overview",Vector3(-1.5,-1.58,-5.5),Vector3(-3,-2.1,-6.8)],
        ["b1-lounge-overview",Vector3(-7.8,-1.58,-3.4),Vector3(-5.6,-2.1,-4.5)],
        ["b1-utility-overview",Vector3(-6,-1.58,-12.5),Vector3(-7.8,-2.1,-13.6)]]
    var filter:=OS.get_environment("ROUND1_ART_VIEWS")
    for view in views:
        if not filter.is_empty() and String(view[0]) not in filter.split(","):continue
        camera.fov=90 if view[0]=="terrace" else 75
        inspection.visible=view[0] in ["west-facade","side"]
        sample.environment.ambient_light_energy=.8 if view[0]=="roof-inspection" else night_ambient
        camera.position=view[1]
        camera.look_at(view[2])
        RenderingServer.set_render_loop_enabled(true)
        for frame in 1:await get_tree().process_frame
        await RenderingServer.frame_post_draw
        var image:=get_viewport().get_texture().get_image()
        var error:=image.save_png(output+"/"+view[0]+".png")
        print("[EXTERIOR-ART-CAPTURE] ",view[0]," save=",error," size=",image.get_size()," camera=",camera.position," fov=",camera.fov," inspection_torch=",inspection.visible," ambient=",sample.environment.ambient_light_energy)
        RenderingServer.set_render_loop_enabled(false)
    get_tree().quit()
