extends Node3D
## spec 图四玩法真开局冒烟（2026-11-04 包一修复的验收）：
## 教学楼（4）/ 电视台（5）× 四玩法逐一按主管线同款路径开局 ——
## Missions.builder 装配真图，再走 ObjectiveDirector.setup(host, gm, builder,
## mission, op)（与 main.gd 同一调用、同一参数来源），验导演行/玩法逐项等于
## spec.operations 配表；同时验 Scenarios.lookup 的 spec 派生行与配表一致
## （单一来源：改 spec 一处，两条路径同时变，才证明没抄第二份数字）。
## 跑法：Godot --headless --path . res://tests/verify_spec_ops_launch.tscn
const Missions = preload("res://scripts/world/missions.gd")
const Scenarios = preload("res://scripts/world/scenarios.gd")
const Objectives = preload("res://scripts/world/objectives.gd")
const Director = preload("res://scripts/world/objective_director.gd")

var checks := 0
var failed := 0


func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
    print("[SPEC-OPS] ", "OK   " if ok else "FAIL ", label)


func _par_of(row: Dictionary) -> Array:
    var out: Array = []
    for v in row.get("par", []):
        out.append(float(v))
    return out


func _ready() -> void:
    seed(20261104)
    for mission in [4, 5]:
        await _run_mission(mission)
    print("[SPEC-OPS-LAUNCH] checks=%d failed=%d" % [checks, failed])
    if is_instance_valid(Effects.level_root):
        Effects.level_root = null
    get_tree().quit(0 if failed == 0 else 1)


func _run_mission(mission: int) -> void:
    var builder: GDScript = Missions.builder(mission)
    var host := Node3D.new()
    host.name = "SpecHost%d" % mission
    add_child(host)
    var initialized: Dictionary = await builder.initialize(host)
    check(bool(initialized.get("ok", false)),
        "图 %d initialize 成功（%s）" % [mission, str(initialized.get("error", ""))])
    if not bool(initialized.get("ok", false)):
        host.queue_free()
        return
    var spec: Dictionary = builder.state(host)["spec"]
    var ops: Array = spec["operations"]
    check(ops.size() == 4, "图 %d spec 配表四行（实际 %d）" % [mission, ops.size()])
    var map_name := String(Missions.at(mission)["name"])
    for op in range(4):
        var cfg: Dictionary = ops[op]
        var tag := "%s · %s" % [map_name, Objectives.name_of(op)]
        # —— 不进场景的记账路径：lookup 派生行与配表单一来源
        var lr: Dictionary = Scenarios.lookup(mission, op)
        check(int(lr["op"]) == op, "%s：lookup 行如实报玩法（op=%d）" % [tag, int(lr["op"])])
        check(_par_of(lr) == _par_of(cfg), "%s：lookup 分数线 = spec 配表 %s" % [tag, str(_par_of(cfg))])
        if cfg.has("hold_seconds"):
            check(float(lr.get("hold_seconds", 0.0)) == float(cfg["hold_seconds"]),
                "%s：lookup 站圈时限 = spec 配表 %.0f" % [tag, float(cfg["hold_seconds"])])
        # —— 主管线真开局：导演 setup（main.gd 同款调用）
        var d = Director.new()
        add_child(d)
        d.setup(host, null, builder, mission, op)
        check(d.op == op, "%s：导演玩法 = 所选玩法（实际 %d）" % [tag, d.op])
        check(_par_of(d.row) == _par_of(cfg), "%s：导演行分数线 = spec 配表" % tag)
        check(String(d.row.get("name", "")) == tag, "%s：导演行名字如实（实际「%s」）" % [tag, String(d.row.get("name", ""))])
        if cfg.has("hold_seconds"):
            check(float(d.row.get("hold_seconds", 0.0)) == float(cfg["hold_seconds"]),
                "%s：导演行站圈时限 = spec 配表" % tag)
        if op != Objectives.SWEEP:
            check(not (d.row.get("beats", {}) as Dictionary).is_empty(),
                "%s：导演行带场上台本（builder 出行）" % tag)
        print("[SPEC-OPS] mission=%d op=%d director_op=%d par=%s hold=%s" % [
            mission, op, d.op, str(_par_of(d.row)), str(d.row.get("hold_seconds", "-"))])
        d.queue_free()
    host.queue_free()
    for i in 3:
        await get_tree().process_frame
