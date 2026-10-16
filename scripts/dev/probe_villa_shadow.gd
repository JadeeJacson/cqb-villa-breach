extends Node3D
## DIAGNOSTIC ONLY: controlled whole-scene A/B; disabled effects are NEVER acceptance evidence.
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
func collect(node: Node, lights: Array, materials: Dictionary) -> void:
    if node is Light3D:lights.append([node,node.shadow_enabled])
    if node is MeshInstance3D and node.mesh!=null:
        for i in node.mesh.get_surface_count():
            var mat=node.get_active_material(i)
            if mat is StandardMaterial3D:materials[mat]=mat.normal_enabled
    for child in node.get_children():collect(child,lights,materials)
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
    get_window().size=Vector2i(640,360)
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
    var lights: Array=[]
    var materials: Dictionary={}
    collect(sample.root,lights,materials)
    var msaa=get_viewport().msaa_3d
    camera.position=Vector3(-7.4,1.62,-3.65)
    camera.look_at(Vector3(-4.8,1.1,-5.6))
    inspection.visible=false
    var courtyard: Light3D=sample.exterior_lights[0]
    print("[R1-ISOLATION] courtyard defaults bias=",courtyard.shadow_bias," normal_bias=",courtyard.shadow_normal_bias," blur=",courtyard.shadow_blur)
    var old_bias=courtyard.shadow_bias
    var old_normal=courtyard.shadow_normal_bias
    var selected:=OS.get_environment("ROUND1_PROBE_MODES")
    for mode in ["courtyard-no-shadow","bias-003","bias-006","bias-010","bias-014","bias-020","bias-040","bias-080","normal-2"]:
        if not selected.is_empty() and mode not in selected.split(","):continue
        for pair in lights:pair[0].shadow_enabled=pair[1]
        courtyard.shadow_enabled=mode!="courtyard-no-shadow"
        courtyard.shadow_bias={"bias-003":.03,"bias-006":.06,"bias-010":.10,"bias-014":.14,"bias-020":.20,"bias-040":.4,"bias-080":.8}.get(mode,.03)
        courtyard.shadow_normal_bias=2.0 if mode=="normal-2" else old_normal
        for mat in materials:mat.normal_enabled=false if mode=="no-normals" else materials[mat]
        get_viewport().msaa_3d=Viewport.MSAA_DISABLED if mode=="no-msaa" else msaa
        RenderingServer.set_render_loop_enabled(true)
        for frame in 1:await get_tree().process_frame
        await RenderingServer.frame_post_draw
        var image:=get_viewport().get_texture().get_image()
        var error:=image.save_png(output+"/"+mode+".png")
        print("[R1-ISOLATION] ",mode," save=",error," size=",image.get_size()," world_lights=",lights.size()," materials=",materials.size()," msaa=",get_viewport().msaa_3d)
        RenderingServer.set_render_loop_enabled(false)
        if error!=OK:get_tree().quit(2);return
    get_tree().quit()
