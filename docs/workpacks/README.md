# 工作包总索引（并行 agent 入口）

> 写给并行制作的 agent（Notion AI 沙箱 agent、运行在本地电脑上的 agent）。
> 先读本页，再读 [ENV.md](ENV.md)（环境/命令/坑），再读你认领的工作包。
> 总规划原文：[DEVELOPMENT-PLAN-2026-10-14](../DEVELOPMENT-PLAN-2026-10-14.md)。本目录只把它拆成可执行的工作包，不改变优先级。

## 0. 当前基线（2026-10-16）

| 项 | 值 |
| --- | --- |
| 引擎 | Godot **4.7.2 stable**（官方构建，禁止换版本） |
| M1 结构基线分支 | `feat/villa-m1-full-structure-20261016`（Draft PR #17，**尚未合并 main**） |
| M1 验收 | `tests/villa_m1/verify_villa_full.tscn` 704 checks / 0 failed |
| 整图唯一数据源 | `tools/villa_m1/build_full_villa_spec.py` → `data/levels/villa_full_m1.json` |
| 整图运行时 | `scripts/world/villa_full_builder.gd`（`create(parent)` / `bake(root)`） |
| 预览入口 | `scenes/dev/villa_full_m1.tscn`；出图 `tests/villa_m1/shot_villa_full.tscn` |

**在 PR #17 合并前：所有工作包分支都从 `feat/villa-m1-full-structure-20261016` 开，PR 的 base 也选它。** 合并进 main 后，由集成者通知改 base 为 `main`。

## 1. 工作流（每个 agent 都一样）

1. **认领**：在 GitHub 开一个 Draft PR，标题 `[WP M2-03] 2F 卧室区家具`。先推一个只改 `docs/qa/<wp>/README.md`（写"已认领、计划、预计文件"）的提交即可。开 PR 前先搜 `[WP M2-03]` 是否已有人认领；已有就换包或在该 PR 评论协作。
2. **分支名**：`wp/<编号小写>-<短名>-<yyyymmdd>`，例 `wp/m2-03-upper-bedrooms-20261017`。
3. **只改自己的文件**：见每个工作包的「拥有文件」和下方 §4 所有权表。需要改别人的文件 → 在 PR 描述写"接口请求"，不要直接改。
4. **频繁推送**：沙箱约每小时重置；至少每 30–45 分钟推一次阶段成果（哪怕未通过，也推失败日志到 `docs/qa/<wp>/logs/`）。
5. **验收**：跑工作包写明的命令，结果写进 `docs/qa/<wp>/README.md`：命令、退出码、checks/failed、截图清单、已知问题。失败现场保留，不删失败样本凑绿灯。
6. **收尾**：PR 描述更新为最终结果；不要自行合并，不 force-push，不改写他人提交。

## 2. 全局硬规则

- **ID 冻结**：`villa_full_m1.json` 及 living/service/batch1 规格中的 room / portal / door / anchor / route id 不得改名或删除。新增 id 用前缀 `m2.<room>.<name>`。
- **坐标**：米制；Y 向上；**北 = −Z**；房间 `bounds = [x_min, x_max, z_min, z_max]`；楼层 `1f` 地面 y=0，`2f` 地面 y≈3.4（以规格为准）。
- **碰撞层**：静态世界碰撞 `collision_layer = 1, mask = 0`；导航烘焙只读 layer 1（`geometry_collision_mask = 1`）。家具若要挡人/挡 AI，就放 layer 1；纯装饰不加碰撞。
- **材质名**：统一 `VL_*`（见 [M2-01](M2-01-material-library.md)）。glTF 内材质名必须是库里的名字，运行时由材质库替换。
- **回归门槛**：任何改动世界几何/碰撞的包，合并前必须 `verify_villa_full.tscn` 仍 **0 failed**（家具装配后同样要过，见 M2-00 的 `M2_DRESS=1`）。
- **诚实标注**：沙箱是无 GPU 的 llvmpipe 软件渲染，只能证明"画面结构正确"，不能证明性能/最终观感；性能只认本地 RTX 4060 实测。
- **授权**：只用自制或 CC0（ambientCG、Poly Haven 等）资源；来源写入 `data/art/villa_texture_sources.json` 或资产 manifest。来源不明的不进仓库。
- **二进制**：单个文件 > 10 MB 先在 PR 里说明，不要擅自引入 Git LFS。

## 3. 工作包与依赖

图例：🟦 沙箱可做 · 🟩 需要本地（GPU/Windows/Blender GUI/键鼠） · ⬜ 只写了大纲，开工前需细化

| 编号 | 名称 | 依赖 | 环境 | 文档 |
| --- | --- | --- | --- | --- |
| M2-00 | 房间装配契约与装配器（家具/锚点/净空） | M1 | 🟦 | [M2-00](M2-00-room-dressing-contract.md) |
| M2-01 | 材质库（PBR、贴图来源、triplanar 策略） | M1 | 🟦 | [M2-01](M2-01-material-library.md) |
| — | 装配批次通用流程（02/03/04 必读） | — | — | [通用](M2-DRESS-COMMON.md) |
| M2-02 | 1F 西翼 + 室外三区家具/道具 | 00, 01 | 🟦（Blender 可选） | [M2-02](M2-02-dress-1f-west-exterior.md) |
| M2-03 | 2F 卧室区（次卧/浴室/主卧/衣帽间/主卧浴室） | 00, 01 | 🟦 | [M2-03](M2-03-dress-2f-bedrooms.md) |
| M2-04 | 2F 起居室/露台/西走廊 | 00, 01 | 🟦 | [M2-04](M2-04-dress-2f-lounge-terrace.md) |
| M2-05 | 外立面、窗、屋顶与接缝 | M1 | 🟦 | [M2-05](M2-05-facade-windows-roof.md) |
| M2-06 | 夜间灯光与阴影预算 | 00（可先在灰盒上做） | 🟦 + 🟩 复核 | [M2-06](M2-06-lighting-night.md) |
| M2-07 | 声音区域、脚步材质与遮蔽 | 00 | 🟦 | [M2-07](M2-07-audio-occlusion.md) |
| M2-08 | 出图看板与前后对比 | M1（已有脚本） | 🟦 | [M2-08](M2-08-shots-board.md) |
| M2-09 | 性能预算实测（RTX 4060） | 02–07 至少各一批 | 🟩 | [M2-09](M2-09-perf-budget.md) |
| M3 | 人物与动作 | 见文档 | 🟩/🟦 | [M3](M3-characters.md) ⬜ |
| M4 | 枪械精品样板 | 见文档 | 🟩/🟦 | [M4](M4-weapon.md) ⬜ |
| M5 | 战术表现整合（夜视/投掷/搭档/敌人动作） | M2, M3, M4 | 🟩/🟦 | [M5](M5-tactics.md) ⬜ |
| M6 | 完整游戏流程收口 | M2 起可并行搭骨架 | 🟦 | [M6](M6-game-flow.md) ⬜ |
| M7 | Windows 试玩发布与模块复用 | 全部 | 🟩 | [M7](M7-release.md) ⬜ |

推荐开工顺序：**M2-00、M2-01、M2-05、M2-08 先并行** → 00/01 合入后 M2-02/03/04 并行 → M2-06/07 → M2-09。M6 骨架、M3/M4 实验室可随时并行（不碰地图文件）。

## 4. 文件所有权（防冲突）

| 文件/目录 | 拥有者 | 其他包如何使用 |
| --- | --- | --- |
| `tools/villa_m1/build_full_villa_spec.py`、`data/levels/villa_full_m1.json` | M2-05 | 只读；要加结构 → 接口请求 |
| `scripts/world/villa_full_builder.gd` | M2-00（只加一个装配钩子）、M2-01（只换材质获取） | 只读 |
| `scripts/world/villa_m2/room_dresser.gd`、`data/levels/villa_m2/schema/*` | M2-00 | 只读 |
| `scripts/world/villa_m2/material_library.gd`、`data/art/villa_m2_materials.json`、`assets/environment/villa_m2/materials/**` | M2-01 | 只读；缺材质 → 接口请求 |
| `data/levels/villa_m2/dressing/<room>.json`、`assets/environment/villa_m2/<room>/**` | 按房间：M2-02/03/04 | 只读 |
| `data/levels/villa_m2/lighting.json`、`scripts/world/villa_light_policy.gd` | M2-06 | 房间包只放灯具模型 + `light_socket` |
| `data/levels/villa_m2/audio_zones.json`、`scripts/world/villa_m2/audio_zones.gd` | M2-07 | 只读 |
| `tests/villa_m2/shots*.gd`、`docs/qa/villa-m2/shots/**` | M2-08 | 任何包可调用出图脚本 |
| `tests/villa_m1/verify_villa_full.gd` | M2-00（加 `M2_DRESS` 开关） | 只读 |
| `docs/workpacks/README.md` 状态 | 集成者（制作人/主 agent） | 在自己的 PR 描述里报状态 |

## 5. 房间清单（M2 需要处理的）

已带家具、M2 只做灯光/声音/复核：`villa.entry` 玄关、`villa.living` 客厅、`villa.dining` 餐厅、`villa.gallery` 廊道、`villa.lower`/`villa.upper` 楼梯、`villa.upper_gallery` 上层廊道、服务区 `kitchen`/`service_hall`/`utility`/`garage`、`upper.north_bedroom` 北卧室（batch1）。

M1 灰盒、M2 需要装配：

| 房间 id | 名称 | 楼层 | 包 | M1 锚点（角色） |
| --- | --- | --- | --- | --- |
| west.hall | 西翼走廊 | 1f | M2-02 | m1.west_hall（patrol） |
| west.study | 书房 | 1f | M2-02 | m1.study（observation） |
| west.storage | 储藏室 | 1f | M2-02 | m1.storage（observation） |
| exterior.courtyard | 内院廊下 | 1f | M2-02 | m1.courtyard（cover） |
| exterior.west | 西院 | 1f | M2-02 | m1.west_yard（entry） |
| exterior.rear_west | 后院西段 | 1f | M2-02 | m1.rear_west（patrol） |
| upper.bedroom_b | 次卧 | 2f | M2-03 | m1.bedroom_b（observation） |
| upper.bath | 公共浴室 | 2f | M2-03 | m1.bath（observation） |
| upper.master | 主卧 | 2f | M2-03 | m1.master（**objective**） |
| upper.closet | 主卧衣帽间 | 2f | M2-03 | m1.closet（hold） |
| upper.master_bath | 主卧浴室 | 2f | M2-03 | m1.master_bath（hold） |
| upper.west_hall | 二层西走廊 | 2f | M2-04 | m1.upper_hall（patrol） |
| upper.lounge | 二层起居室 | 2f | M2-04 | m1.lounge（observation） |
| upper.terrace | 南露台 | 2f | M2-04 | m1.terrace（observation） |

精确 bounds/门洞坐标一律从 `data/levels/villa_full_m1.json` 读取，不要抄文档里的数字。平面图：`python3 tools/villa_m1/render_plan.py`。
