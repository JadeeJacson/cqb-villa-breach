extends Node3D
## 换弹逐点出图（TS="0.34,0.64,..." 升序；SIDE=1 附侧视）。原：手部动作逐帧出图（沙箱软件渲染，只看构图/穿模/运动）。环境变量：
##   ACT=7|8|9（投掷/互动/检视）  PS="0,0.1,..."（进度列表）  TAG  ADS(0..1)  FOV  SIDE=1（附加侧视）
## 输出 /data/rec/act/<tag>_<序号>.png（fp）和 <tag>_s<序号>.png（侧视）

func _env(k: String, d: String) -> String:
    return OS.get_environment(k) if OS.has_environment(k) else d

func _ready() -> void:
    var env := WorldEnvironment.new(); var e := Environment.new()
    e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.5, 0.55, 0.62)
    e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.6, 0.6, 0.6)
    env.environment = e; add_child(env)
    var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-45, 35, 0); add_child(sun)
    var sun2 := DirectionalLight3D.new(); sun2.rotation_degrees = Vector3(-30, 200, 0); sun2.light_energy = 0.5; add_child(sun2)
    var main := Camera3D.new(); main.fov = 70; add_child(main)
    var v = load("res://scripts/fps/ak/fps_ak_v4_view.gd").new()
    v.automatic = false; v.camera = main
    add_child(v)
    var cam := Camera3D.new(); cam.near = 0.01; add_child(cam); cam.make_current()
    var tag := _env("TAG", "a")
    var act := int(_env("ACT", "7"))
    var ads := float(_env("ADS", "0"))
    var ps: PackedStringArray = _env("PS", "0,0.1,0.18,0.28,0.353,0.5,0.72,1").split(",")
    v.prop_kind = _env("KIND", "frag")
    var TL := load("res://scripts/fps/ak/fps_reload_timeline.gd")
    if _env("ROLL", "") != "": TL.ROLL = float(_env("ROLL", ""))
    if _env("PITCH", "") != "": TL.PITCH = float(_env("PITCH", ""))
    if _env("YAW", "") != "": TL.YAW = float(_env("YAW", ""))
    if _env("LIFT", "") != "":
        var lp := _env("LIFT", "").split(",")
        TL.LIFT = Vector3(float(lp[0]), float(lp[1]), float(lp[2]))
    var ts: PackedStringArray = _env("TS", "0.34,0.64,0.82,1.0,1.3,1.46,1.7,1.96,2.12,2.3,2.42,2.6").split(",")
    var i := 0
    for s in ts:
        v._drive_to(float(s))
        if _env("PROJ", "") != "":
            var Asset = load("res://scripts/fps/ak/fps_ak_asset.gd") if false else null
            var pts := {}
            pts["weapon"] = v.weapon.global_position
            pts["well"] = v.weapon.to_global(Vector3(0, -0.04, -0.108))
            pts["muzzle"] = v.weapon.to_global(Vector3(0, 0.03, -0.6))
            pts["stock"] = v.weapon.to_global(Vector3(0, 0.0, 0.3))
            for id in v.mags:
                var mn := v.mags[id] as Node3D
                var bb := AABB(); var first := true
                for c in mn.find_children("*", "MeshInstance3D", true, false):
                    var mi := c as MeshInstance3D
                    var a := mi.global_transform * mi.get_aabb()
                    bb = a if first else bb.merge(a); first = false
                pts["magC_" + str(id)] = bb.get_center()
                pts["magTop_" + str(id)] = bb.get_center() + Vector3(0, bb.size.y * 0.5, 0)
            pts["grip"] = v.weapon.find_child("WPN_Grip_R", true, false).global_position
            var o := "t=%s " % s
            for k in pts:
                var p: Vector3 = pts[k]
                o += "%s=(%.0f,%.0f%s) " % [k, main.unproject_position(p).x, main.unproject_position(p).y, "" if main.is_position_behind(p) == false else "B"]
            print(o)
            print("goalerr=", v.support_goal_error, " fail=", v.solver_failures.size(), " refine=", v.refine_hands, " holder=", v.rules.location, " t=", v.reload_t)
            print("local grip=", v.weapon.to_local(pts["grip"]), " support=", v.weapon.to_local(v.weapon.find_child("WPN_Support_L", true, false).global_position), " magA_local=", v.weapon.to_local(pts["magC_A"]), " magB_local=", v.weapon.to_local(pts["magC_B"]))
            var wa := AABB(); var f2 := true
            for c in v.weapon.find_children("*", "MeshInstance3D", true, false):
                var mi := c as MeshInstance3D
                if v.mags.values().any(func(m): return (m as Node).is_ancestor_of(mi)): continue
                var a: AABB = v.weapon.global_transform.affine_inverse() * (mi.global_transform * mi.get_aabb())
                wa = a if f2 else wa.merge(a); f2 = false
            print("weapon local aabb ", wa)
        for k in 4: await get_tree().process_frame
        cam.fov = float(_env("FOV", "70")); cam.global_transform = main.global_transform
        for k in 2: await get_tree().process_frame
        get_viewport().get_texture().get_image().save_png("/data/rec/act/%s_%02d.png" % [tag, i])
        if _env("SIDE", "") != "":
            var t := Transform3D(Basis.IDENTITY, Vector3(0.85, -0.2, -0.1))
            t = t.looking_at(Vector3(0.1, -0.3, -0.3), Vector3.UP)
            cam.fov = 45.0; cam.global_transform = t
            for k in 3: await get_tree().process_frame
            get_viewport().get_texture().get_image().save_png("/data/rec/act/%s_s%02d.png" % [tag, i])
        i += 1
    get_tree().quit()
