# 精品化唯一验收台账（2026-11-26 立）

> 本账是精品化计划（P0–P4）的唯一验收真相源。所有「实机 / 真人 / 硬件」验收点在此列账，
> 未做一律 `not_assessed`，不以 headless 绿、历史数字或局部通过冒充。
> 纪律沿用 `AGENTS.md` 与 `docs/ENGINEERING-STANDARDS.md`：已验收基线不整体重跑，只验新增影响面；
> 本轮无新实测不借旧数字；失败 / 重跑全部次数保留。
>
> **执行边界**：AI 可自动化代码 / 资产接入 / 程序化增强 / 结构测试 / 截图审图 / 性能采样，交付「证据包」；
> 真人盲测、实机手感 / 听感 / 灯光终值 / 定价上架由制作人裁决。每个阶段推到「结构绿 + 证据包」停在人工裁决点。

## 0. 基线冻结（P0）

| 项 | 值 |
|---|---|
| 仓库 | `cqb-villa-breach` |
| 分支 | `main` |
| 基线 HEAD | `de7afce7`（docs(release): 记录 Windows 导出与隔离启动冒烟证据） |
| 工作树 | 干净（立账时 `git status` 0 行） |
| 引擎 | Godot 4.7.2-stable（固定，禁换） |
| 目标硬件 | Windows RTX 4060 笔记本，1080p 稳 60FPS 为**目标**非现有成绩 |
| 基线回归 | 默认六件套 + 恐怖三套件 **444 项全绿 / 0 引擎错误**（2026-11-26 本机实测，见 §1） |

## 1. 结构基线（2026-11-26 本机实测，全绿）

| 套件 | 最低门槛 | 本轮实测 | 引擎错误 | 状态 |
|---|---|---|---|---|
| compile | 147 | 153/0 | 0 | 绿 |
| ui | 37 | 37/0 | 0 | 绿 |
| foundation | 116 | 116/0 | 0 | 绿 |
| mission_launch | 57 | 57/0 | 0 | 绿 |
| classroom_smoke | 11 | 11/0 | 0 | 绿 |
| tv_station_smoke | 11 | 11/0 | 0 | 绿 |
| horror_smoke | 39 | 51/0 | 0 | 绿 |
| stalker_smoke | 25 | 25/0 | 0 | 绿 |
| finale_smoke | 23 | 23/0 | 0 | 绿 |

> 合计 **444 项断言全过**，退出码 0，九套件 0 引擎错误（warnings 为环境性 VSync/软渲染提示，非错误）。
> horror_smoke 实际 51 项（M5 结账记 50，本轮 +1，以实测为准）。
> 日志：`F:\Dev\Projects\game-lab\_scratch\regress\boutique-baseline-20261126`（import 22.72s / 0 错误）。

> 回归命令：`python tests/run_regression.py --godot <4.7.2 console> --output F:\Dev\Projects\game-lab\_scratch\regress\boutique-baseline-20261126 --suites compile ui foundation mission_launch classroom_smoke tv_station_smoke horror_smoke stalker_smoke finale_smoke`
> 四重守门：退出码 + 唯一完成标记 + 最低检查数 + 引擎错误数；退出码 0 ≠ 通过。

## 2. 实机验收点（人工裁决，AI 备证据包）

### 验收点 A · par 分数线实机校准

| 图 | 现状 | 证据来源 | 状态 |
|---|---|---|---|
| 电视台（id5） | par 为导航巡回实测 709.8m × villa 口径 0.394/0.533/0.695 折算的**估算值**，未实机校准 | `tv_station.mission.json` note | `not_assessed` |
| 教学楼（id4） | par 由 `diag_route` 实测走路 546.6m 折算，未实机校准 | `classroom.mission.json` / FEATURE-MAP | `not_assessed` |
| 别墅 / 北仓 / 旅馆 / 商场 | 历史 par 口径，精品化重校时逐图复核 | 各 mission.json | `not_assessed`（精品化轮） |

- AI 可推进：备实机校准脚本、走路距离采样、帧时记录。
- 人工裁决：真人实玩定 par 终值。

### 验收点 B · 画质预设帧率与观感

| 项 | 现状 | 状态 |
|---|---|---|
| 六档预设 + 33 项在 4060 的真实帧率收益与观感差 | headless 只证「值落到引擎哪一位」，证不了画面；九图跨图套件 246 项已证设置落地 | `not_assessed` |
| freight 爆破脚本采样（2026-11-25） | 1280×720 / Vulkan / 1325 帧，平均 128.82 FPS、p99 44.34ms、最坏 149.28ms；含脚本驱动非持续实战 | 部分采样，长时稳定性 `not_assessed` |
| 1080p 原生稳 60FPS | 待测目标 | `not_assessed` |

- AI 可推进：压力样本采样脚本（交火 / 投掷 / 布娃娃 / 灯光 / 跨层）、帧时曲线、截图审图。
- 人工裁决：观感差与预设档位终值。

### 验收点 D · 零号频道实机

| 项 | 现状 | 状态 |
|---|---|---|
| 真人从序章玩通任一结局 | 云端期以捕获图代凭证 | `not_assessed` |
| 首通时长实测（估算 ≈105min，目标 90–120min） | M3 估算账 | `not_assessed` |
| 主播脸部滚动 / 消散撕裂实机观感 | 沙箱仅静帧摆拍口径验过 | `not_assessed` |
| blackout 态 LED 大屏摆件自发光 | M4 审图发现，主线摆件材质是否立项治理 | `not_assessed`（P2 emissive 资产顺带结清） |
| 出生持主线步枪视图 | 逻辑断言已钉无枪开局；视图口径属主线 FPS 资产 | `not_assessed`（P2 裁剪 spike 处理） |
| 英雄屏真第二相机 | 现为意图卡；P2 复用 cctv_feed SubViewport | 待 P2 实施后实机 |
| 节目单卡 / 装备卡观感、滚轮切枪手感、字幕描边浓度 | M5 截图过一轮视觉 | `not_assessed`（最终定标实机） |
| 三态灯光终值 | 云端只定结构不定亮度终值 | `not_assessed` |

- AI 可推进：截图 / 帧时曲线 / 时长统计 / 商店物料草稿。
- 人工裁决：真人玩通、首通时长、脸部观感、灯光终值、定价上架。

### 其他校准项

| 项 | 现状 | 状态 |
|---|---|---|
| 语音定档（音量 / 台词密度） | 27 组 155 条已接，-23 LUFS 配平，未实机校准 | `not_assessed` |
| 限幅听感（P4 遗留） | 未实机 | `not_assessed` |
| 4060 长时稳定性 | 最坏帧 149ms 已暗示重烘超标风险 | `not_assessed` |
| 5 名陌生玩家盲测（启动→教学→任务→复盘） | 无 | `not_assessed` |

## 3. 存量修复确认（非新工作）

| 项 | 结论 | 证据 |
|---|---|---|
| spec 图非清剿玩法回落清剿缺陷 | **已于 2026-11-04 修复**（包一）：`scenarios.gd` `lookup` 对非清剿玩法先查手写行→`_spec_op_cfg` 读 mission.json operations→`_spec_row` 派生行，最后才回落清剿。电视台 operations 四玩法（op 0–3）齐全，教学楼同机制。本轮基线回归 tv_station_smoke / classroom_smoke 复验。 | `scenarios.gd:412-422,457-504`；`tv_station.mission.json:258-288` |

> 此项不列为待修缺陷；README「当前边界」中「菜单非清剿回落清剿」表述为旧时态，以代码现状为准。

### 存量测试缺陷（独立列账，不混入增强验收）

| 项 | 根因 | 证据 | 状态 |
|---|---|---|---|
| `tests/character_locomotion/preview.gd:86` 斜走脚宽断言 `left.x-right.x>.10` | **断言过严**：要求所有相位双脚 x 间距恒 >0.10m，但斜走步态脚前后交错时瞬时 x 间距自然过零（实测 walk_forward_left 相位 0.5/0.65 为 -0.023/-0.033m，属正常生物力学）。原代码（未增强）同一行同样红，**非 P1 增强引入**。权威脚部质量测试 `directional_foot_quality`（真实脚代理 3D 间距 + 滑动量）原代码与增强后均 64/0 全绿，证明步态本身正确。 | `_scratch/regress/gait-smoke-orig.log`（原代码红）/ `gait-footquality-orig.log` 与 `gait-footquality-enhanced.log`（均 64/0） | 待制作人裁决：改断言为「3D 脚代理间距」或「站姿相位脚宽」（建议复用 directional_foot_quality 判据），不擅自改角色测试契约 |

> preview 冒烟不在默认回归 SPECS（独立预览工具），其红不阻塞默认门禁；列账待裁决。

### legacy 换弹下沉路径调查（P1，2026-11-26）

| 项 | 结论 |
|---|---|
| 位置 | `weapon.gd` `start_reload` L629 播 `reload_click`；`update` L688-690 进度 45% 播 `reload_slide`；L709-717 整枪下沉 `(0.01,-0.018,0.02)` + 俯角 -0.16 |
| 触发条件 | 仅回退兜底：`USE_FPS_PIPELINE=false`（现 true）/ 导演视图装配失败 / `CQB_M870_FPS=0` 逃生口 / 测试直调。**正常主线游玩 12 枪全托管**（FpsDirector L219-239 连手枪/匕首/短管/发射器都建视图接管），legacy 不触发 |
| 与 11-03 文档差异 | 精品化评估（11-03）担忧的「断层」在 D2 精选武器推广（10-25 转生产默认）后已大幅缓解；托管期 `_begin_view_reload` 置 `_reload_timer=1e6` 压住 legacy 第二音效、`_enter` 隐藏旧枪 |
| 处置 | **P1 不删除兜底**（删除会让装配失败时换弹无表现，违反回退安全）。手枪 P17 是零号频道主角武器——「通用/手枪换弹呈现升级（加重量/过冲，与主管线质感对齐）」挂 **P2** 统一做并实机定标 |
| 状态 | 调查结清；呈现升级待 P2 + 实机裁决 |

### 重烘 spike 实测（P1，2026-11-26，B 架构前提）

| 项 | 实测 |
|---|---|
| 环境 | 真实渲染 forward_plus，本机独显（非 headless）；freight 双房间切片（2 面板墙） |
| 破墙→重烘完成 | 4 帧 |
| 破窗口口（121 帧）帧时 | max **37.03ms** / p99 7.18ms / p50 6.04ms |
| 基线帧时 | p50 6.04ms / max 15.53ms |
| >50ms 尖峰 | **0 个** |
| 结论 | **<50ms 达标**（target_under_50ms=true）。异步烘焙（`bake_navigation_mesh(true)` 后台线程）机制有效，主线程尖峰可控。**B 模式最大架构风险解除** |
| 边界 | 这是 freight 小切片；主线别墅/旅馆导航更复杂，B 实施时须在目标图复测。探针留存 `_scratch/regress/rebake_spike.gd` 供复测 |
| 日志 | `_scratch/regress/rebake-spike-real.log` |

### P1 进度（2026-11-26）

| 件 | 状态 | 提交 |
|---|---|---|
| NPC 步态程序化增强（重量转移/过冲/迟滞） | 完成，compile153 + 脚部质量64 全绿 | `66c6ed50` |
| legacy 换弹路径调查 | 结清（正常游玩全托管，兜底不删，呈现升级挂 P2） | 台账 |
| 主菜单聚焦（WIP 移出首屏，实验室可玩） | 完成，compile/ui/foundation/mission_launch/两图冒烟全绿 + 菜单探针 | `ae8786b0` |
| 重烘 spike | 完成，<50ms 达标 | 台账 |
| 盲测脚手架 | 待做 | — |
| 步态观感实机裁决 | 待制作人 | — |

### P2 进度（2026-11-26）

| 件 | 状态 | 提交/证据 |
|---|---|---|
| N–Q 资产同步（N/O/P 三包演播真模型+PBR） | 完成，vendor 5→8 包 | `860b9c19`；import 0 错误 / vendor smoke kinds=75 / 演播探针 12/12 |
| 摆件真模型样板（server_rack→broadcast_rack 10 件） | 完成，导航不破坏 | `74e09b1e`；tv_station_smoke 11/0 |
| 独立包裁剪 spike | 结清：兜底可行 | channel_zero.tscn 独立启动 0 错误（level ready/36 门牌/11 屏/4 监控/2 枪/11 纸）；**同包独立入口发售可行**，物理裁包需 lab 加载解耦列可选增强 |
| 英雄屏真第二相机 | 完成（观感待实机） | `94299e5d`；HorrorHeroFeed 复用 cctv 三闸（256p/阴影0/cull），幻影=主播造型副本专用层；compile153/horror51/stalker25/finale23 全 0 错误 + 真实渲染独立启动 0 错误 |
| 主播真模型 | **现状修正：M2.5 已升级** | 非盒体——HumanoidRig 关节人形+西装分层材质+静电脸+比例微错（1.9m），11-03 文档「盒体」是旧时态；剩脸部滚动/消散撕裂实机观感（D 点） |

**P2 剩余工作（需实机迭代/制作人裁决，AI 可备料）**：

| 件 | 性质 | 阻塞 |
|---|---|---|
| 摆件逐件真模型装配 | 精细美术：吊灯/门挂/桌面类安装语义与尺寸需逐件核对（不能批量换 kind，原摆件 mount=ceiling/door 与 N–Q 落地模型语义不同） | 实机审图迭代 |
| 建筑面 PBR 材质 | 素材库无现成墙/地/顶贴图，需程序化 PBR 或外部贴图；site_level_builder.materials 注入点已预留 | 贴图来源 + 实机 |
| 主播模型实机观感 | M2.5 已升级人形（见上），剩脸部滚动/消散撕裂定标 | 实机 D 点 |
| 英雄屏第二相机观感 | 代码已接（见上），幻影/画面观感与性能定标 | 实机 D 点 |
| 三态灯光 4060 定标 | 灯光终值 | 实机 D 点 |
| 手枪/通用换弹呈现升级 | legacy 兜底路径加重量/过冲（P1 调查挂来） | 实机手感 |
| 实机 D 点 + 商店物料 | 真人玩通/首通时长/定价上架 | 制作人 |

## 4. 阶段验收门（P1–P4）

| 阶段 | 结构门（AI） | 人工裁决门 |
|---|---|---|
| P1 地基 | 步态 / 换弹结构套件绿 + 截图审图；重烘 spike 帧时数据 + 架构结论；主菜单 compile/ui 绿 | 制作人一轮步态观感 |
| P2 零号频道 | vendor 契约绿（site_tv_vendor_smoke + 29 锚点）+ 材质 / 主播 / 英雄屏结构绿 + 截图审图 + 独立入口可启动 | 灯光终值 / 脸部观感 / 首通时长 / 上架 |
| P3 计划-突袭 | 同图 5 局 ≥3 入口方案、六成局非门入口 / 破墙、规划中位 <90s、重烘 <50ms | 重烘手感 + 盲测 5 人 ≥4 独立完成 |
| P4 发布 | 4060 压力样本 + 崩溃上报 / 版本 / 补丁流程 | 完整盲测 + 发布放行 |

## 5. 封存项

| 项 | 理由 | 状态 |
|---|---|---|
| D 每日突袭 Roguelite | 与「做深不加图」既定方向相反；守方 AI 在未见布局零证据，程序化拆自己的台；难度最高 | 封存，不排期 |
| Bot 学习四档（rookie/veteran/elite/ace）转正 | P2 进化验收 0/4 达线，维持 experimental；默认 baseline_v0 逐字不动 | 实验性，不作正式难度依据 |

## 6. 变更日志

- 2026-11-26：立账。基线 HEAD `de7afce7`，工作树干净。基线回归九套件 **444 项全绿 / 0 引擎错误**（§1 已回填）。存量修复确认 §3（spec 玩法回落 2026-11-04 已修，本轮 tv_station/classroom 冒烟复验绿）。P0 完成判据达成。