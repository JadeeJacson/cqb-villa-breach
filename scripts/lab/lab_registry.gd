extends RefCounted
## 内容入口单一索引。旧 tier / entries API 保留给启动器和回归。
## category 面向玩家；历史样板只在“历史”分类显式展示。
const TIER_INTEGRATION := "integration"
const TIER_WHITEBOX := "whitebox"
const TIER_ARCHIVE := "archive"
const TIER_ORDER := [TIER_INTEGRATION, TIER_WHITEBOX, TIER_ARCHIVE]
const TIER_TITLES := {TIER_INTEGRATION: "接入样板", TIER_WHITEBOX: "独立实验", TIER_ARCHIVE: "历史对照"}
const TIER_NOTES := {TIER_INTEGRATION: "隔离样板不代表正式任务完成。", TIER_WHITEBOX: "独立窗口观察。", TIER_ARCHIVE: "保留原入口与回归引用。"}
const CATEGORIES := {"featured": "推荐", "weapons": "武器", "character": "人物", "maps": "地图", "systems": "表现 / 回放", "archive": "历史"}
const FEATURED_ORDER := ["open_effects_lab", "ar_fps_actions", "cs01_fps_actions", "m870_fps_arms", "weapon_roster", "depot_reset_mission", "locomotion_m3"]
const ENTRIES := [
    {
        "id": "open_effects_lab",
        "tier": "whitebox",
        "group": "开源技术实验",
        "title": "Open Effects · 综合效果实验版",
        "scene": "res://scenes/labs/open_effects_lab.tscn",
        "note": "独立光照/镜面/材质/道具对照场；准备脚本可接入主动布娃娃、Motion Matching 和手臂动作观察。不替换正式角色。",
        "category": "systems",
        "status": "实验 / WIP",
        "source_only": true,
        "featured": true
    },
    {
        "id": "locomotion_m3",
        "tier": "integration",
        "group": "人物",
        "title": "M3 八方向移动 · 站 / 蹲 / 探头",
        "scene": "res://tests/character_locomotion/preview.tscn",
        "note": "站立、蹲姿、八方向移动与探头的隔离样板，不替换正式角色。",
        "category": "character",
        "status": "调参 / 实验",
        "source_only": true,
        "featured": true
    },
    {
        "id": "weapon_roster",
        "tier": "integration",
        "group": "枪械",
        "title": "武器模型库 · AR / AK / BR01 / CS01",
        "scene": "res://scenes/labs/weapon_roster_lab.tscn",
        "engine_args": [
            "--resolution",
            "1600x900"
        ],
        "note": "模型与附件观察；含 SMG、管式霰弹枪。第一人称动作请进专用实验场。",
        "category": "weapons",
        "status": "调参 / 实验",
        "featured": true
    },
    {
        "id": "neutral_portrait_exhibit",
        "tier": "whitebox",
        "group": "人物",
        "title": "人物小像 · 站姿、问候与表情",
        "scene": "res://scenes/labs/neutral_portrait_exhibit.tscn",
        "note": "独立的无武装人物展厅：自然呼吸、挥手、近看眨眼、微笑与侧看；按 L 比较柔光、北窗和暖侧光。不进入任务，也不改档案。",
        "category": "character",
        "status": "互动展厅"
    },
    {
        "id": "character_v2_lab",
        "tier": "whitebox",
        "group": "人物",
        "title": "人物 V2 · 蒙皮 / IK / 瞄准",
        "scene": "res://scenes/labs/character_v2_lab.tscn",
        "note": "V2 研究场景（#1/#2）。生产角色已改用原生 164 骨 gameplay_rig。",
        "category": "archive",
        "status": "历史对照"
    },
    {
        "id": "character_v2_authoring_lab",
        "tier": "whitebox",
        "group": "人物",
        "title": "人物 V2 · 全身 / 手指 / 脚踝 authoring",
        "scene": "res://scenes/labs/character_v2_authoring_lab.tscn",
        "note": "独立观察与调参；不代表完整任务或最终效果验收。",
        "category": "archive",
        "status": "历史对照"
    },
    {
        "id": "character_v2_foot_contact_lab",
        "tier": "whitebox",
        "group": "人物",
        "title": "人物 V2 · 站立脚接触",
        "scene": "res://scenes/labs/character_v2_foot_contact_lab.tscn",
        "note": "独立观察与调参；不代表完整任务或最终效果验收。",
        "category": "archive",
        "status": "历史对照"
    },
    {
        "id": "character_v2_stand_crouch_lab",
        "tier": "whitebox",
        "group": "人物",
        "title": "人物 V2 · 站 → 蹲过渡",
        "scene": "res://scenes/labs/character_v2_stand_crouch_lab.tscn",
        "note": "独立观察与调参；不代表完整任务或最终效果验收。",
        "category": "archive",
        "status": "历史对照"
    },
    {
        "id": "character_wardrobe",
        "tier": "whitebox",
        "group": "人物",
        "title": "人物服装 · 形体与褶皱",
        "scene": "res://tests/character_wardrobe/capture.tscn",
        "note": "服装形体与材质观察；自动捕获场，可能自行结束。",
        "category": "character",
        "status": "调参 / 实验",
        "source_only": true
    },
    {
        "id": "character_ak_integration_lab",
        "tier": "whitebox",
        "group": "人物",
        "title": "人物 V2 × AK · 接触与换弹",
        "scene": "res://scenes/labs/character_ak_integration_lab.tscn",
        "note": "独立观察与调参；不代表完整任务或最终效果验收。",
        "category": "archive",
        "status": "历史对照"
    },
    {
        "id": "reference_character",
        "tier": "whitebox",
        "group": "人物",
        "title": "参考人物重制（164 骨精确兼容）",
        "scene": "",
        "pending": true,
        "note": "未提供可运行观察场；保留制作占位，不可启动。",
        "category": "archive",
        "status": "历史对照"
    },
    {
        "id": "blood_lab",
        "tier": "whitebox",
        "group": "其他",
        "title": "血迹观察场",
        "scene": "res://scenes/labs/blood_lab.tscn",
        "note": "血迹已接入正式游戏；此处用于单项观察。",
        "category": "systems",
        "status": "调参 / 实验"
    },
    {
        "id": "prop_lab",
        "tier": "whitebox",
        "group": "其他",
        "title": "素材检视场（props 库）",
        "scene": "res://scenes/prop_lab.tscn",
        "note": "原 start-lab.bat 的默认场景。",
        "category": "systems",
        "status": "调参 / 实验"
    },
    {
        "id": "replay_core",
        "title": "回放核心 · 观察场",
        "scene": "res://scenes/labs/replay_core_lab.tscn",
        "category": "systems",
        "note": "回放模块单项实验；整局录制与保存回放请用主菜单。",
        "tier": "whitebox",
        "group": "其他",
        "status": "实验 / WIP"
    },
    {
        "id": "depot_reset_mission",
        "bootstrap": "res://scripts/lab/depot_bootstrap.gd",
        "source_only": true,
        "title": "北仓重置 · 封存行动",
        "scene": "res://scenes/dev/depot_reset_mission.tscn",
        "category": "maps",
        "note": "独立重置任务；非默认北仓。独立记录，不等于最终平台验收。",
        "tier": "whitebox",
        "group": "地图",
        "status": "实验 / WIP",
        "featured": true
    },
    {
        "id": "depot_reset_preview",
        "title": "北仓重置 · 环境观察",
        "scene": "res://scenes/dev/depot_reset_preview.tscn",
        "category": "maps",
        "note": "新北仓空间与美术预览，不是任务通关。",
        "tier": "whitebox",
        "group": "地图",
        "status": "实验 / WIP"
    },
    {
        "id": "depot_art_library",
        "bootstrap": "res://scripts/lab/depot_bootstrap.gd",
        "source_only": true,
        "user_args": ["--depot-lab"],
        "title": "北仓重置 · 实体调试场",
        "scene": "res://scenes/dev/depot_reset_production_lab.tscn",
        "category": "maps",
        "note": "真实玩家、队友与目标的独立调试场，不是正式评级任务。",
        "tier": "whitebox",
        "group": "地图",
        "status": "实验 / WIP"
    },
    {
        "id": "motel_ring",
        "title": "夜栖旅馆 · 双环行动",
        "scene": "res://scenes/dev/motel_ring_select.tscn",
        "category": "maps",
        "note": "选择行动和规模；主菜单也保留快捷入口。",
        "tier": "whitebox",
        "group": "地图",
        "status": "实验 / WIP"
    },
    {
        "id": "villa_city_context",
        "title": "别墅 · 街区与天际线",
        "scene": "res://scenes/dev/villa_city_context_preview.tscn",
        "category": "maps",
        "note": "环境预览，不含完整行动；正式别墅请从主菜单开局。",
        "tier": "whitebox",
        "group": "地图",
        "status": "实验 / WIP"
    },
    {
        # P1 主菜单聚焦（2026-11-26）：WIP 图移出首屏地图行后，从这里仍可玩。
        # --mission=N 压过存档（game_state._mission_from_cmdline），--auto 直接开局，
        # 走 main.gd 主管线（spec 派生行），共享生涯；无需 bootstrap/独立存档。
        "id": "classroom_play",
        "title": "放学后教学楼 · 行动（WIP）",
        "scene": "res://scenes/main.tscn",
        "user_args": ["--mission=4", "--auto"],
        "category": "maps",
        "note": "第 5 张正位图，日间教学楼；几何账与分数线未实机校准（验收点 A）。",
        "tier": "whitebox",
        "group": "地图",
        "status": "实验 / WIP"
    },
    {
        "id": "tv_station_play",
        "title": "深夜电视台 · 行动（WIP）",
        "scene": "res://scenes/main.tscn",
        "user_args": ["--mission=5", "--auto"],
        "category": "maps",
        "note": "第 6 张正位图，site 数据驱动；par 估算未实机校准（验收点 A）。零号频道恐怖模式另见主菜单。",
        "tier": "whitebox",
        "group": "地图",
        "status": "实验 / WIP"
    },
    {
        "id": "carbine_model_lab",
        "tier": "whitebox",
        "group": "枪械",
        "title": "AR 卡宾枪模型",
        "scene": "res://scenes/labs/carbine_model_lab.tscn",
        "note": "早期卡宾枪外观与可拆弹匣对照。",
        "category": "archive",
        "status": "历史对照"
    },
    {
        "id": "realistic_weapon_lab",
        "tier": "whitebox",
        "group": "枪械",
        "title": "写实 AR / AK 外观（旧陈列）",
        "scene": "res://scenes/labs/realistic_weapon_lab.tscn",
        "engine_args": [
            "--resolution",
            "1600x900"
        ],
        "note": "旧 AR / AK 陈列；新模型请使用武器模型库。",
        "category": "archive",
        "status": "历史对照"
    },
    {
        "id": "square_reflex_library_lab",
        "tier": "whitebox",
        "group": "枪械",
        "title": "方形反射镜资产库",
        "scene": "res://scenes/labs/square_reflex_library_lab.tscn",
        "note": "资产库本身仍被主游戏 FPS 使用。",
        "category": "weapons",
        "status": "调参 / 实验"
    },
    {
        "id": "fps_ak_reddot_lab",
        "tier": "whitebox",
        "group": "枪械",
        "title": "FPS · AK 手臂与红点 ADS",
        "scene": "res://scenes/labs/fps_ak_reddot_lab.tscn",
        "note": "AK 第一人称管线已用于主游戏；此处用于单项观察。",
        "category": "weapons",
        "status": "调参 / 实验"
    },
    {
        "id": "fps_ak_reload_lab",
        "tier": "whitebox",
        "group": "枪械",
        "title": "FPS · 手部 v2 与 AK 战术换弹",
        "scene": "res://scenes/labs/fps_ak_reload_lab.tscn",
        "note": "独立观察与调参；不代表完整任务或最终效果验收。",
        "category": "weapons",
        "status": "调参 / 实验"
    },
    {
        "id": "ar_fps_actions",
        "title": "AR 长导轨 · 第一人称动作",
        "scene": "res://scenes/labs/ar_fps_actions_lab.tscn",
        "category": "weapons",
        "note": "开火、瞄准、换弹与检视；O 切换瞄具。使用测试库存，不计生涯。",
        "tier": "whitebox",
        "group": "枪械",
        "status": "实验 / WIP",
        "source_only": true,
        "featured": true
    },
    {
        "id": "cs01_fps_actions",
        "title": "CS01 · 第一人称动作",
        "scene": "res://scenes/labs/cs01_fps_actions_lab.tscn",
        "category": "weapons",
        "note": "CS01 动作与枪托观察；使用测试库存，不是正式关卡。",
        "tier": "whitebox",
        "group": "枪械",
        "status": "实验 / WIP",
        "source_only": true,
        "featured": true
    },
    {
        "id": "m870_fps_arms",
        "title": "M870 · 第一人称动作",
        "scene": "res://scenes/labs/m870_fps_arms_lab.tscn",
        "category": "weapons",
        "note": "手臂、装填与泵动观察；完整任务和目标平台仍待验收。",
        "tier": "whitebox",
        "group": "枪械",
        "status": "实验 / WIP",
        "featured": true
    },
    {
        "id": "m870_user_model",
        "title": "M870 · 用户模型",
        "scene": "res://scenes/labs/m870_user_model_lab.tscn",
        "category": "weapons",
        "note": "用户模型、瞄具与活动件观察。",
        "tier": "whitebox",
        "group": "枪械",
        "status": "实验 / WIP"
    },
    {
        "id": "pistol_model",
        "title": "P17 · 手枪模型",
        "scene": "res://scenes/labs/pistol_model_lab.tscn",
        "category": "weapons",
        "note": "手枪外观与附件观察；正式游戏使用副武器槽。",
        "tier": "whitebox",
        "group": "枪械",
        "status": "实验 / WIP"
    },
    {
        "id": "ar_game",
        "title": "AR 长导轨 · 游戏候选",
        "scene": "res://scenes/main.tscn",
        "category": "weapons",
        "note": "独立打开主菜单，保留原装备与解锁；开始行动后观察。未完成整局与目标平台验收。",
        "tier": "whitebox",
        "group": "枪械",
        "status": "实验 / WIP",
        "environment": {
            "CQB_AR_FPS": "1"
        }
    },
    {
        "id": "cs01_game",
        "title": "CS01 · 游戏候选",
        "scene": "res://scenes/main.tscn",
        "category": "weapons",
        "note": "独立打开主菜单，保留原装备与解锁；开始行动后观察。未完成整局与目标平台验收。",
        "tier": "whitebox",
        "group": "枪械",
        "status": "实验 / WIP",
        "environment": {
            "CQB_CS01_FPS": "1"
        }
    },
    {
        "id": "m870_game",
        "title": "M870 · 游戏候选",
        "scene": "res://scenes/main.tscn",
        "category": "weapons",
        "note": "独立打开主菜单，保留原装备与解锁；开始行动后观察。未完成整局与目标平台验收。",
        "tier": "whitebox",
        "group": "枪械",
        "status": "实验 / WIP",
        "environment": {
            "CQB_M870_FPS": "1"
        }
    },
    {
        "id": "character_ragdoll_lab",
        "tier": "whitebox",
        "group": "死亡 / 布娃娃",
        "title": "布娃娃 · 基础实验室",
        "scene": "res://scenes/labs/character_ragdoll_lab.tscn",
        "note": "死亡表现已接入主游戏，这些是调参用。",
        "category": "character",
        "status": "调参 / 实验"
    },
    {
        "id": "character_ragdoll_motion_lab",
        "tier": "whitebox",
        "group": "死亡 / 布娃娃",
        "title": "布娃娃 · 运动惯性",
        "scene": "res://scenes/labs/character_ragdoll_motion_lab.tscn",
        "note": "独立观察与调参；不代表完整任务或最终效果验收。",
        "category": "character",
        "status": "调参 / 实验"
    },
    {
        "id": "character_ragdoll_bridge_lab",
        "tier": "whitebox",
        "group": "死亡 / 布娃娃",
        "title": "布娃娃 · 动画到物理交接",
        "scene": "res://scenes/labs/character_ragdoll_bridge_lab.tscn",
        "note": "独立观察与调参；不代表完整任务或最终效果验收。",
        "category": "character",
        "status": "调参 / 实验"
    },
    {
        "id": "character_ragdoll_aftermath_lab",
        "tier": "whitebox",
        "group": "死亡 / 布娃娃",
        "title": "布娃娃 · 倒地后",
        "scene": "res://scenes/labs/character_ragdoll_aftermath_lab.tscn",
        "note": "独立观察与调参；不代表完整任务或最终效果验收。",
        "category": "character",
        "status": "调参 / 实验"
    },
    {
        "id": "death_showcase",
        "tier": "whitebox",
        "group": "死亡 / 布娃娃",
        "title": "死亡展示 · 总览",
        "scene": "res://scenes/labs/character_death_showcase.tscn",
        "note": "独立观察与调参；不代表完整任务或最终效果验收。",
        "category": "character",
        "status": "调参 / 实验"
    },
    {
        "id": "death_environment",
        "tier": "whitebox",
        "group": "死亡 / 布娃娃",
        "title": "死亡展示 · 环境（墙 / 家具 / 楼梯）",
        "scene": "res://scenes/labs/character_death_environment_showcase.tscn",
        "note": "独立观察与调参；不代表完整任务或最终效果验收。",
        "category": "character",
        "status": "调参 / 实验"
    },
    {
        "id": "death_field",
        "tier": "whitebox",
        "group": "死亡 / 布娃娃",
        "title": "死亡展示 · 场地",
        "scene": "res://scenes/labs/character_death_field_showcase.tscn",
        "note": "独立观察与调参；不代表完整任务或最终效果验收。",
        "category": "character",
        "status": "调参 / 实验"
    },
    {
        "id": "death_impact",
        "tier": "whitebox",
        "group": "死亡 / 布娃娃",
        "title": "死亡展示 · 冲击",
        "scene": "res://scenes/labs/character_death_impact_showcase.tscn",
        "note": "独立观察与调参；不代表完整任务或最终效果验收。",
        "category": "character",
        "status": "调参 / 实验"
    },
    {
        "id": "death_lifecycle",
        "tier": "whitebox",
        "group": "死亡 / 布娃娃",
        "title": "死亡展示 · 生命周期与回收",
        "scene": "res://scenes/labs/character_death_lifecycle_showcase.tscn",
        "note": "独立观察与调参；不代表完整任务或最终效果验收。",
        "category": "character",
        "status": "调参 / 实验"
    },
    {
        "id": "death_release",
        "tier": "whitebox",
        "group": "死亡 / 布娃娃",
        "title": "死亡展示 · 武器脱手",
        "scene": "res://scenes/labs/character_death_release_showcase.tscn",
        "note": "独立观察与调参；不代表完整任务或最终效果验收。",
        "category": "character",
        "status": "调参 / 实验"
    },
    {
        "id": "death_stair_arm",
        "tier": "whitebox",
        "group": "死亡 / 布娃娃",
        "title": "死亡展示 · 楼梯与手臂",
        "scene": "res://scenes/labs/character_death_stair_arm_showcase.tscn",
        "note": "独立观察与调参；不代表完整任务或最终效果验收。",
        "category": "character",
        "status": "调参 / 实验"
    },
    {
        "id": "death_stress",
        "tier": "whitebox",
        "group": "死亡 / 布娃娃",
        "title": "死亡展示 · 多尸体压力",
        "scene": "res://scenes/labs/character_death_stress_showcase.tscn",
        "note": "独立观察与调参；不代表完整任务或最终效果验收。",
        "category": "character",
        "status": "调参 / 实验"
    },
    {
        "id": "death_tuning",
        "tier": "whitebox",
        "group": "死亡 / 布娃娃",
        "title": "死亡展示 · 调参",
        "scene": "res://scenes/labs/character_death_tuning_showcase.tscn",
        "note": "独立观察与调参；不代表完整任务或最终效果验收。",
        "category": "character",
        "status": "调参 / 实验"
    },
    {
        "id": "villa_art_slice",
        "tier": "archive",
        "group": "别墅",
        "title": "别墅 · 旧起居翼切片",
        "scene": "res://scenes/dev/villa_art_slice.tscn",
        "note": "历史美术切片；整栋别墅从主菜单开始行动。",
        "category": "archive",
        "status": "历史对照"
    },
    {
        "id": "level_sample_lab",
        "tier": "archive",
        "group": "别墅",
        "title": "M0 地图技术样板",
        "scene": "res://scenes/dev/level_sample_lab.tscn",
        "note": "M0 尺度 / 管线试验件，已被整栋别墅取代。",
        "category": "archive",
        "status": "历史对照"
    }
]

static func entries(tier: String) -> Array:
    return ENTRIES.filter(func(e: Dictionary) -> bool: return String(e["tier"]) == tier)

static func browse(category: String, query: String = "") -> Array:
    var found: Array = []
    var needle := query.strip_edges().to_lower()
    for entry in ENTRIES:
        var cat := String(entry.get("category", "archive"))
        # A search reaches all current categories, but never leaks historical entries.
        if category == "featured":
            if cat == "archive" or (needle.is_empty() and not bool(entry.get("featured", false))):
                continue
        elif cat != category:
            continue
        var text := "%s %s" % [entry["title"], entry["note"]]
        if needle.is_empty() or text.to_lower().contains(needle) or String(entry["id"]).to_lower().begins_with(needle):
            found.append(entry)
    if category == "featured" and needle.is_empty():
        found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return FEATURED_ORDER.find(a["id"]) < FEATURED_ORDER.find(b["id"]))
    return found

