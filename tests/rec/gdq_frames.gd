extends Node3D
## 【实验】GDQuest 参照层 A/B 录制：同一条时间线，GDQ=0（原手感）/ GDQ=1（实验层）各录一遍。
## 逐帧录制（沙箱软件渲染）：固定步长驱动 状态机 + 姿态管线 + V4 视图 + 枪口焰/拉机柄/受击层，每帧存 PNG，再由 tools/sandbox/gif.sh 合成 GIF。
## 环境变量：MODE=fire|hurt|action  FPS(默认 30)  OUT(默认 /data/rec/<mode>)
## 注意：这是“录制帧率”，不是游戏实时帧率；软件渲染的光照/质感与实机不同，只看动作节奏、衔接与效果形态。

const Machine := preload("res://scripts/fps/core/fps_state_machine.gd")
const Profiles := preload("res://scripts/fps/core/fps_weapon_profile.gd")
const Pipe := preload("res://scripts/fps/core/fps_pose_pipeline.gd")
const Recoil := preload("res://scripts/fps/core/fps_recoil.gd")
const BoltCycle := preload("res://scripts/fps/motion/fps_bolt_cycle.gd")
const MuzzleFx := preload("res://scripts/fps/fx/fps_muzzle_fx.gd")
const HurtFx := preload("res://scripts/fps/fx/fps_hurt_fx.gd")

var rig: Node3D
var cam: Camera3D
var view
var sm
var pipe
var fx
var hurt
var hitmark
var label: Label
var bolt: Node3D
var bolt_rest := Vector3.ZERO
var bolt_t := 99.0
var mag := 30
var cam_kick := Vector2.ZERO     # (俯仰°, 偏航°)，开火累加，指数回落
var hp := 100.0
var held_fire := false
var held_ads := false
var reload_speed := 1.45
var gdq_on := false
var reserve := 90
var look_yaw := 0.0
var look_pitch := 0.0
var cmd_yaw := 0.0          # °/s
var cmd_pitch := 0.0
var cmd_speed := 0.0
var cmd_vy := 0.0
var pending_events: Array = []

func _env(k: String, d: String) -> String:
    return OS.get_environment(k) if OS.has_environment(k) else d

func _build_world() -> void:
    var env := WorldEnvironment.new(); var e := Environment.new()
    e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.46, 0.52, 0.6)
    e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.62, 0.62, 0.62)
    env.environment = e; add_child(env)
    var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-45, 35, 0); sun.light_energy = 0.85; add_child(sun)
    var fl := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(40, 40); fl.mesh = pm
    var fm := StandardMaterial3D.new(); fm.albedo_color = Color(0.42, 0.38, 0.30); fl.material_override = fm
    fl.position = Vector3(0, -1.6, 0); add_child(fl)
    var cols := [Color(0.7, 0.62, 0.5), Color(0.45, 0.55, 0.65), Color(0.6, 0.6, 0.6), Color(0.62, 0.45, 0.4), Color(0.5, 0.6, 0.48)]
    for i in 5:
        var w := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(1.6, 2.6, 0.2); w.mesh = bm
        var wm := StandardMaterial3D.new(); wm.albedo_color = cols[i]; w.material_override = wm
        w.position = Vector3(-4.0 + i * 2.0, -0.3, -8.0); add_child(w)

func _ready() -> void:
    _build_world()
    rig = Node3D.new(); add_child(rig)
    cam = Camera3D.new(); cam.fov = 75; cam.near = 0.01; rig.add_child(cam); cam.make_current()
    view = load("res://scripts/fps/ak/fps_ak_v4_view.gd").new()
    view.automatic = false; view.camera = cam
    rig.add_child(view)
    view.motion_clock = 0.0
    var muzzle := view.weapon.find_child("WPN_Muzzle", true, false) as Node3D
    fx = MuzzleFx.new(); muzzle.add_child(fx); fx.setup(1)
    bolt = view.weapon.find_child("WPN_ChargeHandle", true, false) as Node3D
    bolt_rest = bolt.position
    hurt = HurtFx.new(); hurt.audio_enabled = false; add_child(hurt)
    hitmark = load("res://scripts/fps/fx/fps_hit_marker.gd").new(); add_child(hitmark)
    var cl := CanvasLayer.new(); cl.layer = 60; add_child(cl)
    label = Label.new(); label.position = Vector2(8, 6)
    var sf := SystemFont.new(); sf.font_names = PackedStringArray(["Noto Sans CJK SC", "Noto Sans SC", "sans-serif"])
    label.add_theme_font_override("font", sf)
    label.add_theme_font_size_override("font_size", 15)
    label.add_theme_color_override("font_color", Color(1, 1, 0.8))
    label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
    label.add_theme_constant_override("outline_size", 5)
    cl.add_child(label)
    sm = Machine.new(Profiles.ak(), 20261021)
    sm.mag_query = func() -> int: return mag
    sm.reserve_query = func() -> int: return reserve
    sm.event_emitted.connect(_on_event)
    pipe = Pipe.new()
    pipe.reset(true)
    gdq_on = _env("GDQ", "0") == "1"
    if gdq_on:
        pipe.gdq = load("res://scripts/fps/exp/fps_gdq_layers.gd").new()
        reload_speed *= 1.10
        var rd := Profiles.reload_def(reload_speed)
        sm.profile["reload_tac"] = rd
        sm.profile["reload_empty"] = rd
    await get_tree().process_frame
    var mode := _env("MODE", "fire")
    var fps := int(_env("FPS", "30"))
    var out := _env("OUT", "/data/rec/" + mode)
    DirAccess.make_dir_recursive_absolute(out)
    var script: Array = call("_script_" + mode)
    var dt := 1.0 / fps
    var total := 0.0
    for seg in script:
        total = maxf(total, float(seg[0]))
    var n := int(ceil(total * fps))
    var si := 0
    var text := ""
    for f in n:
        var t := f * dt
        while si < script.size() and float(script[si][0]) <= t + 1e-6:
            var r = script[si][1].call()
            if r is String:
                text = r
            si += 1
        _tick(dt)
        label.text = "[实验层 %s]  %s\n弹匣 %d" % ["开" if gdq_on else "关", text, mag]
        for k in 2: await get_tree().process_frame
        get_viewport().get_texture().get_image().save_png("%s/f_%04d.png" % [out, f])
    get_tree().quit()

# ---------------- 每帧 ----------------
func _tick(dt: float) -> void:
    hitmark.tick(dt)
    fx.tick(dt)      # 先推进旧焰光再处理新开火：保证开火那一帧画到焰光峰值（GIF 只有 30 帧/秒，实机 60 帧/秒下焰光更连续）
    var inp := {"on_floor": true, "speed": cmd_speed, "vy": cmd_vy, "sprint": false, "crouch": false, "ads": held_ads, "fire": held_fire}
    var evs: Array = sm.step(dt, inp)
    var snap: Dictionary = sm.snapshot()
    var a := int(snap.get("action", 0))
    if a == 7 or a == 8 or a == 9:
        view.hand_action = {"a": a, "p": float(snap.get("action_p", 0.0))}
    elif not view.hand_action.is_empty():
        view.hand_action = {}
    if bolt_t < BoltCycle.TOTAL:
        bolt_t += dt
        bolt.position = bolt_rest + Vector3(0, 0, BoltCycle.offset(bolt_t))
    elif bolt.position != bolt_rest:
        bolt.position = bolt_rest
    look_yaw += cmd_yaw * dt
    look_pitch += cmd_pitch * dt
    var all_ev: Array = evs.duplicate()
    all_ev.append_array(pending_events)
    pending_events.clear()
    view.transform = pipe.step(dt, snap, {"speed": cmd_speed, "vy": cmd_vy, "yaw_rate": -cmd_yaw, "pitch_rate": cmd_pitch}, all_ev)
    if gdq_on:
        view.trigger_pull = float(pipe.gdq.trigger)
    var ads := float(sm.ads)
    if float(view.rate) != 0.0:
        view.advance(dt)
        if ads > 0.001:
            view._pose(ads, float(view.reload_t))
    else:
        view.motion_clock = float(view.motion_clock) + dt
        view.sample(ads)
    cam_kick *= exp(-3.2 * dt)
    rig.rotation_degrees = Vector3(cam_kick.x + look_pitch, cam_kick.y - look_yaw, 0)
    hurt.tick(dt, hp)

func _on_event(name: StringName, data: Dictionary) -> void:
    match name:
        &"shot":
            mag = maxi(mag - 1, 0)
            var j: Vector2 = data.get("jitter", Vector2.ZERO)
            fx.fire(j, float(sm.ads))
            bolt_t = 0.0
            var k := Recoil.kick(int(data.get("index", 0)), j, 0.80, 0.35)
            var s := 1.0 - 0.35 * float(sm.ads)
            cam_kick += Vector2(k.x, -k.y) * s
        &"action_started":
            if int(data.get("action", 0)) in [4, 5]:
                _begin_reload()
        &"reload_commit":
            mag = 30
        &"action_finished", &"action_cancelled":
            if int(data.get("action", 0)) in [4, 5]:
                _stop_reload()
        &"damaged":
            pass

func _begin_reload() -> void:
    view.rules.reset()
    var b: Dictionary = view.rules.begin()
    if bool(b.get("ok", false)):
        view.attempt = b; view.pending_begin = false; view.reload_t = 0.0; view.rate = reload_speed

func _stop_reload() -> void:
    view.rate = 0.0; view.reload_t = 0.0; view.pending_begin = false; view.attempt = {}
    view.settle.clear(); view.rules.reset()

func _damage(amount: float, dir: Vector2) -> void:
    hp = maxf(hp - amount, 0.0)
    hurt.on_damage(amount, dir)
    sm.on_damaged(amount, dir)

# ---------------- 时间线：[起始秒, Callable]，返回 String 则更新标题 ----------------
func _script_fire() -> Array:
    return [
        [0.0, func(): return "待机（腰射）  后坐数值为示意"],
        [0.6, func(): held_fire = true; return "腰射 连发"],
        [2.0, func(): held_fire = false; return "松开扳机：回正"],
        [2.8, func(): held_ads = true; return "举镜 ADS"],
        [3.4, func(): held_fire = true; return "ADS 连发（后坐更小）"],
        [4.8, func(): held_fire = false; return "松开"],
        [5.4, func(): held_ads = false; return "放镜"],
        [6.2, func(): return ""],
    ]

func _script_hurt() -> Array:
    return [
        [0.0, func(): return "无伤"],
        [0.7, func(): _damage(20.0, Vector2(1, 0)); return "右侧受击 -20"],
        [2.4, func(): _damage(40.0, Vector2(0, 1)); return "前方受击 -40（耳鸣/大红闪）"],
        [4.4, func(): _damage(15.0, Vector2(-1, 0)); return "左侧受击 -15 → 血量 <50% 心跳"],
        [6.4, func(): _damage(10.0, Vector2(0, -1)); return "后方受击 -10 → 濒危"],
        [8.2, func(): held_ads = true; return "濒危 + ADS：红点准星不被遮"],
        [9.6, func(): held_ads = false; hp = 100.0; return "回血（边缘淡出）"],
        [11.2, func(): hp = 0.0; hurt.set_dead(true); return "死亡"],
        [12.6, func(): return "死亡"],
    ]

## 本轮展示：手掌前推互动 + 装消音器开火（无火光）+ 命中标记（命中/连中/击杀/爆头）
func _script_show() -> Array:
    return [
        [0.0, func(): return "待机"],
        [0.5, func(): sm.request(&"interact"); return "互动：手掌立起前推"],
        [1.6, func(): sm.request(&"interact"); return "互动（再来一次）"],
        [2.8, func(): _suppress(); return "装消音器"],
        [3.3, func(): held_fire = true; return "消音器 腰射连发：无火光，只冒淡烟"],
        [3.45, func(): hitmark.on_hit(false); return "命中"],
        [3.6, func(): hitmark.on_hit(false); return "连续命中（叠加变粗）"],
        [3.75, func(): hitmark.on_hit(true); return "击杀（红、更大、更久）"],
        [4.3, func(): held_fire = false; return "松开"],
        [4.8, func(): held_ads = true; return "举镜"],
        [5.3, func(): held_fire = true; return "ADS 连发 + 爆头"],
        [5.45, func(): hitmark.on_hit(false, true); return "爆头命中"],
        [5.9, func(): hitmark.on_hit(true, true); return "爆头击杀"],
        [6.3, func(): held_fire = false; return "松开"],
        [7.0, func(): return ""],
    ]

func _suppress() -> void:
    var muzzle := view.weapon.find_child("WPN_Muzzle", true, false) as Node3D
    var Dir = load("res://scripts/fps/fps_director.gd")
    muzzle.add_child(Dir.make_suppressor(1))
    fx.suppressed = true
    fx.position = Vector3(0, 0, -Dir.SUPPRESSOR_LEN)

func _script_action() -> Array:
    return [
        [0.0, func(): sm.start_draw(); return "拔枪"],
        [0.8, func(): view.prop_kind = "frag"; sm.request(&"throw"); return "投掷（占位手雷）"],
        [2.2, func(): sm.request(&"interact"); return "互动"],
        [3.4, func(): sm.request(&"melee"); return "近战"],
        [4.4, func(): mag = 12; sm.request(&"reload"); return "战术换弹"],
        [6.8, func(): sm.request(&"inspect"); return "检视"],
        [10.4, func(): return ""],
    ]

func _land() -> void:
    pending_events.append({"name": &"land", "data": {"strength": 0.8}})

func _script_gdq() -> Array:
    return [
        [0.0, func(): return "待机"],
        [0.6, func(): cmd_yaw = 150.0; return "向右转头（枪应略向左滞后）"],
        [1.2, func(): cmd_yaw = -150.0; return "向左转头"],
        [1.8, func(): cmd_yaw = 0.0; cmd_pitch = 90.0; return "抬头"],
        [2.2, func(): cmd_pitch = -90.0; return "低头"],
        [2.6, func(): cmd_pitch = 0.0; return "回正"],
        [3.0, func(): cmd_speed = 4.5; return "走路"],
        [4.2, func(): cmd_yaw = 100.0; return "走路 + 转头"],
        [5.0, func(): cmd_yaw = 0.0; cmd_speed = 0.0; return "站住"],
        [5.5, func(): held_fire = true; return "腰射连发"],
        [6.7, func(): held_fire = false; return "松开"],
        [7.2, func(): held_ads = true; return "举镜"],
        [7.7, func(): held_fire = true; return "ADS 连发"],
        [8.8, func(): held_fire = false; held_ads = false; return "松开 / 放镜"],
        [9.4, func(): mag = 0; reserve = 0; held_fire = true; return "空仓且无备弹：扣扳机（拒绝抖动）"],
        [9.55, func(): held_fire = false; return ""],
        [10.0, func(): held_fire = true; return "再扣一次"],
        [10.12, func(): held_fire = false; return ""],
        [10.9, func(): _land(); return "落地"],
        [11.7, func(): reserve = 90; mag = 12; sm.request(&"reload"); return "战术换弹"],
        [14.0, func(): return ""],
    ]
