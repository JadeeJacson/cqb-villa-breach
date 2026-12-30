extends RefCounted
## Optional shared artwork-only cache; callers retain independent ShaderMaterial instances.
const TILES := "res://assets/fps/ar/arm_materials/material_tiles.json"
const KEYS := ["fabric_detail", "fabric_normal", "leather_detail", "leather_normal"]
static var _cache: Dictionary = {}

static func textures() -> Dictionary:
    if _cache.size() == KEYS.size():
        return _cache.duplicate()
    var doc = JSON.parse_string(FileAccess.get_file_as_string(TILES))
    if not doc is Dictionary or not doc.get("textures_png_base64") is Dictionary:
        push_error("Shared arm art tiles have invalid document"); return {}
    var tiles: Dictionary = doc["textures_png_base64"]
    if tiles.size() != KEYS.size():
        push_error("Shared arm art tiles have unexpected keys"); return {}
    var loaded: Dictionary = {}
    for key in KEYS:
        if not tiles.get(key) is String:
            push_error("Shared arm art tile missing: " + key); return {}
        var image := Image.new()
        if image.load_png_from_buffer(Marshalls.base64_to_raw(tiles[key])) != OK:
            push_error("Shared arm art tile decode failed: " + key); return {}
        if image.get_size() != Vector2i(1024, 1024):
            push_error("Shared arm art tile dimensions invalid: " + key); return {}
        if image.generate_mipmaps() != OK:
            push_error("Shared arm art tile mipmap generation failed: " + key); return {}
        loaded[key] = ImageTexture.create_from_image(image)
        if loaded[key] == null:
            push_error("Shared arm art texture creation failed: " + key); return {}
    # Publish only complete data. Dictionary copies protect keys; image identities are shared.
    _cache = loaded
    return _cache.duplicate()
