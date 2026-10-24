extends RefCounted
## Whitelisted inert visual graph. Wire data never contains Objects or scripts.
## Geometry/textures are embedded; shaders reference only this installed build.
const MAX_NODES := 12000
const MAX_RESOURCES := 4096
const MAX_VERTICES := 2000000
var last_error := ""
var resources: Array = []
var _ids := {}
var _loaded: Array = []
var _vertices := 0

func encode(root: Node3D) -> Dictionary:
    last_error = ""
    resources = []; _ids = {}; _vertices = 0
    var graph: Array = []
    _encode_node(root, -1, graph)
    if not last_error.is_empty(): return {}
    return {"nodes": graph, "resources": resources}

func _resource(r: Resource) -> int:
    if r == null: return -1
    var identity := r.get_instance_id()
    if _ids.has(identity): return _ids[identity]
    if resources.size() >= MAX_RESOURCES:
        last_error = "visual resource budget"; return -1
    var index := resources.size()
    _ids[identity] = index
    resources.append({})
    var data := {"kind": ""}
    if r is Texture2D:
        data.kind = "texture"
        var image: Image = r.get_image()
        if image == null or image.get_width() > 4096 or image.get_height() > 4096:
            last_error = "unsupported texture image/budget"; return -1
        var png: PackedByteArray = image.save_png_to_buffer()
        if png.is_empty() or png.size() > 16777216:
            last_error = "texture byte budget"; return -1
        data["png"] = png
    elif r is Mesh:
        data.kind = "mesh"; data["surfaces"] = []
        if r is ArrayMesh and r.get_blend_shape_count() != 0:
            last_error = "blend-shape visual requires supported adapter"; return -1
        for i in r.get_surface_count():
            var arrays: Array = r.surface_get_arrays(i)
            _vertices += arrays[Mesh.ARRAY_VERTEX].size()
            if _vertices > MAX_VERTICES:
                last_error = "visual vertex budget"; return -1
            data.surfaces.append([r.surface_get_primitive_type(i) if r is ArrayMesh else Mesh.PRIMITIVE_TRIANGLES, arrays, _resource(r.surface_get_material(i))])
    elif r is Skin:
        data.kind = "skin"; data["binds"] = []
        for i in r.get_bind_count():
            data.binds.append([r.get_bind_bone(i), str(r.get_bind_name(i)), r.get_bind_pose(i)])
    elif r is StandardMaterial3D:
        data.kind = "material"; data["properties"] = {}
        for key in ["albedo_color", "metallic", "roughness", "transparency", "cull_mode", "shading_mode", "vertex_color_use_as_albedo", "emission_enabled", "emission", "emission_energy_multiplier", "normal_enabled", "normal_scale", "uv1_scale", "uv1_offset", "texture_filter", "no_depth_test", "render_priority"]:
            data.properties[key] = r.get(key)
        for key in ["albedo_texture", "normal_texture", "roughness_texture", "metallic_texture", "emission_texture"]:
            data.properties[key] = _texture_path(r.get(key))
    elif r is ShaderMaterial:
        var path: String = r.shader.resource_path if r.shader != null else ""
        if not _safe_path(path, ["gdshader"]):
            last_error = "only installed shader assets are supported"; return -1
        data.kind = "shader"; data["path"] = path; data["parameters"] = {}
        for uniform in r.shader.get_shader_uniform_list():
            var key: String = uniform.name
            var value: Variant = r.get_shader_parameter(key)
            if value is Texture2D:
                data.parameters[key] = {"texture": _texture_path(value)}
            elif not value is Object:
                data.parameters[key] = value
            else:
                last_error = "unsupported shader resource uniform"; return -1
    else:
        last_error = "unsupported visual resource: " + r.get_class(); return -1
    resources[index] = data
    return index

func _texture_path(texture: Texture2D) -> Variant:
    return "" if texture == null else {"ref": _resource(texture)}

func _texture_valid(value: Variant) -> bool:
    if value is String:
        return value.is_empty() or _safe_path(value, ["png", "jpg", "jpeg", "webp", "svg", "tga", "glb", "gltf"])
    if value is Dictionary and value.size() == 1 and value.has("ref"):
        return value.ref is int and value.ref >= 0 and value.ref < resources.size() and resources[value.ref].get("kind") == "texture"
    if not value is Dictionary or value.size() != 1 or not value.get("png") is PackedByteArray: return false
    var png: PackedByteArray = value.png
    if png.size() < 33 or png.size() > 16777216 or png.slice(0, 8) != PackedByteArray([137,80,78,71,13,10,26,10]) or png.slice(12,16).get_string_from_ascii() != "IHDR": return false
    # PNG big-endian dimensions are checked BEFORE its image decompressor.
    var width := int(png[16])*16777216 + int(png[17])*65536 + int(png[18])*256 + png[19]
    var height := int(png[20])*16777216 + int(png[21])*65536 + int(png[22])*256 + png[23]
    return width > 0 and height > 0 and width <= 4096 and height <= 4096

func _texture_load(value: Variant) -> Texture2D:
    if value is Dictionary and value.has("ref"): return _get_resource(value.ref) as Texture2D
    if value is String:
        if value.is_empty(): return null
        var loaded: Resource = load(value)
        if not loaded is Texture2D: last_error = "missing/wrong build texture"; return null
        return loaded
    var image := Image.new()
    if image.load_png_from_buffer(value.png) != OK:
        last_error = "invalid embedded PNG"; return null
    return ImageTexture.create_from_image(image)

func _safe_path(path: String, extensions: Array) -> bool:
    return path.length() < 512 and not "::" in path and path.begins_with("res://") and not ".." in path and not "\\" in path and extensions.has(path.get_slice("::", 0).get_extension().to_lower())

func _encode_node(n: Node3D, parent: int, graph: Array) -> void:
    if graph.size() >= MAX_NODES:
        last_error = "visual node budget"; return
    var row := {"parent": parent, "name": str(n.name), "transform": n.transform, "visible": n.visible, "kind": "node"}
    if n is Skeleton3D:
        row.kind = "skeleton"; row["bones"] = []
        for i in n.get_bone_count():
            row.bones.append([n.get_bone_name(i), n.get_bone_parent(i), n.get_bone_rest(i)])
    elif n is BoneAttachment3D:
        row.kind = "attachment"; row["bone"] = n.bone_name
    elif n is MeshInstance3D:
        row.kind = "mesh"; row["mesh"] = _resource(n.mesh); row["skin"] = _resource(n.skin)
        row["skeleton"] = str(n.skeleton)
        row["material"] = _resource(n.material_override); row["overlay"] = _resource(n.material_overlay)
        row["surfaces"] = []
        for i in n.get_surface_override_material_count(): row.surfaces.append(_resource(n.get_surface_override_material(i)))
        row["layers"] = n.layers; row["shadow"] = n.cast_shadow
    elif n is MultiMeshInstance3D:
        row.kind = "multi"; row["mesh"] = _resource(n.multimesh.mesh) if n.multimesh != null else -1
        row["material"] = _resource(n.material_override); row["instances"] = []
        row["colors"] = false; row["custom"] = false
        if n.multimesh != null:
            row.colors = n.multimesh.use_colors; row.custom = n.multimesh.use_custom_data
            row["visible_count"] = n.multimesh.visible_instance_count
            for i in n.multimesh.instance_count:
                row.instances.append([n.multimesh.get_instance_transform(i), n.multimesh.get_instance_color(i) if row.colors else Color.WHITE, n.multimesh.get_instance_custom_data(i) if row.custom else Color()])
    var index := graph.size()
    graph.append(row)
    for child in n.get_children():
        if child is Node3D: _encode_node(child, index, graph)

func validate(data: Dictionary) -> String:
    if data.size() != 2 or not data.get("nodes") is Array or not data.get("resources") is Array: return "visual schema"
    if data.nodes.is_empty() or data.nodes.size() > MAX_NODES or data.resources.size() > MAX_RESOURCES: return "visual counts"
    resources = data.resources
    var count: int = data.resources.size()
    for entry in resources:
        if not entry is Dictionary: return "resource dictionary"
    var vertex_count := 0
    for i in count:
        var r: Variant = data.resources[i]
        if not r is Dictionary: return "visual resource type"
        match r.get("kind", ""):
            "texture":
                if not _texture_valid({"png": r.get("png")}): return "embedded texture schema"
            "mesh":
                if not r.get("surfaces") is Array or r.surfaces.size() > 128: return "mesh surfaces"
                for s in r.surfaces:
                    if not s is Array or s.size() != 3 or not s[0] is int or s[0] < 0 or s[0] > 4 or not s[1] is Array or s[1].size() != Mesh.ARRAY_MAX or not _ref_valid(s[2], count): return "surface schema"
                    if not s[1][Mesh.ARRAY_VERTEX] is PackedVector3Array: return "mesh vertices"
                    var array_error := _arrays_valid(s[1])
                    if not array_error.is_empty(): return array_error
                    vertex_count += s[1][Mesh.ARRAY_VERTEX].size()
                    if vertex_count > MAX_VERTICES: return "vertex budget"
                    if not _ref_kind(data, s[2], ["material", "shader"]): return "surface material reference"
            "skin":
                if not r.get("binds") is Array or r.binds.size() > 1024: return "skin binds"
                for b in r.binds:
                    if not b is Array or b.size() != 3 or not b[0] is int or b[0] < -1 or b[0] > 1023 or not b[1] is String or b[1].length() > 128 or not b[2] is Transform3D or not b[2].is_finite(): return "skin bind"
            "material":
                if not r.get("properties") is Dictionary or r.properties.size() > 32: return "material properties"
                var allowed := ["albedo_color", "metallic", "roughness", "transparency", "cull_mode", "shading_mode", "vertex_color_use_as_albedo", "emission_enabled", "emission", "emission_energy_multiplier", "normal_enabled", "normal_scale", "uv1_scale", "uv1_offset", "texture_filter", "no_depth_test", "render_priority", "albedo_texture", "normal_texture", "roughness_texture", "metallic_texture", "emission_texture"]
                for key in r.properties:
                    if not key in allowed: return "material property not whitelisted"
                    var v: Variant = r.properties[key]
                    if str(key).ends_with("_texture"):
                        if not _texture_valid(v): return "texture path/image"
                    elif not typeof(v) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_COLOR, TYPE_VECTOR3]: return "material property type"
            "shader":
                if not r.get("path") is String or not _safe_path(r.path, ["gdshader"]) or not r.get("parameters") is Dictionary or r.parameters.size() > 64: return "shader schema"
                for key in r.parameters:
                    if not key is String or key.length() > 128: return "shader uniform name"
                    var v: Variant = r.parameters[key]
                    if v is Dictionary:
                        if v.size() != 1 or not _texture_valid(v.get("texture")): return "shader texture"
                    elif not typeof(v) in [TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_VECTOR2, TYPE_VECTOR3, TYPE_VECTOR4, TYPE_COLOR]: return "shader uniform type"
            _: return "unknown resource"
    var bone_total := 0
    for i in data.nodes.size():
        var n: Variant = data.nodes[i]
        if not n is Dictionary or not n.get("parent") is int or n.parent < -1 or n.parent >= i or ((i == 0) != (n.parent == -1)): return "node parent"
        if not n.get("name") is String or n.name.is_empty() or n.name.length() > 128 or "/" in n.name or ":" in n.name: return "node name"
        if not n.get("transform") is Transform3D or not n.transform.is_finite() or not n.get("visible") is bool: return "node pose"
        match n.get("kind", ""):
            "node": pass
            "attachment":
                if not n.get("bone") is String or n.bone.length() > 128: return "attachment bone"
            "skeleton":
                if not n.get("bones") is Array or n.bones.size() > 1024: return "bone budget"
                bone_total += n.bones.size()
                if bone_total > 8192: return "total bone budget"
                var names := {}
                for j in n.bones.size():
                    var b: Variant = n.bones[j]
                    if not b is Array or b.size() != 3 or not b[0] is String or b[0].is_empty() or names.has(b[0]) or not b[1] is int or b[1] < -1 or b[1] >= j or not b[2] is Transform3D or not b[2].is_finite(): return "bone schema"
                    names[b[0]] = true
            "mesh":
                for pair in [["mesh", ["mesh"]], ["skin", ["skin"]], ["material", ["material", "shader"]], ["overlay", ["material", "shader"]]]:
                    if not _ref_kind(data, n.get(pair[0]), pair[1]): return "mesh resource reference"
                if not n.get("skeleton") is String or n.skeleton.length() > 512 or not n.get("surfaces") is Array or n.surfaces.size() > 128: return "mesh node schema"
                for ref in n.surfaces:
                    if not _ref_kind(data, ref, ["material", "shader"]): return "override material reference"
                if not n.get("layers") is int or not n.get("shadow") is int or n.shadow < 0 or n.shadow > 3: return "mesh rendering flags"
            "multi":
                if not _ref_kind(data, n.get("mesh"), ["mesh"]) or not _ref_kind(data, n.get("material"), ["material", "shader"]) or not n.get("instances") is Array or n.instances.size() > 100000 or not n.get("colors") is bool or not n.get("custom") is bool or not n.get("visible_count", -1) is int: return "multimesh schema"
                for instance in n.instances:
                    if not instance is Array or instance.size() != 3 or not instance[0] is Transform3D or not instance[0].is_finite() or not instance[1] is Color or not instance[2] is Color: return "multimesh instance"
            _: return "unknown node"
    return ""

func _arrays_valid(arrays: Array) -> String:
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    if vertices.is_empty(): return "empty vertices"
    var count := vertices.size()
    for v in vertices:
        if not v.is_finite(): return "nonfinite mesh vertex"
    for slot in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_INDEX]:
        var value: Variant = arrays[slot]
        if value == null: continue
        var expected := TYPE_PACKED_VECTOR3_ARRAY
        if slot == Mesh.ARRAY_COLOR: expected = TYPE_PACKED_COLOR_ARRAY
        elif slot in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]: expected = TYPE_PACKED_VECTOR2_ARRAY
        elif slot in [Mesh.ARRAY_TANGENT, Mesh.ARRAY_WEIGHTS]: expected = TYPE_PACKED_FLOAT32_ARRAY
        elif slot in [Mesh.ARRAY_BONES, Mesh.ARRAY_INDEX]: expected = TYPE_PACKED_INT32_ARRAY
        if typeof(value) != expected: return "mesh array type"
        if slot == Mesh.ARRAY_INDEX:
            if value.size() > 6000000: return "mesh index budget"
            for index in value:
                if index < 0 or index >= count: return "mesh index bounds"
        elif slot in [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
            if not value.size() in [count*4,count*8]: return "skin array length"
            for weight in value:
                if not is_finite(float(weight)) or weight < 0: return "invalid skin value"
        elif value.size() != count * (4 if slot == Mesh.ARRAY_TANGENT else 1): return "mesh attribute length"
    if (arrays[Mesh.ARRAY_BONES] == null) != (arrays[Mesh.ARRAY_WEIGHTS] == null): return "unpaired skin arrays"
    if arrays[Mesh.ARRAY_BONES] != null and arrays[Mesh.ARRAY_BONES].size() != arrays[Mesh.ARRAY_WEIGHTS].size(): return "skin width mismatch"
    for slot in [Mesh.ARRAY_CUSTOM0,Mesh.ARRAY_CUSTOM1,Mesh.ARRAY_CUSTOM2,Mesh.ARRAY_CUSTOM3]:
        if arrays[slot] != null: return "unsupported custom mesh format"
    return ""

func _ref_valid(value: Variant, size: int) -> bool:
    return value is int and value >= -1 and value < size

func _ref_kind(data: Dictionary, value: Variant, kinds: Array) -> bool:
    return _ref_valid(value, data.resources.size()) and (value == -1 or (data.resources[value] is Dictionary and kinds.has(data.resources[value].get("kind", ""))))

func decode(data: Dictionary) -> Node3D:
    last_error = validate(data)
    if not last_error.is_empty(): return null
    resources = data.resources; _loaded = []; _loaded.resize(resources.size())
    # Resources are constructed in dependency order, never recursively through file-supplied classes.
    for kind in ["texture", "material", "shader", "skin", "mesh"]:
        for i in resources.size():
            if resources[i].kind == kind: _loaded[i] = _decode_resource(resources[i])
    if not last_error.is_empty(): return null
    var nodes: Array[Node3D] = []
    for row in data.nodes:
        var node: Node3D
        match row.kind:
            "mesh":
                var m := MeshInstance3D.new()
                m.mesh = _get_resource(row.mesh); m.skin = _get_resource(row.skin); m.skeleton = NodePath(row.skeleton)
                m.material_override = _get_resource(row.material); m.material_overlay = _get_resource(row.overlay)
                m.layers = row.layers; m.cast_shadow = row.shadow
                for i in row.surfaces.size(): m.set_surface_override_material(i, _get_resource(row.surfaces[i]))
                node = m
            "skeleton":
                var sk := Skeleton3D.new()
                for b in row.bones:
                    sk.add_bone(b[0]); sk.set_bone_parent(sk.get_bone_count()-1, b[1]); sk.set_bone_rest(sk.get_bone_count()-1, b[2])
                node = sk
            "attachment":
                var a := BoneAttachment3D.new(); a.bone_name = row.bone; node = a
            "multi":
                var m := MultiMeshInstance3D.new()
                m.multimesh = MultiMesh.new(); m.multimesh.transform_format = MultiMesh.TRANSFORM_3D
                m.multimesh.use_colors = row.colors; m.multimesh.use_custom_data = row.custom
                m.multimesh.mesh = _get_resource(row.mesh); m.material_override = _get_resource(row.material)
                m.multimesh.instance_count = row.instances.size(); m.multimesh.visible_instance_count = row.get("visible_count", -1)
                for i in row.instances.size():
                    m.multimesh.set_instance_transform(i, row.instances[i][0])
                    if row.colors: m.multimesh.set_instance_color(i, row.instances[i][1])
                    if row.custom: m.multimesh.set_instance_custom_data(i, row.instances[i][2])
                node = m
            _: node = Node3D.new()
        node.name = row.name; node.transform = row.transform; node.visible = row.visible
        if row.parent != -1: nodes[row.parent].add_child(node)
        nodes.append(node)
    _loaded = []; resources = []
    return nodes[0]

func _get_resource(index: int) -> Resource:
    return null if index == -1 else _loaded[index]

func _decode_resource(data: Dictionary) -> Resource:
    match data.kind:
        "texture":
            return _texture_load({"png": data.png})
        "mesh":
            var mesh := ArrayMesh.new()
            for surface in data.surfaces:
                var flags := 0
                if surface[1][Mesh.ARRAY_BONES] != null and surface[1][Mesh.ARRAY_BONES].size() == surface[1][Mesh.ARRAY_VERTEX].size()*8: flags = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
                mesh.add_surface_from_arrays(surface[0], surface[1], [], {}, flags)
                mesh.surface_set_material(mesh.get_surface_count()-1, _get_resource(surface[2]))
            return mesh
        "skin":
            var skin := Skin.new(); skin.set_bind_count(data.binds.size())
            for i in data.binds.size():
                skin.set_bind_bone(i, data.binds[i][0]); skin.set_bind_name(i, data.binds[i][1]); skin.set_bind_pose(i, data.binds[i][2])
            return skin
        "material":
            var material := StandardMaterial3D.new()
            for key in data.properties:
                var value: Variant = data.properties[key]
                if str(key).ends_with("_texture"):
                    value = _texture_load(value)
                material.set(key, value)
            return material
        "shader":
            var shader: Resource = load(data.path)
            if not shader is Shader: last_error = "missing installed shader"; return null
            var material := ShaderMaterial.new(); material.shader = shader
            for key in data.parameters:
                var value: Variant = data.parameters[key]
                if value is Dictionary:
                    value = _texture_load(value.texture)
                material.set_shader_parameter(key, value)
            return material
    return null
