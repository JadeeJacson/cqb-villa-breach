extends SceneTree
## Exercise the four café layouts from the shipping mall data, not hand-placed samples.
const Dressing := preload("res://scripts/world/mall_reset/mall_reset_dressing.gd")
var checks := 0
var failed := 0
func _initialize() -> void: _run.call_deferred()
func _ok(good: bool, label: String) -> void:
    checks += 1
    if not good:
        failed += 1
        print("CAFE_FAIL ",label)

func _run() -> void:
    var dressing := Dressing.new()
    dressing.catalog = JSON.parse_string(FileAccess.get_file_as_string(Dressing.ROOT+"retail.json")).kinds
    var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/mall_reset/mall_reset.level.json"))
    var floors := {}
    for level: Dictionary in spec.floors: floors[level.id] = float(level.elevation)
    var atlas: Texture2D
    var print_material: StandardMaterial3D
    var quarters := {}
    var n := 0
    var imported := 0
    for room: Dictionary in spec.rooms:
        if room.purpose != "cafe": continue
        n += 1
        var host := Node3D.new()
        root.add_child(host)
        var b: Array = room.bounds
        var center := Vector3((b[0]+b[1])*.5,floors[room.floor],(b[2]+b[3])*.5)
        dressing._cafe(host,center,center.y,room.floor)
        var actual := {}
        for child in host.get_children():
            actual[child.scene_file_path.get_file().get_basename()] = child
        var stand := actual.get("menu_clip_stand_real") as Node3D
        var counter := actual.get("shop_counter_real") as Node3D
        for key: String in ["menu_clip_stand_real","checkout_terminal_real","retail_paper_cup_stack_real"]:
            var item := actual.get(key) as Node3D
            _ok(item != null and counter != null and _rests_on(counter,item), room.id+" "+key+" base meets the actual tabletop on all four sides")
        _ok(stand != null, room.id+" retains real imported metal stand")
        if stand == null: continue
        var cards := stand.find_children("SeasonalMenuCard","MeshInstance3D",false,false)
        _ok(cards.size() == 1, room.id+" a single paper menu is mounted in the empty clip")
        if cards.size() != 1: continue
        var mi := cards[0] as MeshInstance3D
        imported += 1
        var bb := mi.transform * mi.mesh.get_aabb()
        _ok(bb.position.y > .04 and bb.end.y > .2415 and bb.end.y < .260 and bb.position.z >= .005 and bb.end.z < .006, room.id+" sheet clears upright and tucks beneath existing jaw")
        _ok(absf(bb.size.x / bb.size.y - .75) < .01 and bb.size.z < .001, room.id+" printed stock has the original art aspect and submillimetre thickness")
        _ok(stand.find_children("*","CollisionObject3D",true,false).is_empty() and mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, room.id+" decorative only, no new collision or shadow caster")
        var a: Array = mi.mesh.surface_get_arrays(0)
        var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
        var norm: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
        var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
        var front_min := Vector2.ONE
        var front_max := Vector2.ZERO
        var paper_uvs: Array[Vector2] = []
        var face_ok := true
        var expected_x := 0.0 if room.floor in ["b1","2f"] else .5
        var expected_y := 0.0 if room.floor in ["b1","1f"] else .5
        for i in v.size():
            if norm[i].z > .95:
                front_min = front_min.min(uv[i])
                front_max = front_max.max(uv[i])
                var cu := (uv[i].x - expected_x) * 2
                var cv := (uv[i].y - expected_y) * 2
                face_ok = face_ok and ((v[i].x < 0) == (cu < .5)) and ((v[i].y > 0) == (cv < .5))
            else:
                paper_uvs.append(uv[i])
        _ok(face_ok and front_min.x > expected_x and front_min.y > expected_y and (front_max-front_min).length() > .68, room.id+" distinct print faces customer, upright and not mirrored")
        _ok(not paper_uvs.is_empty() and paper_uvs.all(func(x: Vector2)->bool: return x.is_equal_approx(paper_uvs[0])), room.id+" backs and cut edges use blank paper rather than mirrored print")
        var mat := mi.get_active_material(0) as StandardMaterial3D
        _ok(mat != null and mat.albedo_texture != null and mat.roughness > .8 and not mat.emission_enabled, room.id+" unlit printing ink is a matte, normally shaded surface")
        if mat != null and mat.albedo_texture != null:
            if atlas == null:
                atlas=mat.albedo_texture
                print_material=mat
            _ok(mat == print_material and mat.albedo_texture == atlas, room.id+" all variants reuse one material and one atlas")
        quarters[front_min]=true
    _ok(n == 4 and imported == 4, "all cafés from the real mall spec gained a card")
    _ok(quarters.size() == 4, "four distinct floor editions")
    if atlas != null:
        var tex := atlas.get_image()
        _ok(tex != null and tex.get_size() == Vector2i(768,1024) and tex.has_mipmaps(), "printed atlas is mipmapped at its real dimensions")
    print("[CAFE-PRINT] checks=%d failed=%d" % [checks,failed])
    quit(mini(failed,1))

func _native_mesh(model: Node3D) -> MeshInstance3D:
    if model is MeshInstance3D: return model as MeshInstance3D
    for mi in model.find_children("*", "MeshInstance3D", true, false):
        if mi.name != "SeasonalMenuCard": return mi as MeshInstance3D
    return null

# Ray-test the visible triangle surface, rather than trusting a nominal counter height/extent.
func _rests_on(counter: Node3D, item: Node3D) -> bool:
    var top := _native_mesh(counter)
    var child := _native_mesh(item)
    if top == null or child == null: return false
    var bb := child.global_transform * child.get_aabb()
    var face := top.mesh.get_faces()
    var tx := top.global_transform
    for x in [bb.position.x,bb.end.x]:
        for z in [bb.position.z,bb.end.z]:
            var start := Vector3(x,bb.position.y+.25,z)
            var highest := -INF
            for i in range(0,face.size(),3):
                var p: Variant = Geometry3D.ray_intersects_triangle(start, Vector3.DOWN, tx*face[i], tx*face[i+1], tx*face[i+2])
                if p != null: highest = maxf(highest,(p as Vector3).y)
            if not is_finite(highest) or absf(highest - bb.position.y) > .001: return false
    return true
