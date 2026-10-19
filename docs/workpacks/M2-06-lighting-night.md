# [WP M2-06] 夜间灯光与阴影预算

- **目标**：夜袭别墅的光照方案：室外月光 + 天空、室内"有人住"的实用灯（开/关状态）、明确的阴影预算；画面可读，且光照等级可被 AI 感知查询。
- **环境**：🟦 做方案/数据/出图；🟩 本地 RTX 4060 复核阴影与帧时间（交给 M2-09 一起测）。
- **依赖**：可先在 M1 灰盒上做；房间包提供 `light_socket` 后再绑定。
- **拥有文件**：`data/levels/villa_m2/lighting.json`（新）、`scripts/world/villa_m2/lighting_rig.gd`（新）、`scripts/world/villa_light_policy.gd`（修改）、`tests/villa_m2/verify_lighting.gd/.tscn`、`docs/qa/m2-06/**`。M1 规格里的 `lighting` 行：本包可在 `lighting.json` 里覆盖同 id 的数值，不改 M1 规格文件。
- **只读**：`scripts/world/light_budget.gd`（运行时按视点开关灯）、`villa_light_policy.gd::apply_quality(environment, lights, low)`。

## 1. 数据 `data/levels/villa_m2/lighting.json`
```json
{
  "version": 1,
  "environment": {
    "preset": "night_clear",
    "sky_top": [0.02, 0.03, 0.06], "sky_horizon": [0.06, 0.07, 0.10],
    "ambient_energy": 0.08, "tonemap": "filmic", "exposure": 1.0,
    "fog": {"enabled": true, "density": 0.004, "color": [0.05, 0.06, 0.09]},
    "moon": {"rotation_degrees": [-38, 145, 0], "color": [0.62, 0.70, 0.95], "energy": 0.18, "shadow": true}
  },
  "states": {"default": "lived_in"},
  "lights": [
    {"id": "m2.study.desk_lamp", "socket": "m2.study.desk_lamp", "type": "omni", "color": [1.0, 0.82, 0.6],
     "energy": 1.2, "range": 3.5, "shadow": false, "states": {"lived_in": true, "dark": false}, "group": "practical"},
    {"id": "M1Fill_west_hall", "override": true, "energy": 0.0, "states": {"lived_in": false}}
  ],
  "shadow_budget": {"max_shadowed_omni_visible": 4, "max_shadowed_spot_visible": 2, "atlas_size": 4096}
}
```
- 每个房间至少：1 盏可开关的主灯 + 0–2 盏实用灯（台灯/落地灯）。**至少 3 个房间默认全黑**（储藏室、次卧、主卧浴室），制造夜视/手电需求（M5）。
- M1 的 `M1Fill_*` 补光在 M2 默认关闭（override energy 0），只在 `debug_fill` 状态开启。

## 2. 运行时 `lighting_rig.gd`
- `static func apply(sample, state := "lived_in") -> Dictionary`：建 WorldEnvironment（替换出图脚本里的临时环境）、DirectionalLight3D 月光、按 socket 找节点（M2-00 装配器给节点打了 `light_socket` meta）挂 OmniLight3D/SpotLight3D；返回 `{lights, shadowed, missing_sockets}`。
- 光源全部加入 `sample.lights`，交给 `light_budget.gd` 管运行时开关；阴影按 `shadow_budget` 由 `villa_light_policy.gd` 选择最近 N 盏开启。
- **感知接口**：`static func light_level(world: World3D, at: Vector3) -> float`：对每个范围内的光源算 `energy * attenuation(dist)`（不做遮挡也行，但需在文档里写明），并加环境/月光项。M5 的 AI 视觉证据用它；本包只提供并测试。

## 3. 验收
| # | 方法 | 通过标准 |
| --- | --- | --- |
| 1 | `verify_lighting.tscn`（headless） | 所有 socket 绑定成功（missing=0）；每房间灯数符合方案；可见阴影灯 ≤ 预算；`light_level` 在亮/暗房间锚点上单调（亮房 > 暗房 ≥ 月光地板） |
| 2 | 出图（M2-08）`lived_in` 与 `dark` 两种状态 × 16 机位 | 黑房间确实黑但轮廓可辨（不是纯 0）；无爆白；室外能看出月光方向 |
| 3 | `verify_villa_full.tscn` | 704/0 |
| 4 | 🟩 本地 Forward+ 同机位出图 + 帧时间（交 M2-09） | 记录：阴影灯数、GPU 帧时间 |

## 风险
- 沙箱 gl_compatibility 下 omni 灯极慢、阴影效果和 Forward+ 不同 → 沙箱图只看布光，不判观感；最终观感以本地 Forward+ 为准。
