extends RefCounted
## FPS 手臂材质装配（材质精修推广，源自 AR 家族样板 fps_ar_materials）：
## 只作用于调用视图自己的手臂实例，不改 ak/fps_v4_materials 与 hands_v4
## 共享资产，AK 视图不调用本模块、不受影响。
## 贴图真源与 AR 家族共用一份：tools/fps/gen_ar_arm_tiles.py 程序化生成的
## 1024 级 PBR 图（assets/fps/ar/arm_materials/material_tiles.json）。
const SHADER = preload("res://scripts/fps/arms/fps_arm_surface.gdshader")
const TILES := "res://assets/fps/ar/arm_materials/material_tiles.json"
const SHARED_TILES = preload("res://scripts/fps/arms/fps_arm_tile_cache.gd")
static var _tex_cache: Dictionary = {}

static func _textures() -> Dictionary:
    if OS.get_environment("CQB_FPS_ARM_SHARED_TEXTURES") == "1":
        var shared := SHARED_TILES.textures()
        if not shared.is_empty(): return shared
    if not _tex_cache.is_empty(): return _tex_cache
    publish_images(decode_images())
    return _tex_cache

static func needs_images() -> bool:
    return _tex_cache.is_empty() and OS.get_environment("CQB_FPS_ARM_SHARED_TEXTURES") != "1"

## No scene, rendering or shared cache access here. May run on a loader thread.
static func decode_images() -> Dictionary:
    var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(TILES))
    if not doc is Dictionary or not doc.get("textures_png_base64") is Dictionary:
        push_error("FPS arm tile document missing")
        return {}
    var images := {}
    for key in SHARED_TILES.KEYS:
        var encoded: Variant = doc.textures_png_base64.get(key)
        var image := Image.new()
        if not encoded is String or image.load_png_from_buffer(Marshalls.base64_to_raw(encoded))!=OK or image.generate_mipmaps()!=OK:
            push_error("FPS arm tile decode failed: "+key)
            return {}
        images[key] = image
    return images

## Publish only a complete set on the main thread. Each view owns its material.
static func publish_images(images: Dictionary) -> void:
    if not _tex_cache.is_empty() or images.size()!=SHARED_TILES.KEYS.size():return
    var textures := {}
    for key in SHARED_TILES.KEYS:
        var texture := ImageTexture.create_from_image(images[key])
        if texture==null:
            push_error("FPS arm tile upload failed: "+key)
            return
        textures[key] = texture
    _tex_cache = textures

static func apply(arms: Node) -> void:
    _walk(arms, _textures())

static func _walk(node: Node, textures: Dictionary) -> void:
    if node is MeshInstance3D and node.name in ["FPS_Gloves", "FPS_Sleeves"]:
        var mat := ShaderMaterial.new(); mat.shader = SHADER
        mat.set_shader_parameter("clothing", node.name == "FPS_Sleeves")
        for key in textures: mat.set_shader_parameter(key, textures[key])
        node.material_override = mat
    for child in node.get_children(): _walk(child, textures)

## 指甲掩码：把指尖背侧一小片写进 COLOR.b，供 glove 着色器分支独立粗糙度/高光。
## 资产本身没有指甲几何/掩码通道（手套网格 COLOR.b 恒 0），故运行时按骨骼几何派生：
## 主导绑定为 finger*-3（末节指骨）、位于指尖区、且在掌法线背侧的顶点。
## 掌法线的正负用既有指节掩码（COLOR.g，指节必在手背侧）自校准，避免坐标系镜像歧义。
static func mark_nails(mi: MeshInstance3D) -> Dictionary:
    if mi == null or mi.skin == null or mi.has_meta("arm_nail_mask"): return {}
    var skin := mi.skin
    var arrays := (mi.mesh as ArrayMesh).surface_get_arrays(0)
    var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
    var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
    var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
    if colors.size() != verts.size(): return {}
    var per := bones.size() / verts.size()
    var rep := {"marked": 0, "per_finger": {}}
    # 骨头位置取绑定空间（Skin 绑定姿态的逆原点），与网格顶点同框；
    # 用骨骼 global rest 会隔着场景根的 (x,z) 取反变换，量纲全错（第一版实测 marked=0）。
    var bind_head := {}
    for i in skin.get_bind_count():
        bind_head[String(skin.get_bind_name(i))] = skin.get_bind_pose(i).affine_inverse().origin
    for side in ["L", "R"]:
        var head := {}
        for n in ["wrist", "metacarpal1", "metacarpal2", "metacarpal3", "metacarpal4",
                "finger1-1", "finger1-2", "finger1-3", "finger2-1", "finger2-2", "finger2-3",
                "finger3-1", "finger3-2", "finger3-3", "finger4-1", "finger4-2", "finger4-3",
                "finger5-1", "finger5-2", "finger5-3"]:
            if bind_head.has(n + "." + side): head[n] = bind_head[n + "." + side]
        if head.size() < 20: continue
        var center: Vector3 = (head["metacarpal1"] + head["metacarpal2"] + head["metacarpal3"] + head["metacarpal4"]) * 0.25
        var fwd: Vector3 = (head["finger3-1"] - head["wrist"]).normalized()
        var sidev: Vector3 = head["finger2-1"] - head["finger5-1"]
        var nrm: Vector3 = sidev.cross(fwd).normalized()
        # 自校准：指节掩码顶点（COLOR.g>0.25、本侧）的平均掌法线偏移必须为正（手背侧）。
        var ksum := 0.0; var kcnt := 0
        for i in verts.size():
            if colors[i].g <= 0.25: continue
            var nm := String(skin.get_bind_name(_dominant(bones, weights, i, per)))
            if not nm.ends_with("." + side): continue
            ksum += (verts[i] - center).dot(nrm); kcnt += 1
        if kcnt == 0: continue
        var sign := 1.0 if ksum / kcnt > 0.0 else -1.0
        var dorsal: Vector3 = nrm * sign
        for f in range(1, 6):
            var h2: Vector3 = head["finger%d-2" % f]
            var h3: Vector3 = head["finger%d-3" % f]
            var axis: Vector3 = (h3 - h2).normalized()
            var cnt := 0
            for i in verts.size():
                var nm := String(skin.get_bind_name(_dominant(bones, weights, i, per)))
                if nm != "finger%d-3.%s" % [f, side]: continue
                var along := (verts[i] - h3).dot(axis)
                if along < -0.004 or along > 0.027: continue
                var radial: Vector3 = verts[i] - (h3 + axis * clampf(along, 0.0, 0.03))
                if radial.length() > 0.017: continue
                var d := radial.dot(dorsal)
                if d <= 0.0028: continue
                var c := colors[i]
                c.b = clampf((d - 0.0028) / 0.0035, 0.25, 1.0)
                colors[i] = c
                cnt += 1
            rep.per_finger["%s%d" % [side, f]] = cnt
            rep.marked += cnt
    var arrays2 := arrays.duplicate(true)
    arrays2[Mesh.ARRAY_COLOR] = colors
    var derived := ArrayMesh.new()
    derived.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays2)
    derived.surface_set_material(0, (mi.mesh as ArrayMesh).surface_get_material(0))
    mi.mesh = derived
    mi.set_meta("arm_nail_mask", true)
    return rep

static func _dominant(bones: PackedInt32Array, weights: PackedFloat32Array, i: int, per: int) -> int:
    var dom := -1; var dw := -1.0
    for k in per:
        if weights[i * per + k] > dw: dw = weights[i * per + k]; dom = bones[i * per + k]
    return dom
