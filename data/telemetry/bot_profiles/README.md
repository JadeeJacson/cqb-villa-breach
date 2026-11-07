# BotProfile 档案（Bot 学习 P2）

加载器：`scripts/ai/bot_profile.gd`；难度映射：`GameState.profile_for_difficulty()`。

- `baseline_v0.json` — 收口基线，每个值逐字等于收口时代码现值，永不被进化改写。
  默认 `GameState.bot_profile_id = baseline_v0`，行为与没有档案系统时逐字一致。
- 四档（难度映射）：`rookie`（标准）/ `veteran`（硬核）/ `elite`（噩梦）/
  `ace`（噩梦 + 小队战术档）。

## ⚠ 四档为实验性（experimental）

P2 进化验收**未通过**：独立种子、每图 4 局，精英档对新手档的交换比——
训练图需 ≥1.5、电视台留出图需 ≥1.3——四图全部未达线（商场 1.13、电视台 0.26，
别墅与北仓精英得分反而低于新手）。进化只跑完 2 代（单局实测 228–894 秒，
远超设计估值），样本不足以学出分离度。

2026-11-07 Turner 裁决：**按机制合入**（加载器、锦标赛/进化工具、四档档案落地），
难度分档标注为实验性；重验通过前不作正式难度依据。
全账见 `~/workspace/bot_learning_design/P2_EVOLUTION_REPORT.md`。
