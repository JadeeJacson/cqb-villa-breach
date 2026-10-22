extends RefCounted
## 实验室总表（单一事实来源）。
##
## 三档，对应制作人 2026-10-22 的整理口径：
## - INTEGRATION 接入中：内容已合入 main，但还没替换主游戏里的同类实现，正要接入。
##   入口：主菜单右侧「实验室 · 接入中」（与「新别墅 · 环境预览」同一类侧边入口）。
## - WHITEBOX 白膜：只在单一白膜平地里做的纯实验。入口：双击 start-whitebox-labs.bat。
## - ARCHIVE 归档：主游戏已经取代，只留来对照，不再在菜单里露出。
##
## 已经替换进主游戏的内容不在这张表里（见 docs/LAB-MAP-2026-10-22.md 第一节）。
## 加实验室只改这张表；scene 不存在时按钮自动置灰并标「待补」，不会崩。
## 不注册 class_name：headless 回归里全局类表可能没更新，引用方一律 preload。

const TIER_INTEGRATION := "integration"
const TIER_WHITEBOX := "whitebox"
const TIER_ARCHIVE := "archive"
const TIER_ORDER := [TIER_INTEGRATION, TIER_WHITEBOX, TIER_ARCHIVE]

const TIER_TITLES := {
    TIER_INTEGRATION: "接入中 · 正要接入主游戏",
    TIER_WHITEBOX: "白膜实验室 · 单白膜平地实验",
    TIER_ARCHIVE: "已归档 · 主游戏已取代，仅供对照",
}

const TIER_NOTES := {
    TIER_INTEGRATION: "内容已在 main，尚未替换主游戏同类实现。每个实验室在独立窗口打开。",
    TIER_WHITEBOX: "不依赖地图、任务与 AI；每个实验室在独立窗口打开，Esc 通常直接退出该窗口。",
    TIER_ARCHIVE: "对应功能已进入主游戏，这些入口不再维护；保留是因为回归套件仍引用其中一部分。",
}

## 字段：id / tier / group / title / scene / note；可选 engine_args（放在场景路径之前）、
## user_args（放在 -- 之后）、pending（true = 场景尚未提供，按钮置灰）。
## 同一 tier 内相同 group 必须相邻（hub 按出现顺序分组）。
const ENTRIES := [
    # ---------------- 接入中 ----------------
    {
        "id": "weapon_roster", "tier": TIER_INTEGRATION, "group": "枪械",
        "title": "武器候选陈列 · AR / AK / SMG / 霰弹枪",
        "scene": "res://scenes/labs/weapon_roster_lab.tscn",
        "engine_args": ["--resolution", "1600x900"],
        "note": "SMG、霰弹枪的外观与语义锚点已合入 main，但第一人称（FpsDirector / V4 手臂 / 换弹）还没接。A/K/S/G 切枪，1–6 切视角，M 拆弹匣。",
    },
    {
        "id": "locomotion_m3", "tier": TIER_INTEGRATION, "group": "人物",
        "title": "M3 八方向移动 · 站 / 蹲 / 探头",
        "scene": "res://tests/character_locomotion/preview.tscn",
        "note": "目标是接进 gameplay_rig 替换现有走位。现为隔离样板（WASD / Shift / C / Q / E，Esc 退出），不替换正式 AI。",
    },
    # ---------------- 白膜 ----------------
    {
        "id": "character_v2_lab", "tier": TIER_WHITEBOX, "group": "人物",
        "title": "人物 V2 · 蒙皮 / IK / 瞄准",
        "scene": "res://scenes/labs/character_v2_lab.tscn",
        "note": "V2 研究场景（#1/#2）。生产角色已改用原生 164 骨 gameplay_rig。",
    },
    {
        "id": "character_v2_authoring_lab", "tier": TIER_WHITEBOX, "group": "人物",
        "title": "人物 V2 · 全身 / 手指 / 脚踝 authoring",
        "scene": "res://scenes/labs/character_v2_authoring_lab.tscn",
        "note": "#4。",
    },
    {
        "id": "character_v2_foot_contact_lab", "tier": TIER_WHITEBOX, "group": "人物",
        "title": "人物 V2 · 站立脚接触",
        "scene": "res://scenes/labs/character_v2_foot_contact_lab.tscn",
        "note": "#6。",
    },
    {
        "id": "character_v2_stand_crouch_lab", "tier": TIER_WHITEBOX, "group": "人物",
        "title": "人物 V2 · 站 → 蹲过渡",
        "scene": "res://scenes/labs/character_v2_stand_crouch_lab.tscn",
        "note": "#8。",
    },
    {
        "id": "character_wardrobe", "tier": TIER_WHITEBOX, "group": "人物",
        "title": "人物服装 · 形体与褶皱",
        "scene": "res://tests/character_wardrobe/capture.tscn",
        "note": "#28。材质已接入主游戏人物，服装形体仍在这里看。",
    },
    {
        "id": "character_ak_integration_lab", "tier": TIER_WHITEBOX, "group": "人物",
        "title": "人物 V2 × AK · 接触与换弹",
        "scene": "res://scenes/labs/character_ak_integration_lab.tscn",
        "note": "#10。",
    },
    {
        "id": "reference_character", "tier": TIER_WHITEBOX, "group": "人物",
        "title": "参考人物重制（164 骨精确兼容）",
        "scene": "", "pending": true,
        "note": "PR #46：视觉门槛未过、Godot 观察入口未建。恢复入口见 art_sources/characters/reference_operator/README.md。",
    },
    {
        "id": "character_ragdoll_lab", "tier": TIER_WHITEBOX, "group": "死亡 / 布娃娃",
        "title": "布娃娃 · 基础实验室",
        "scene": "res://scenes/labs/character_ragdoll_lab.tscn",
        "note": "#26。死亡表现已接入主游戏，这些是调参用。",
    },
    {
        "id": "character_ragdoll_motion_lab", "tier": TIER_WHITEBOX, "group": "死亡 / 布娃娃",
        "title": "布娃娃 · 运动惯性",
        "scene": "res://scenes/labs/character_ragdoll_motion_lab.tscn",
        "note": "",
    },
    {
        "id": "character_ragdoll_bridge_lab", "tier": TIER_WHITEBOX, "group": "死亡 / 布娃娃",
        "title": "布娃娃 · 动画到物理交接",
        "scene": "res://scenes/labs/character_ragdoll_bridge_lab.tscn",
        "note": "",
    },
    {
        "id": "character_ragdoll_aftermath_lab", "tier": TIER_WHITEBOX, "group": "死亡 / 布娃娃",
        "title": "布娃娃 · 倒地后",
        "scene": "res://scenes/labs/character_ragdoll_aftermath_lab.tscn",
        "note": "",
    },
    {
        "id": "death_showcase", "tier": TIER_WHITEBOX, "group": "死亡 / 布娃娃",
        "title": "死亡展示 · 总览",
        "scene": "res://scenes/labs/character_death_showcase.tscn",
        "note": "",
    },
    {
        "id": "death_environment", "tier": TIER_WHITEBOX, "group": "死亡 / 布娃娃",
        "title": "死亡展示 · 环境（墙 / 家具 / 楼梯）",
        "scene": "res://scenes/labs/character_death_environment_showcase.tscn",
        "note": "",
    },
    {
        "id": "death_field", "tier": TIER_WHITEBOX, "group": "死亡 / 布娃娃",
        "title": "死亡展示 · 场地",
        "scene": "res://scenes/labs/character_death_field_showcase.tscn",
        "note": "",
    },
    {
        "id": "death_impact", "tier": TIER_WHITEBOX, "group": "死亡 / 布娃娃",
        "title": "死亡展示 · 冲击",
        "scene": "res://scenes/labs/character_death_impact_showcase.tscn",
        "note": "",
    },
    {
        "id": "death_lifecycle", "tier": TIER_WHITEBOX, "group": "死亡 / 布娃娃",
        "title": "死亡展示 · 生命周期与回收",
        "scene": "res://scenes/labs/character_death_lifecycle_showcase.tscn",
        "note": "",
    },
    {
        "id": "death_release", "tier": TIER_WHITEBOX, "group": "死亡 / 布娃娃",
        "title": "死亡展示 · 武器脱手",
        "scene": "res://scenes/labs/character_death_release_showcase.tscn",
        "note": "",
    },
    {
        "id": "death_stair_arm", "tier": TIER_WHITEBOX, "group": "死亡 / 布娃娃",
        "title": "死亡展示 · 楼梯与手臂",
        "scene": "res://scenes/labs/character_death_stair_arm_showcase.tscn",
        "note": "",
    },
    {
        "id": "death_stress", "tier": TIER_WHITEBOX, "group": "死亡 / 布娃娃",
        "title": "死亡展示 · 多尸体压力",
        "scene": "res://scenes/labs/character_death_stress_showcase.tscn",
        "note": "",
    },
    {
        "id": "death_tuning", "tier": TIER_WHITEBOX, "group": "死亡 / 布娃娃",
        "title": "死亡展示 · 调参",
        "scene": "res://scenes/labs/character_death_tuning_showcase.tscn",
        "note": "",
    },
    {
        "id": "carbine_model_lab", "tier": TIER_WHITEBOX, "group": "枪械",
        "title": "AR 卡宾枪模型",
        "scene": "res://scenes/labs/carbine_model_lab.tscn",
        "note": "#5。首次打开前需要 import；start-whitebox-labs.bat 会自动做。",
    },
    {
        "id": "realistic_weapon_lab", "tier": TIER_WHITEBOX, "group": "枪械",
        "title": "写实 AR / AK 外观（旧陈列）",
        "scene": "res://scenes/labs/realistic_weapon_lab.tscn",
        "engine_args": ["--resolution", "1600x900"],
        "note": "#7。只含 AR/AK；四把枪一起看用上面「武器候选陈列」。",
    },
    {
        "id": "square_reflex_library_lab", "tier": TIER_WHITEBOX, "group": "枪械",
        "title": "方形反射镜资产库",
        "scene": "res://scenes/labs/square_reflex_library_lab.tscn",
        "note": "#12/#14。资产库本身仍被主游戏 FPS 使用。",
    },
    {
        "id": "fps_ak_reddot_lab", "tier": TIER_WHITEBOX, "group": "枪械",
        "title": "FPS · AK 手臂与红点 ADS",
        "scene": "res://scenes/labs/fps_ak_reddot_lab.tscn",
        "note": "#11。FPS 管线已并入 main（PR #48），主游戏里直接看。",
    },
    {
        "id": "fps_ak_reload_lab", "tier": TIER_WHITEBOX, "group": "枪械",
        "title": "FPS · 手部 v2 与 AK 战术换弹",
        "scene": "res://scenes/labs/fps_ak_reload_lab.tscn",
        "note": "#15。",
    },
    {
        "id": "blood_lab", "tier": TIER_WHITEBOX, "group": "其他",
        "title": "血迹观察场",
        "scene": "res://scenes/labs/blood_lab.tscn",
        "note": "#13。血迹已在主游戏，调参用。",
    },
    {
        "id": "prop_lab", "tier": TIER_WHITEBOX, "group": "其他",
        "title": "素材检视场（props 库）",
        "scene": "res://scenes/prop_lab.tscn",
        "note": "原 start-lab.bat 的默认场景。",
    },
    # ---------------- 归档 ----------------
    {
        "id": "villa_art_slice", "tier": TIER_ARCHIVE, "group": "别墅",
        "title": "新别墅 · 起居翼精修切片",
        "scene": "res://scenes/dev/villa_art_slice.tscn",
        "note": "整栋家具别墅已是主游戏默认别墅（missions.gd runtime_builder）。主菜单「新别墅 · 环境预览」与 art_entry 回归仍指向它。",
    },
    {
        "id": "level_sample_lab", "tier": TIER_ARCHIVE, "group": "别墅",
        "title": "M0 地图技术样板",
        "scene": "res://scenes/dev/level_sample_lab.tscn",
        "note": "M0 尺度 / 管线试验件，已被整栋别墅取代。",
    },
]


static func entries(tier: String) -> Array:
    var out: Array = []
    for e in ENTRIES:
        if String(e["tier"]) == tier:
            out.append(e)
    return out
