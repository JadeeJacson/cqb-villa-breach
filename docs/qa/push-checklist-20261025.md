# 本地未推送提交清单（推送前请制作人确认）

2026-10-25 整理。`origin/main` 基线 `bf1bebd2`（PR #88），本地 main 领先
**26 笔**，全部普通增量提交、可逐笔 revert。推送建议：确认后普通快进推送
`main`（不做 force、不合成分支）。按责任线分组：

## A. 2026-10-24 本机基线（7 笔，制作人当时已口头认可口径）

| 提交 | 内容 |
| --- | --- |
| `be8ef561` | run_regression CRLF 归一化 |
| `d2f5e2eb` | 388 个 .uid/.import 入库 + 口径 |
| `09247358` | Python 显式 UTF-8 全树（182 文件） |
| `330c9688` | AGENTS.md 统一本机口径 |
| `212fe6e5` | 启动器补 engines 相对兜底 |
| `369ea016` | 文档瘦身（92→33 个 md；⚠️ 曾误删 gates.json 活夹具，`eb6de38b` 已修复） |
| `b886c7d5` | 门禁减重：默认快速四件套 |

## B. 并行线（启动器，2 笔）

| 提交 | 内容 |
| --- | --- |
| `86f596bc` | 删除 18 个单实验室启动器，保留 2 个 |
| `2b00cd50` | 全部 bat 统一 CRLF + ASCII |

## C. 2026-10-24/25 性能与诊断线（6 笔）

| 提交 | 内容 | 验证 |
| --- | --- | --- |
| `9c27d1e7` | 诊断口：--perf / physics_probe / --seed | opt-in 零行为 |
| `c2275a6d` | 引擎遮挡剔除默认开（+错峰，已被下一笔回滚） | A/B 实测 |
| `7049a0cd` | 错峰回滚 + 门禁混沌敏感性结论 | verify 820/0 |
| `5d4fae69` | 诊断口补全：--mission/--variant/--no-cull | A/B 用 |
| `eb6de38b` | 恢复 gates.json 活夹具 | fps_reload×2 各 4172/0 |
| `a6fb938c` | **影子预算**：真实别墅 100ms→14.3ms | 全量 36 套件 0 失败 |

## D. 2026-10-25 G1/枪械线（6 笔）

## E. 2026-10-25 后续增量（4 笔，10-25 晚）

| 提交 | 内容 | 验证 |
| --- | --- | --- |
| `d477a098` | D2：m490 折转双管呈现机 | m490_break 13/0 |
| `77ab7aca` | 测试隔离修复：Windows 补 APPDATA | verify 821/0（隔离实证） |
| `5dec6870` | D3：每枪配件与保存（per-gun 模型/存档/UI） | d3_attachments 10/0 |
| `b72813a8` | D3：战术手电侧挂（per-gun，光束跟枪走） | d3_attachments 16/0 |
| `6fb637a1` | D2：ir40 转轮推进呈现 | ir40_drum 8/0 |
| `486c8c9c` | E 线：护送人质实操教程 | escort_tutorial 9/0 |
| `f50b5cf4` | E 线：驻守局实操课 | hold_tutorial 8/0 |
| `45096129` | E 线：拆弹局实操课（真实读条链） | defuse_tutorial 10/0 |

| 提交 | 内容 | 验证 |
| --- | --- | --- |
| `98e2c242` | blood_baseline 对齐冻结设计时刻 | blood_baseline 4/0 |
| `22057621` | D2：M870 泵动管线转生产默认 | verify 821/0 + m870 双套件 |
| `4c00fa0f` | G1 证据：Windows 构建 + 4060 实测 1080p ≈90 FPS | docs/qa/g1-windows-20261025 |
| `d477a098` | D2：m490 折转双管呈现机 | m490_break 13/0 |
| `77ab7aca` | 测试隔离修复：Windows 补 APPDATA | verify 821/0（隔离目录实证） |
| `5dec6870` | D3：每枪配件与保存（per-gun 模型/存档/UI） | d3_attachments 10/0 |

## 待制作人裁决的两项（影响是否追加回退提交）

1. **影子预算默认值**：观感可接受 → 维持默认开；不可接受 → `--no-shadow-budget`
   的逻辑翻转为默认关（帧率回 ~10 FPS 的代价需知悉）。
2. **M870 推广维持**：手感过关 → 维持生产默认；不过关 → `CQB_M870_FPS=0`
   翻转为默认（一行回退）。

## 当前门禁基线（2026-10-25 晚更新）

全量回归 36 套件 0 失败；E 线三课新套件 escort 9/hold 8/defuse 10 全绿（`_scratch/regress/goal-all-final`）；此后每刀各有
专项门禁记录；verify 821/0（含 M870 推广正向断言）；构建产物 1080p 全屏
实测 ≈90 FPS（`docs/qa/g1-windows-20261025/README.md`）。
