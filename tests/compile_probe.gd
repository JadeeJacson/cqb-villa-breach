extends SceneTree
## 一次性编译探针：只问「这些脚本能不能 parse」，十几秒出结果，不用等整轮回归。
## 用法：godot --headless --path . --script res://tests/compile_probe.gd
## 注意：--script 方式不实例化 autoload，所以出现「Identifier not found: SoundBus」这类
## 是探针本身的假阳性；真正的目标是自己写的语法/函数名错误（parse error）。

const TARGETS := [
    "res://tests/verify_m870_action_machine.gd",
    "res://scripts/fps/shotgun/m870_twist.gd",
    "res://scripts/fps/shotgun/m870_hand_shapes.gd",
    "res://scripts/fps/shotgun/m870_sleeve_skin.gd",
    "res://scripts/fps/shotgun/m870_pose_pipeline.gd",
    "res://scripts/fps/shotgun/m870_action_machine.gd",
    "res://scripts/fps/shotgun/m870_fps_view.gd",
    "res://scripts/fps/shotgun/m870_fps_director.gd",
    "res://scripts/dev/m870_fps_arms_lab.gd",
    "res://tests/verify_m870_fps_arms.gd",
    "res://tests/support/m870_geometry.gd",
    "res://scripts/dev/m870_user_model_lab.gd",
    "res://scripts/weapons/m870_model.gd",
    "res://tests/verify_m870_user_model.gd",
    "res://scripts/vfx/blood_surface.gd",
    "res://assets/vfx/blood/blood_textures.gd",
    "res://scripts/dev/blood_lab.gd",
    "res://tests/verify_blood.gd",
    "res://tests/verify_blood_baseline.gd",
    "res://scripts/world/door.gd",
    "res://scripts/world/rooms.gd",
    "res://scripts/world/occlusion.gd",
    "res://scripts/world/furniture_kit.gd",
    "res://scripts/world/missions.gd",
    "res://scripts/world/level_builder.gd",
    "res://scripts/world/effects.gd",
    "res://scripts/player/player.gd",
    "res://scripts/ai/humanoid_rig.gd",
    "res://scripts/ai/hitboxes.gd",
    "res://scripts/ai/hostage.gd",
    "res://scripts/ai/enemy.gd",
    "res://scripts/ai/buddy.gd",
    "res://scripts/ai/cover_survey.gd",
    "res://scripts/weapons/weapon.gd",
    "res://scripts/weapons/weapon_data.gd",
    "res://scripts/weapons/gun_kit.gd",
    "res://scripts/weapons/weapon_manager.gd",
    "res://scripts/core/audio_manager.gd",
    "res://scripts/core/game_state.gd",
    "res://scripts/core/game_manager.gd",
    "res://scripts/ui/hud.gd",
    "res://scripts/ui/perf_probe.gd",
    "res://scripts/ui/main_menu.gd",
    "res://scripts/ui/ui_kit.gd",
    "res://scripts/ui/ui_deco.gd",
    "res://scripts/ui/pause_menu.gd",
    "res://scripts/ui/results.gd",
    "res://scripts/lab/lab_registry.gd",
    "res://scripts/lab/lab_hub.gd",
    "res://scripts/main.gd",
    "res://tests/verify.gd",
    # 自建探针也常驻：它们和被测代码一样会腐烂，放进清单才不会等到某天跑挂了才发现。
    # 注意 probe_prop.gd 只能在**场景模式**跑（它要用 autoload 的 Effects），
    # 这里只验它能不能 parse。
    "res://tests/probe_rig.gd",
    "res://tests/probe_gunhold.gd",
    "res://tests/probe_prop.gd",
    "res://tests/probe_enemy_rig.gd",
    "res://tests/probe_floorplan.gd",
    "res://scripts/world/floors.gd",
    "res://tests/probe_guns.gd",
    "res://tests/probe_kitdump.gd",
    "res://tests/probe_glb_plumb.gd",
    "res://tests/probe_cover.gd",
    "res://tests/probe_crouch.gd",
    "res://tests/solve_crouch.gd",
    "res://tests/shot_rig.gd",
    # 2026-10-10 地图体检这轮补：另三张图的构建器以前不在清单里，改完只能等整轮回归才炸。
    "res://scripts/world/depot_builder.gd",
    "res://scripts/world/mall_builder.gd",
    "res://scripts/world/motel_builder.gd",
    "res://tests/probe_map_audit.gd",
    # 第 4 批 4A：威慑度量具。它自己会抽随机数（士气底线），所以独立进程跑、不进回归，
    # 但必须跟着被测代码一起被 parse 检查 —— 否则它腐烂了没人知道。
    "res://tests/probe_intimidation.gd",
    "res://tests/verify_foundation.gd",
    "res://tests/verify_spawn.gd",
    "res://tests/support/nav_audit_contract.gd",
    "res://tests/verify_audit_contract.gd",
    "res://scripts/world/level_definition.gd",
    "res://scripts/world/level_sample_builder.gd",
    "res://scripts/world/villa_living_builder.gd",
    "res://scripts/dev/villa_art_slice.gd",
    "res://tests/verify_villa_art.gd",
    "res://tests/verify_render_layers.gd",
    "res://tests/verify_art_entry.gd",
    "res://tests/verify_nav_ready.gd",
    "res://scripts/weapons/viewmodel_rig.gd",
    "res://scripts/dev/level_sample_lab.gd",
    "res://tests/verify_level_definition.gd",
    "res://tests/verify_level_sample.gd",
    "res://tests/verify_door_space.gd",
]


func _initialize() -> void:
    for p in TARGETS:
        var s := load(p)
        print("PROBE %s -> %s" % [p, "OK" if s != null else "FAIL"])
    quit(0)
