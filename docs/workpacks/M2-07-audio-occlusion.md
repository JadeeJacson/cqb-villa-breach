# [WP M2-07] 声音区域、脚步材质与遮蔽

- **目标**：每个房间有声学区域（混响/音色），脚步与弹着声按表面材质变化；关门后声音被削弱；房间级可见性遮蔽覆盖 M2 新家具。
- **环境**：🟦（headless 可验证数据与总线；真实听感 🟩 本地复核）
- **依赖**：M2-00（家具节点带 `room` meta）；材质 `surf` 来自 M2-01 / 规格 `surf` 字段。
- **拥有文件**：`data/levels/villa_m2/audio_zones.json`、`scripts/world/villa_m2/audio_zones.gd`、`default_bus_layout.tres` 中新增的 `Room_*` 总线（只增不改已有总线）、`tests/villa_m2/verify_audio.gd/.tscn`、`docs/qa/m2-07/**`。`scripts/world/occlusion.gd`：只允许扩展 `collect()` 以收集 `M2Dressing` 下的网格。
- **不做**：不重做枪声/脚步音频素材本身（素材替换另立包）；不改 AI 听觉规则（M5）。

## 1. 区域数据
```json
{
  "version": 1,
  "presets": {
    "small_soft":  {"bus": "Room_SmallSoft",  "reverb": {"room_size": 0.25, "damping": 0.7, "wet": 0.12}},
    "small_tile":  {"bus": "Room_SmallTile",  "reverb": {"room_size": 0.3,  "damping": 0.2, "wet": 0.25}},
    "hall":        {"bus": "Room_Hall",       "reverb": {"room_size": 0.55, "damping": 0.45, "wet": 0.18}},
    "large_soft":  {"bus": "Room_LargeSoft",  "reverb": {"room_size": 0.6,  "damping": 0.6, "wet": 0.15}},
    "exterior":    {"bus": "Room_Exterior",   "reverb": {"room_size": 0.9,  "damping": 0.8, "wet": 0.05}}
  },
  "rooms": {"west.study": "small_soft", "upper.bath": "small_tile", "upper.master_bath": "small_tile",
            "west.hall": "hall", "upper.west_hall": "hall", "villa.living": "large_soft", "exterior.west": "exterior"}
}
```
所有房间（含 living/service/batch1）都要有条目；缺失 = 测试失败。

## 2. 运行时 `audio_zones.gd`
- 按房间 bounds 建 `Area3D`（高度 = 楼层高），`reverb_bus_enabled = true`、`reverb_bus_name = 预设总线`、`reverb_bus_amount = wet`。总线在启动时若不存在则用 `AudioServer.add_bus` + `AudioEffectReverb` 创建（便于 headless 测试，不强依赖 .tres）。
- 脚步/弹着：统一查询 `static func surface_at(space, from: Vector3) -> String`——向下射线命中体的 `surf` meta（M2-00 装配器和 builder 都写了 `surf`）；映射表 `surf → 音效组` 放 JSON。
- 门遮蔽：`static func occlusion_db(listener: Vector3, source: Vector3, def, doors) -> float`：用 LevelDefinition `room_path`，路径每经过一扇**关闭的门** −12 dB、开口 −3 dB、穿墙（无路径）−24 dB，上限 −36 dB。M5 听觉可复用。

## 3. 可见性遮蔽
`occlusion.gd` 目前按房间隐藏网格；扩展 `collect()`：`M2Dressing/<room>` 下所有 MeshInstance3D 归入其 `room` meta 对应房间。M2-05 的大墙体可加 `OccluderInstance3D`（盒形）——与 M2-05 协调（本包只负责家具的归组）。

## 4. 验收
| # | 方法 | 通过标准 |
| --- | --- | --- |
| 1 | `verify_audio.tscn` | 所有房间有区域；每个锚点位置 Area3D 命中正确房间；总线存在且带混响效果 |
| 2 | `surface_at` 抽样：每种地面材质 1 个点 | 返回值与规格 `surf` 一致 |
| 3 | `occlusion_db`：同房间 0、隔一扇关门 −12、开门 −3、无路径 −24 | 全部相等 |
| 4 | occlusion：`room_hidden_count` 在站于书房时 > 0 且包含 M2 家具网格 | 通过 |
| 5 | 🟩 本地听感：录 30 s 走过 4 种区域的音频 | 记录主观描述，不作为自动门槛 |
