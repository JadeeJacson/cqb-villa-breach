extends Node3D
## 生产门流量挂载契约（run_regression 套件 door_traffic_node）：
## 直接走 villa_mission_builder.initialize 生产建图路径，验证：
## 1) VillaDoorTraffic 由生产代码挂进场景树（此前任何套件都自建 traffic 节点，
##    生产挂载从无覆盖——「不在树上」的历史红账其实是 perf_probe 的
##    find_children(pattern, "*") 假阳性：4.7.2 该通配类型匹配不到任何节点，
##    探针实证全新同名 dummy 也打不中，必须 find_child 或 type="" 才找得到）；
## 2) 节点每物理帧真实 tick（生产脚本自带 ticks 计数）；
## 3) 带 ai_open_from 的门数足以喂恢复系统。
## 只建一次图（全量建别墅 + 烘焙导航），断言沿顺序推进。

var checks := 0
var failed := 0
func ok(value: bool, label: String) -> void:
    checks += 1
    if not value: failed += 1
    print("OK " if value else "[FAIL] ", label)
func _ready() -> void:
    run.call_deferred()

func run() -> void:
    var builder := load("res://scripts/world/villa_mission_builder.gd")
    var host := Node3D.new()
    add_child(host)
    var built: Dictionary = await builder.initialize(host)
    ok(bool(built.get("ok", false)), "生产路径别墅任务线构建成功")
    if not bool(built.get("ok", false)):
        print("[DOOR-TRAFFIC] checks=%d failed=%d" % [checks, failed])
        get_tree().quit(failed)
        return
    var traffic: Node = host.find_child("VillaDoorTraffic", true, false)
    ok(traffic != null, "VillaDoorTraffic 由生产 initialize 挂进树（find_child 可寻址）")
    if traffic == null:
        print("[DOOR-TRAFFIC] checks=%d failed=%d" % [checks, failed])
        get_tree().quit(failed)
        return
    ok(traffic.is_inside_tree(), "节点在场景树内")
    ok(str(traffic.get_script().resource_path).ends_with("villa_door_traffic.gd"), "挂的是生产脚本")
    var doors_with_meta := 0
    for d in host.get_meta("villa_mission").doors.values():
        if is_instance_valid(d) and d.has_meta("ai_open_from"):
            doors_with_meta += 1
    ok(doors_with_meta >= 20, "带 ai_open_from 的门数足喂恢复系统（%d）" % doors_with_meta)
    for i in 30:
        await get_tree().physics_frame
    ok(int(traffic.get("ticks")) >= 25, "30 物理帧内真实 tick（ticks=%s）" % traffic.get("ticks"))
    ok(traffic.is_inside_tree(), "30 帧后仍在树上（无中途释放）")
    print("[DOOR-TRAFFIC] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(failed)
