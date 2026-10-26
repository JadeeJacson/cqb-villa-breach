extends SceneTree
## 模型质量盘点截图：候选模型 / 生产在用模型 / 白盒回退几何，每套三视角。
## 运行：Godot --path . --script tools/art/render_weapon_model_review.gd
## 输出：_scratch/weapon-model-review/<name>_<angle>.png

const RealisticAsset := preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
const CS01Asset := preload("res://scripts/weapons/labs/cs01_candidate_asset.gd")
const ShotgunAsset := preload("res://scripts/weapons/labs/realistic_shotgun_asset.gd")
const PistolAsset := preload("res://scripts/weapons/labs/pistol_weapon_asset.gd")
const M870Model := preload("res://scripts/weapons/m870_model.gd")
const GunKit := preload("res://scripts/weapons/gun_kit.gd")

const ANGLES := {"front34": deg_to_rad(38.0), "side": deg_to_rad(90.0), "rear34": deg_to_rad(152.0)}
const ELEV := deg_to_rad(14.0)


func _initialize() -> void:
    call_deferred("run")


func run() -> void:
    var dir := ProjectSettings.globalize_path("res://_scratch/weapon-model-review")
    DirAccess.make_dir_recursive_absolute(dir)
    var stage := Node3D.new()
    root.add_child(stage)
    _stage_env(stage)
    var cases: Array = []
    for family in ["ar", "ak", "smg", "br01"]:
        cases.append([family, func(): return RealisticAsset.instantiate_checked(family)])
    cases.append(["cs01", func(): return CS01Asset.instantiate_checked("cs01")])
    cases.append(["shotgun", func(): return ShotgunAsset.instantiate_checked()])
    cases.append(["pistol", func(): return PistolAsset.load_checked()])
    cases.append(["m870_user", _m870_case])
    for kind in ["smg", "sawed", "launcher"]:
        cases.append(["fallback_" + kind, _fallback_case.bind(kind)])
    cases.append(["knife_dagger", _knife_case])
    var report := {}
    for entry in cases:
        var name: String = entry[0]
        var result: Dictionary = entry[1].call()
        var model: Node3D = result.get("root")
        if model == null:
            report[name] = {"error": str(result.get("failures", result))}
            continue
        var errors: Array = result.get("failures", [])
        model.name = "review_model"
        stage.add_child(model)
        await _capture(model, name, dir)
        model.queue_free()
        await process_frame
        report[name] = {"ok": errors.is_empty(), "failures": errors}
    FileAccess.open(dir + "/report.json", FileAccess.WRITE).store_string(JSON.stringify(report, "  "))
    print("WEAPON_MODEL_REVIEW_DONE ", JSON.stringify(report))
    quit(0)


func _m870_case() -> Dictionary:
    var adapter := M870Model.new()
    if not adapter.build():
        return {"root": null, "failures": [adapter.failure]}
    return {"root": adapter, "failures": []}


func _fallback_case(kind: String) -> Dictionary:
    var model := Node3D.new()
    GunKit.build(kind, model)
    GunKit.build_accessories(false, model, kind)
    return {"root": model, "failures": []}


func _knife_case() -> Dictionary:
    if not ResourceLoader.exists("res://assets/fps/knife/dagger.gltf"):
        return {"root": null, "failures": ["missing dagger.gltf"]}
    return {"root": load("res://assets/fps/knife/dagger.gltf").instantiate(), "failures": []}


func _stage_env(stage: Node3D) -> void:
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-38, 32, 0)
    sun.light_energy = 2.6
    stage.add_child(sun)
    var fill := DirectionalLight3D.new()
    fill.rotation_degrees = Vector3(-12, -140, 0)
    fill.light_energy = 1.1
    stage.add_child(fill)
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color(0.28, 0.31, 0.36)
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.55, 0.58, 0.64)
    env.ambient_light_energy = 1.6
    var we := WorldEnvironment.new()
    we.environment = env
    stage.add_child(we)
    var cam := Camera3D.new()
    cam.fov = 40.0
    cam.name = "ReviewCam"
    stage.add_child(cam)
    cam.make_current()


## 把模型摆正（贴地、绕原点居中）后从三个水平角 + 一个枪口特写拍照。
func _capture(model: Node3D, name: String, dir: String) -> void:
    var aabb := _combined_aabb(model)
    if aabb.size.length() < 0.001:
        print("REVIEW_DEBUG ", name, " EMPTY AABB")
        return
    print("REVIEW_DEBUG ", name, " aabb=", aabb, " meshes=", _count_meshes(model))
    var center := aabb.get_center()
    model.position = -center
    model.position.y += aabb.size.y * 0.5
    var radius: float = maxf(aabb.size.x, aabb.size.z) * 0.5
    var dist: float = radius * 2.9 + aabb.size.y
    var cam: Camera3D = model.get_parent().get_node("ReviewCam")
    for i in 12:
        await process_frame
    await RenderingServer.frame_post_draw
    for angle_name in ANGLES:
        var az: float = ANGLES[angle_name]
        cam.position = Vector3(sin(az) * dist, aabb.size.y * 0.55 + dist * sin(ELEV), cos(az) * dist)
        cam.look_at(Vector3(0, aabb.size.y * 0.35, 0))
        await process_frame
        await RenderingServer.frame_post_draw
        var img := root.get_texture().get_image()
        print("REVIEW_SHOT ", name, " ", angle_name, " mean=", "%.3f" % _mean(img), " campos=", cam.position)
        img.save_png("%s/%s_%s.png" % [dir, name, angle_name])
    # 枪口特写：贴着 -Z 端看细节
    cam.position = Vector3(radius * 1.5, aabb.size.y * 0.8, -aabb.size.z * 0.75)
    cam.look_at(Vector3(0, aabb.size.y * 0.45, -aabb.size.z * 0.45))
    await process_frame
    await RenderingServer.frame_post_draw
    var close := root.get_texture().get_image()
    print("REVIEW_SHOT ", name, " closeup mean=", "%.3f" % _mean(close))
    close.save_png("%s/%s_closeup.png" % [dir, name])


func _mean(img: Image) -> float:
    var total := 0.0
    var n := 0
    var step := maxi(1, img.get_width() * img.get_height() / 4000)
    for i in range(0, img.get_width() * img.get_height(), step):
        total += img.get_pixel(i % img.get_width(), i / img.get_width()).get_luminance()
        n += 1
    return total / maxf(n, 1)


func _count_meshes(node: Node) -> int:
    var n := 0
    if node is MeshInstance3D:
        n = 1
    for c in node.get_children():
        n += _count_meshes(c)
    return n


func _combined_aabb(node: Node) -> AABB:
    var total := AABB()
    var first := true
    var stack: Array[Node] = [node]
    while not stack.is_empty():
        var n: Node = stack.pop_back()
        if n is MeshInstance3D:
            var mi := n as MeshInstance3D
            var box: AABB = mi.global_transform * mi.get_aabb()
            if first:
                total = box
                first = false
            else:
                total = total.merge(box)
        for c in n.get_children():
            stack.push_back(c)
    return total
