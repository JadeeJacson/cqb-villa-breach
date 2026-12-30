extends SceneTree
## 我自己的编译探针：只问「这一轮玩法系统的脚本还编得过吗」，十几秒出结果。
## 为什么不并进 tests/compile_probe.gd：那份表现在正被并行 agent 改（新枪那一轮在动 weapons/*），
## 两个 agent 往同一个 const 数组里加行，谁后写谁覆盖。这份只装我这条线的文件。
## 用法：godot --headless --path . --script res://tests/compile_ops.gd
## 注意：--script 不实例化 autoload，所以出现「Identifier not found: EventBus/SoundBus」这类
## 是探针本身的假阳性；要看的是 parse error / 函数名写错。

const TARGETS := [
    "res://scripts/world/objectives.gd",
    "res://scripts/world/scenarios.gd",
    "res://scripts/world/objective_director.gd",
    "res://scripts/world/reinforcements.gd",
    "res://scripts/world/charge.gd",
    "res://scripts/ai/hostage.gd",
    "res://scripts/world/missions.gd",
    "res://scripts/world/level_builder.gd",
    "res://scripts/world/depot_builder.gd",
    "res://scripts/core/game_manager.gd",
    "res://scripts/core/game_state.gd",
    "res://scripts/main.gd",
    "res://scripts/ui/hud.gd",
    "res://scripts/ui/loading_gate.gd",
    "res://scripts/ui/results.gd",
    "res://scripts/ui/main_menu.gd",
    "res://tests/verify_ops.gd",
    "res://tests/probe_anchors.gd",
]


func _initialize() -> void:
    var bad := 0
    for p in TARGETS:
        var s := load(p)
        if s == null or not (s is GDScript):
            print("[OPS-COMPILE] 载入失败 %s" % p)
            bad += 1
            continue
        if not (s as GDScript).can_instantiate():
            print("[OPS-COMPILE] 可疑（can_instantiate=false）%s" % p)
        print("[OPS-COMPILE] OK %s" % p)
    print("[OPS-COMPILE] 共 %d 份，失败 %d" % [TARGETS.size(), bad])
    quit(bad)
