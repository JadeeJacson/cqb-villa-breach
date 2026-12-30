extends SceneTree
## S6 性价比项（P7）结构断言：按材质弹着点/命中声（S6-5）、弹壳按地面音色（S6-9）、
## 房间混响（S6-2）、每发只有一个枪口光源（S6-3）。
## 运行：godot --headless --path . -s res://tests/verify_fps_feel.gd
## 只验结构与数值（键都合成了、分类对、平滑不跳、灯不双份）；好不好听、亮不亮以制作人本机试听/试玩为准。

const SurfaceFeel = preload("res://scripts/vfx/surface_feel.gd")
const Acoustics = preload("res://scripts/core/room_acoustics.gd")
const RoomReverb = preload("res://scripts/core/room_reverb.gd")
const Director = preload("res://scripts/fps/fps_director.gd")

## 关卡里会出现的面（level_builder 打的 surf 标 + 门板 pen_mat + 玻璃/地毯）
const SURFS := ["wood", "wood_door", "concrete", "metal", "grass", "tile", "stone", "glass", "fabric"]

var checks := 0
var failed := 0
var failures: Array = []
var world: Node3D


func check(ok: bool, msg: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        failures.append(msg)
        print("FAIL ", msg)


func _init() -> void:
    _run.call_deferred()


func _run() -> void:
    await process_frame
    world = Node3D.new()
    world.name = "FeelWorld"
    root.add_child(world)
    current_scene = world       # AudioManager.play_3d 需要 current_scene
    t_surface_tables()
    t_limiter()
    t_surf_of_body()
    t_effects()
    await t_casing_touch()
    t_acoustics_pure()
    await t_reverb_physics()
    t_bus()
    t_flash_isolation()
    print("FPS_FEEL_DONE ", JSON.stringify({"checks": checks, "failed": failed, "failures": failures.slice(0, 12),
        "scope": "structure/values only: sound keys synthesized, material tables, room classification, smoothing, single muzzle light; not listening/visual acceptance"}))
    # Exercise the same native audio drain as the game; immediate quit leaks
    # active one-shot AudioStreamPlaybackWAV references at test shutdown.
    var audio := _am()
    if audio != null:
        audio.request_quit(1 if failed > 0 else 0)
    else:
        quit(1 if failed > 0 else 0)


func _am() -> Node:
    return root.get_node_or_null("AudioManager")


func t_surface_tables() -> void:
    var am := _am()
    check(am != null, "AudioManager autoload present")
    for s in SURFS:
        var imp: Array = SurfaceFeel.impact_sound(s)
        var cas: Array = SurfaceFeel.casing_sound(s)
        check(SurfaceFeel.IMPACT_SOUND.has(s), "impact table covers %s" % s)
        check(SurfaceFeel.CASING_SOUND.has(s), "casing table covers %s" % s)
        check(float(imp[1]) <= -6.0 and float(imp[1]) >= -20.0, "impact volume sane %s" % s)
        check(float(cas[1]) <= -24.0, "casing stays quiet %s" % s)
        if am != null:
            check(am.has_key(String(imp[0])), "impact key synthesized %s -> %s" % [s, imp[0]])
            check(am.has_key(String(cas[0])), "casing key synthesized %s -> %s" % [s, cas[0]])
    check(SurfaceFeel.norm("lava") == "concrete", "unknown surface falls back to concrete")
    # 验收：四种材质反馈可区分；弹壳落木地板/瓷砖/地毯音色不同
    var ik := {}
    for s in ["wood", "concrete", "metal", "tile", "glass", "fabric"]:
        ik[SurfaceFeel.impact_sound(s)[0]] = true
    check(ik.size() == 6, "six distinct impact sounds (wood/concrete/metal/tile/glass/fabric)")
    var ck := {}
    for s in ["wood", "tile", "fabric", "concrete", "metal"]:
        ck[SurfaceFeel.casing_sound(s)[0]] = true
    check(ck.size() == 5, "five distinct casing sounds (wood/tile/fabric/concrete/metal)")
    if am != null:
        for k in SurfaceFeel.all_keys():
            var st: AudioStreamWAV = am._bank.get(k)
            check(st != null and st.data.size() > 0, "stream has samples %s" % k)
            if st == null:
                continue
            var n: int = st.data.size() / 2
            var acc := 0.0
            var pk := 0.0
            for i in n:
                var v := float(st.data.decode_s16(i * 2)) / 32768.0
                acc += v * v
                pk = maxf(pk, absf(v))
            var rms := sqrt(acc / maxf(float(n), 1.0))
            check(rms > 0.02, "audible rms %s (%.3f)" % [k, rms])
            check(pk < 0.99, "no clipping %s (%.3f)" % [k, pk])
            check(float(n) / 44100.0 <= 0.3, "short one-shot %s" % k)


func t_limiter() -> void:
    var f := 900001
    var ok := 0
    for i in 8:
        if SurfaceFeel.allow_impact_sound(f):
            ok += 1
    check(ok == SurfaceFeel.IMPACT_SOUND_PER_FRAME, "8 pellets in one frame -> %d sounds (got %d)" % [SurfaceFeel.IMPACT_SOUND_PER_FRAME, ok])
    check(SurfaceFeel.allow_impact_sound(f + 1), "next frame resets limiter")
    var p := SurfaceFeel.pitch()
    check(p >= 0.92 and p <= 1.08, "pitch jitter in range")


func t_surf_of_body() -> void:
    var a := StaticBody3D.new()
    a.set_meta("surf", "tile")
    var b := StaticBody3D.new()
    b.set_meta("pen_mat", "wood_door")
    var c := StaticBody3D.new()
    check(SurfaceFeel.surf_of_body(a) == "tile", "surf meta read")
    check(SurfaceFeel.surf_of_body(b) == "wood_door", "door pen_mat read")
    check(SurfaceFeel.surf_of_body(c) == "concrete", "untagged -> concrete")
    check(SurfaceFeel.surf_of_body(null) == "concrete", "null -> concrete")
    for n in [a, b, c]:
        n.free()


func _sfx_players() -> Array:
    return get_nodes_in_group("sfx_players")


func t_effects() -> void:
    var E = load("res://scripts/world/effects.gd")
    check(E != null, "Effects loads")
    if E == null:
        return
    for s in SURFS:
        check(E.IMPACT.has(s), "Effects.IMPACT has %s" % s)
    E.level_root = world
    var before := world.get_child_count()
    var p0 := _sfx_players().size()
    E.impact(Vector3(0, 1, -3), Vector3(0, 0, 1), "tile")
    var added := world.get_child_count() - before
    # 50 格弹孔池 + 7 片瓷渣 + 3 团灰
    check(added >= 50 + 7, "tile impact spawned hole pool + chips (+%d)" % added)
    var chips := 0
    var glowing := 0
    for i in range(before, world.get_child_count()):
        var mi := world.get_child(i) as MeshInstance3D
        if mi == null or not (mi.mesh is BoxMesh):
            continue
        var sz := (mi.mesh as BoxMesh).size
        if absf(sz.x - 0.014) < 1e-4:
            chips += 1
            var m := mi.material_override as StandardMaterial3D
            if m != null and m.emission_enabled:
                glowing += 1
    check(chips == 7, "tile chips use their own size (got %d)" % chips)
    check(glowing == 0, "tile chips do not glow")
    var ps := _sfx_players()
    check(ps.size() == p0 + 1, "tile impact plays one sound")
    if ps.size() > p0:
        var pl := ps[ps.size() - 1] as AudioStreamPlayer3D
        check(pl.stream == _am()._bank["impact_tile"], "tile impact uses impact_tile")
        check(pl.bus == "World", "world sound routed to World bus")
    # 金属仍然是火花（自发光）
    var b2 := world.get_child_count()
    E.impact(Vector3(1, 1, -3), Vector3(0, 0, 1), "metal")
    var hot := 0
    for i in range(b2, world.get_child_count()):
        var mi2 := world.get_child(i) as MeshInstance3D
        if mi2 != null and mi2.mesh is BoxMesh and absf((mi2.mesh as BoxMesh).size.x - 0.02) < 1e-4:
            var m2 := mi2.material_override as StandardMaterial3D
            if m2 != null and m2.emission_enabled:
                hot += 1
    check(hot == 8, "metal sparks still glow (got %d)" % hot)
    check(E.pool_size() == 50, "hole pool cap unchanged")


func t_casing_touch() -> void:
    var E = load("res://scripts/world/effects.gd")
    if E == null:
        return
    var pairs := {"tile": "casing_tile", "wood": "casing_wood", "fabric": "casing_soft", "": "casing_drop"}
    for surf in pairs:
        var floor_body := StaticBody3D.new()
        if surf != "":
            floor_body.set_meta("surf", surf)
        world.add_child(floor_body)
        var rb := RigidBody3D.new()
        world.add_child(rb)
        var p0 := _sfx_players().size()
        E._on_casing_touch(floor_body, rb)
        E._on_casing_touch(floor_body, rb)        # 第二下不再响
        var ps := _sfx_players()
        check(ps.size() == p0 + 1, "casing clinks once on %s" % surf)
        if ps.size() > p0:
            var want: String = pairs[surf]
            check((ps[ps.size() - 1] as AudioStreamPlayer3D).stream == _am()._bank[want], "casing on '%s' -> %s" % [surf, want])
        rb.queue_free()
        floor_body.queue_free()
    await process_frame


func _ring(w: Array) -> Array:
    # 8 个方向：0,45,...,315；w = [沿 z 轴半宽前, 斜, x 轴, 斜] 的简化：按矩形 a×b 算射线距离
    return w


static func box_dists(half_x: float, half_z: float) -> Array:
    var out := []
    for i in Acoustics.DIRS:
        var d := Acoustics.dir(i)
        var tx := half_x / absf(d.x) if absf(d.x) > 1e-6 else 1e9
        var tz := half_z / absf(d.z) if absf(d.z) > 1e-6 else 1e9
        out.append(minf(minf(tx, tz), Acoustics.RAY_LEN))
    return out


func t_acoustics_pure() -> void:
    check(Acoustics.classify(box_dists(1.1, 1.3), 2.6, "tile") == "bathroom", "2.2x2.6 tiled room -> bathroom")
    check(Acoustics.classify(box_dists(1.1, 1.3), 2.6, "wood") == "room", "same size, wood floor -> room")
    check(Acoustics.classify(box_dists(0.8, 6.0), 2.8, "wood") == "corridor", "1.6x12 -> corridor")
    check(Acoustics.classify(box_dists(2.5, 3.0), 3.0, "wood") == "room", "5x6 -> room")
    check(Acoustics.classify(box_dists(2.5, 3.0), -1.0, "wood") == "outdoor", "no ceiling -> outdoor")
    var open_d := []
    for i in Acoustics.DIRS:
        open_d.append(Acoustics.RAY_LEN if i % 4 != 0 else 3.0)
    check(Acoustics.classify(open_d, 3.0, "concrete") == "outdoor", "mostly open (6/8 miss) -> outdoor")
    check(Acoustics.classify(box_dists(4.0, 4.0), 3.0, "tile") == "room", "big tiled kitchen is not a bathroom")
    check(float(Acoustics.preset("outdoor")["wet"]) == 0.0, "outdoor has no reverb tail")
    for name in Acoustics.PRESETS:
        var pr: Dictionary = Acoustics.PRESETS[name]
        check(float(pr["wet"]) <= 0.25, "preset %s wet restrained" % name)
        for k in Acoustics.KEYS:
            check(pr.has(k), "preset %s has %s" % [name, k])
    check(float(Acoustics.preset("bathroom")["damping"]) < float(Acoustics.preset("room")["damping"]), "bathroom brighter than room")
    # 平滑：0.3 s（60 Hz）内走完 ≥95%，单帧变化不超过总差的 20%（不跳变、不爆音）
    for hz in [60.0, 30.0, 144.0]:
        var cur: Dictionary = Acoustics.preset("outdoor").duplicate()
        var tgt: Dictionary = Acoustics.preset("bathroom")
        var total := float(tgt["wet"]) - float(cur["wet"])
        var max_step := 0.0
        var t := 0.0
        while t < 0.3 - 1e-6:
            var prev := float(cur["wet"])
            cur = Acoustics.blend(cur, tgt, Acoustics.smooth_k(1.0 / hz))
            max_step = maxf(max_step, float(cur["wet"]) - prev)
            t += 1.0 / hz
        var frac := (float(cur["wet"]) - float(Acoustics.preset("outdoor")["wet"])) / total
        check(frac >= 0.94 and frac <= 1.0001, "%.0f Hz: 0.3 s reaches %.3f of target" % [hz, frac])
        # 单帧上限 = 一帧的平滑系数（帧越长步子越大，但 30 Hz 也不超过 30%）
        var cap := minf(Acoustics.smooth_k(1.0 / hz), 0.3)
        check(max_step <= total * cap + 1e-6, "%.0f Hz: no jump (max step %.3f of %.3f, cap %.2f)" % [hz, max_step, total, cap])


func _box(parent: Node3D, size: Vector3, pos: Vector3, surf: String = "") -> void:
    var b := StaticBody3D.new()
    var cs := CollisionShape3D.new()
    var sh := BoxShape3D.new()
    sh.size = size
    cs.shape = sh
    b.add_child(cs)
    if surf != "":
        b.set_meta("surf", surf)
    parent.add_child(b)
    b.global_position = pos


## 一间封闭小屋：内宽 w×d、高 h，四墙 + 地板（带 surf）+ 天花板
func _room(at: Vector3, w: float, d: float, h: float, surf: String) -> Node3D:
    var r := Node3D.new()
    world.add_child(r)
    r.global_position = Vector3.ZERO
    var t := 0.2
    _box(r, Vector3(w + 2 * t, t, d + 2 * t), at + Vector3(0, -t * 0.5, 0), surf)
    _box(r, Vector3(w + 2 * t, t, d + 2 * t), at + Vector3(0, h + t * 0.5, 0))
    _box(r, Vector3(t, h, d), at + Vector3(-(w + t) * 0.5, h * 0.5, 0))
    _box(r, Vector3(t, h, d), at + Vector3((w + t) * 0.5, h * 0.5, 0))
    _box(r, Vector3(w, h, t), at + Vector3(0, h * 0.5, -(d + t) * 0.5))
    _box(r, Vector3(w, h, t), at + Vector3(0, h * 0.5, (d + t) * 0.5))
    return r


func t_reverb_physics() -> void:
    var bath := _room(Vector3(100, 0, 0), 2.2, 2.6, 2.5, "tile")
    var hall := _room(Vector3(200, 0, 0), 1.6, 12.0, 2.8, "wood")
    var living := _room(Vector3(300, 0, 0), 5.0, 6.0, 3.0, "wood")
    _box(world, Vector3(40, 0.2, 40), Vector3(400, -0.1, 0), "grass")
    await physics_frame
    await physics_frame
    var space := world.get_world_3d().direct_space_state
    var eye := Vector3(0, 1.6, 0)
    check(RoomReverb.classify_at(space, Vector3(100, 0, 0) + eye) == "bathroom", "physics: tiled 2.2x2.6 -> bathroom")
    check(RoomReverb.classify_at(space, Vector3(200, 0, 0) + eye) == "corridor", "physics: 1.6x12 -> corridor")
    check(RoomReverb.classify_at(space, Vector3(300, 0, 0) + eye) == "room", "physics: 5x6 -> room")
    check(RoomReverb.classify_at(space, Vector3(400, 0, 0) + eye) == "outdoor", "physics: open lawn -> outdoor")
    var s: Dictionary = RoomReverb.sample(space, Vector3(100, 0, 0) + eye)
    check(String(s["floor"]) == "tile", "floor surf read from slab meta")
    check(absf(float(s["ceiling"]) - 0.9) < 0.05, "ceiling distance measured (%.2f)" % float(s["ceiling"]))
    for n in [bath, hall, living]:
        n.queue_free()


func t_bus() -> void:
    var am := _am()
    var rv: Node = am.get("reverb") if am != null else null
    check(rv != null, "AudioManager owns a RoomReverb")
    if rv == null:
        return
    var idx := AudioServer.get_bus_index("World")
    check(idx > 0, "World bus exists")
    check(AudioServer.get_bus_send(idx) == &"Master", "World sends to Master")
    var n0 := AudioServer.bus_count
    var idx2: int = rv.ensure_bus()
    check(idx2 == idx and AudioServer.bus_count == n0, "ensure_bus idempotent")
    var revs := 0
    for i in AudioServer.get_bus_effect_count(idx):
        if AudioServer.get_bus_effect(idx, i) is AudioEffectReverb:
            revs += 1
    check(revs == 1, "exactly one reverb on World")
    rv.set_target("bathroom")
    for i in 18:
        rv.step(1.0 / 60.0)
    var fx := AudioServer.get_bus_effect(idx, 0) as AudioEffectReverb
    check(fx != null and absf(fx.wet - 0.2) < 0.012, "reverb wet follows bathroom preset (%.3f)" % (fx.wet if fx else -1.0))
    rv.enabled = false
    rv.set_target("bathroom")
    for i in 40:
        rv.step(1.0 / 60.0)
    check(fx != null and fx.wet < 0.002, "disabled -> dry (outdoor)")
    rv.enabled = true


func t_flash_isolation() -> void:
    var vm := 1 << 9
    var mine := OmniLight3D.new()
    var other := OmniLight3D.new()
    var hidden := OmniLight3D.new()
    for l in [mine, other, hidden]:
        world.add_child(l)
        l.light_cull_mask = 0xFFFFF
    mine.global_position = Vector3(0, 1.5, -0.6)
    other.global_position = Vector3(5, 1.5, 2)
    hidden.global_position = Vector3(0, 1.5, -0.6)
    hidden.visible = false
    other.light_cull_mask = 0xFFFFF & ~vm      # 上一发被摘掉过，这一发属于 AI
    var n := Director.isolate_flash_lights([mine, other, hidden], Vector3(0, 1.5, -0.6), vm)
    check(n == 1, "exactly one world flash light stripped from the view layer")
    check(mine.light_cull_mask & vm == 0, "player's flash light no longer lights the viewmodel")
    check(mine.light_cull_mask & 1 != 0, "player's flash light still lights the world")
    check(other.light_cull_mask & vm != 0, "other (AI) flash light gets the view layer back")
    check(hidden.light_cull_mask & vm != 0, "hidden pooled light restored")
