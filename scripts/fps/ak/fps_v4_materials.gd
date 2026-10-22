extends RefCounted
## FPS-only original procedural PBR tiles; no shared character materials are modified.
const SHADER=preload("res://scripts/fps/ak/fps_v4_surface.gdshader")
const TILES="res://assets/fps/ak/hands_v4/material_tiles.json"
static func apply(arms:Node) -> void:
    var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(TILES))
    var textures={}
    for key in doc.textures_png_base64:
        var image:=Image.new()
        var error:=image.load_png_from_buffer(Marshalls.base64_to_raw(doc.textures_png_base64[key]))
        if error!=OK:push_error("FPS v4 tile decode failed: "+key);return
        image.generate_mipmaps()
        textures[key]=ImageTexture.create_from_image(image)
    _walk(arms,textures)
static func _walk(node:Node,textures:Dictionary) -> void:
    if node is MeshInstance3D and node.name in ["FPS_Gloves","FPS_Sleeves"]:
        var mat:=ShaderMaterial.new();mat.shader=SHADER
        mat.set_shader_parameter("clothing",node.name=="FPS_Sleeves")
        for key in textures:mat.set_shader_parameter(key,textures[key])
        node.material_override=mat
    for child in node.get_children():_walk(child,textures)
