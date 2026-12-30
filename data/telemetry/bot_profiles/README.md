# BotProfile 档案（Bot 学习 P2）

加载器：`scripts/ai/bot_profile.gd`；难度映射：`GameState.profile_for_difficulty()`。

- `baseline_v0.json` — 收口基线，每个值逐字等于收口时代码现值，永不被进化改写。
  默认 `GameState.bot_profile_id = baseline_v0`，行为与没有档案系统时逐字一致。
- 四档（难度映射）：`rookie`（标准）/ `veteran`（硬核）/ `elite`（噩梦）/
  `ace`（噩梦 + 小队战术档）。
- 进化体验档（2026-11-11 制作人拍板接入）：`evolved_g9i9`（难度「进化」，
  `DIFF_EVOLVED=3`）——本机 10 代完整进化的最优个体，**数值行逐字抄标准档**（训练条件
  就是 difficulty=0），差异只在 AI 行为参数，可与「标准」档一对一对照体验。仍 experimental。

## ⚠ 四档为实验性（experimental）

P2 进化验收**未通过**：独立种子、每图 4 局，精英档对新手档的交换比——
训练图需 ≥1.5、电视台留出图需 ≥1.3——四图全部未达线（商场 1.13、电视台 0.26，
别墅与北仓精英得分反而低于新手）。进化只跑完 2 代（单局实测 228–894 秒，
远超设计估值），样本不足以学出分离度。

2026-11-07 Turner 裁决：**按机制合入**（加载器、锦标赛/进化工具、四档档案落地），
难度分档标注为实验性；重验通过前不作正式难度依据。
全账原记于 `~/workspace/bot_learning_design/P2_EVOLUTION_REPORT.md`（远程沙箱路径，**本机不存在**）。
**规格补录见 `docs/BOT-LEARNING-P0-P2.md`**（2026-11-11 从仓内代码 / 工具 / 提交汇总，
按证据等级标注，不替代原文）。本机可查的一手材料：本文件、
`tools/telemetry/DEFENSE_PLAN_FORMAT.md`、`tools/telemetry/run_evolution.py` 的
适应度与协议注释，以及 2026-11-05~07 的 P0–P2 提交序列（`git log`）。
原文 `BOT_LEARNING_DESIGN.md` 仍缺失；9 个 unmapped 参数等原文专有内容不要凭推理重造。

2026-11-11 本机大样本重验（每图每档 20 局 / **共 160 局，全部完成**）确认四档分离度
仍不成立：elite 四图全不如 rookie、0/4 达线（留出图电视台交换比 0.612 < 1.3）。
`status: experimental` **保留**。电视台正式开局的 `wrong_nav_owner` 时序竞态已修
（`6a758735`），留出图本次可评估。详见 `docs/qa/BOT-LEARNING-20261111.md#p2-reverify-20261111`
与 `docs/qa/BOT-LEARNING-20261111.md#nav-owner-fix-20261111`。

2026-11-11 完整 10 代进化在本机跑完后出现**更优的仓外候选档案** `g9i9`
（160 局正式规模复验四图差值全为正、留出图交换比 1.664 达线，但商场 1.053 未达线，
另两图比值无定义），说明四档取自 gen0/gen1 过早、方法本身有效；**候选仍不满足四图全达线**。
**本目录四档未改动**；候选 `g9i9` 当日已按制作人拍板**另立新档接入**（`evolved_g9i9.json`，
不是替换四档的任何一个），原始文件仍留在 `_scratch/evolution-20261111/profiles/`。
详见 `docs/qa/BOT-LEARNING-20261111.md#p2-evolution-20261111`。
四档转正需要先补回规格原文的派生规则，不要凭推理填参数。
