extends "res://scripts/main.gd"
## 经典地图任务场景三连（老夜栖旅舍 / 老北仓 / 老商场）。
## 与 motel_ring_mission.tscn 同一个模式：继承 main.gd，_enter_tree 里钉死
## mission_builder 与任务号，直接 auto_start 开局；回菜单回「经典地图」页。
## 选哪张由场景文件的 script 导出变量决定（三个 tscn 各带一个 LEGACY_KIND）。

@export var legacy_kind := "motel"     # motel / depot / mall

const Builders := {
    "motel": "res://scripts/world/legacy/legacy_motel_builder.gd",
    "depot": "res://scripts/world/legacy/legacy_depot_builder.gd",
    "mall": "res://scripts/world/legacy/legacy_mall_builder.gd",
}
const MISSION_IDS := {"motel": 2, "depot": 1, "mall": 3}


func _enter_tree() -> void:
    set_meta("mission_builder", load(String(Builders.get(legacy_kind, Builders["motel"]))))
    GameState.mission = int(MISSION_IDS.get(legacy_kind, 2))
    if legacy_kind != "depot":
        GameState.op = 0                # 老北仓的解救/守点由经典页选好 op 带进来
    GameState.daily_mode = false
    GameState.auto_start = true
    if legacy_kind == "depot":
        Engine.set_meta("legacy_depot_launch", true)
    elif legacy_kind == "mall":
        Engine.set_meta("legacy_mall_launch", true)


func _exit_tree() -> void:
    super()   # main.gd 的收尾（停声音、清 Effects.level_root）不能丢
    # 重定向旁路的 meta 只在本场景生命周期内有效——留着会让下一次从主菜单
    # 选「北仓·重置 / 商场·重制」被错误旁路到老图（回主菜单的路径不止一条）。
    Engine.set_meta("legacy_depot_launch", false)
    Engine.set_meta("legacy_mall_launch", false)


func _back_to_menu() -> void:
    GameState.daily_mode = false
    GameState.auto_start = false
    get_tree().paused = false
    if get_tree().change_scene_to_file("res://scenes/dev/legacy_maps.tscn") != OK:
        push_error("Cannot return to legacy maps page")
