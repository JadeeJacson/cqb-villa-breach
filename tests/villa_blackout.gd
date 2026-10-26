extends Node3D
## 停电模式行为契约探针（run_regression 套件 villa_blackout）：
## 1) 时段=「停电」（level_variant 3，别墅专属第 4 档）进正式别墅任务线：
##    主照明全灭且能量归零、应急回路留灯、故障回路挂 FAULTY 行为件、
##    两盏应急台灯落位、环境光压到规格书 moon 档、配电箱在 B1 设备间；
## 2) 合闸：主照明整组可见 + 白炽预热爬升、环境光恢复、闸刀换态、透光罩复明；
## 3) 拉闸：渐灭后主照明整组 visible=false（照明被摘）、环境光回 moon 档；
## 4) 回归契约档（0=夜间）不触发停电。
## 只建一次图（全量建别墅 + 烘焙导航），断言沿状态机顺序推进。

const Blackout = preload("res://scripts/world/villa_blackout.gd")
const LampFx = preload("res://scripts/props/prop_lamp_fx.gd")

var checks := 0
var failed := 0
func ok(value: bool, label: String) -> void:
    checks += 1
    if not value: failed += 1
    print("OK " if value else "[FAIL] ", label)
func _ready() -> void:
    run.call_deferred()

func run() -> void:
    GameState.level_variant = 3
    var builder := load("res://scripts/world/villa_mission_builder.gd")
    var host := Node3D.new()
    add_child(host)
    var built: Dictionary = await builder.initialize(host)
    ok(bool(built.get("ok", false)), "停电时段下别墅任务线构建成功")
    if not bool(built.get("ok", false)):
        print("[BLACKOUT] checks=%d failed=%d" % [checks, failed])
        get_tree().quit(failed)
        return
    var bo: Dictionary = host.get_meta("villa_blackout", {})
    ok(not bo.is_empty(), "停电状态已登记（meta villa_blackout）")
    if bo.is_empty():
        print("[BLACKOUT] checks=%d failed=%d" % [checks, failed])
        get_tree().quit(failed)
        return
    var s: Dictionary = host.get_meta("villa_mission")
    var env: Environment = s["environment"]
    var mains: Array = bo["main"]
    var breaker = bo["breaker"]

    # --- 1. 进图默认：黑透 + 应急/故障/配电箱三件事都在 ---
    ok(mains.size() >= 25, "主照明入账（%d 盏）" % mains.size())
    var hidden := 0
    var zero_energy := true
    for light in mains:
        if not is_instance_valid(light):
            continue
        if not light.visible: hidden += 1
        if light.light_energy > 0.001: zero_energy = false
    ok(hidden == mains.size(), "进图默认主照明全灭（visible=false）")
    ok(zero_energy, "主照明能量为零（黑透）")
    var keep: Array = bo["keep_on"]
    ok(keep.size() == 1 and is_instance_valid(keep[0]) and keep[0].visible, "应急回路留灯（客厅落地灯）")
    ok(s["visual"].find_child("BlackoutTableLamp_WestStudy", true, false) != null, "书房应急台灯已摆（交易名单旁）")
    ok(s["visual"].find_child("BlackoutTableLamp_UpperHall", true, false) != null, "二层条案应急台灯已摆")
    var flicker: Array = bo["flicker"]
    ok(flicker.size() == 2, "故障回路两盏（厨房 + 地下设备间）")
    var faulty := true
    var device_fx = null
    for light in flicker:
        if not is_instance_valid(light):
            continue
        var fx = (light as Node).get_node_or_null("BlackoutFx")
        if fx == null or fx.mode != LampFx.Mode.FAULTY: faulty = false
        if String(light.name) == "B1Light_b1_utility": device_fx = fx
    ok(faulty, "故障回路挂 FAULTY 行为件")
    ok(device_fx != null and device_fx.on and (device_fx.light as Light3D).light_energy > 0.001,
        "设备间坏灯当前在亮（故障回路不受电闸控制）")
    # 坏灯行为件在时间轴上必有熄灭窗：扫满一个最长周期（5.6s），确定性、不看脸
    var saw_off := false
    for i in 60:
        device_fx._t = float(i) * 0.1
        if device_fx._faulty() < 0.5: saw_off = true
    ok(saw_off, "坏灯行为件时间轴上出现熄灭窗")
    var at: Vector3 = breaker.global_position
    ok(breaker.is_in_group("villa_breaker") and at.x > -9.0 and at.x < -4.5 \
        and at.z > -14.0 and at.z < -11.0, "配电箱在组内且落在 B1 设备间")
    ok(not breaker.powered, "初始分闸")
    ok(env.ambient_light_energy < float(bo["ambient_on"]) - 0.0001, "环境光压暗（低于白档）")
    ok(absf(env.ambient_light_energy - float(bo["ambient_off"])) < 0.0001, "环境光 = 规格书 moon 档")

    # --- 2. 合闸：整组爬亮 ---
    breaker.toggle()
    await get_tree().create_timer(1.0).timeout
    ok(breaker.powered, "合闸状态翻正")
    var lit := 0
    var warm := 0
    for light in mains:
        if not is_instance_valid(light):
            continue
        if light.visible: lit += 1
        var fx = (light as Node).get_node_or_null("BlackoutFx")
        if fx != null and light.light_energy > 0.2 * float(fx.base_energy): warm += 1
    ok(lit == mains.size(), "合闸后主照明整组可见")
    ok(warm == mains.size(), "白炽预热爬升（1s 后能量过 20% 标定）")
    ok(absf(env.ambient_light_energy - float(bo["ambient_on"])) < 0.0001, "环境光恢复白档")
    ok((breaker.get_node("Lever") as Node3D).rotation.x < 0.2, "闸刀倒向合闸位")
    var lens = s["visual"].find_child("CeilingDiffuser", true, false)
    var lens_ok := lens == null
    if lens != null:
        var lm: Material = lens.get_surface_override_material(0)
        if lm == null:
            lm = lens.material_override
        if lm is StandardMaterial3D and (lm as StandardMaterial3D).emission_enabled:
            lens_ok = true
    ok(lens_ok, "透光罩随合闸复明（或该处无独立罩面）")

    # --- 3. 拉闸：凉透后整组摘除 ---
    breaker.toggle()
    await get_tree().create_timer(1.4).timeout
    var dark := 0
    for light in mains:
        if is_instance_valid(light) and not light.visible: dark += 1
    ok(dark == mains.size(), "拉闸渐灭后主照明整组摘除（visible=false）")
    ok(absf(env.ambient_light_energy - float(bo["ambient_off"])) < 0.0001, "拉闸后环境光回 moon 档")

    # --- 4. 回归契约档不触发 ---
    GameState.level_variant = 0
    ok(not Blackout.is_active(), "回归契约档（夜间，variant 0）不触发停电")

    print("[BLACKOUT] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(failed)
