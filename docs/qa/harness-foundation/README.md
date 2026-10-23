# P16 — 恢复真实工程、综合回归夹具与当前原生 FPS 契约

## 范围与恢复

源码修复提交 `ba438360d3ccfb7d5cc5a1e5a424e4d09405501d`，父版本 `02a053f6f3f7c2f084157ceb0ffce44f14fcec04`。仍只 Draft PR #56，不强推、不合并。

通过 GitHub MCP 返回的逐文件签名下载 URL 恢复运行依赖闭包：1029 文件、63,251,021 B，每个源文件核对 Git blob SHA-1，另记 SHA-256。不是完整 git clone，不是全仓所有历史实验资产；没有伪造 `.git` 历史，没有提取/复用 MCP 凭据。URL 元信息不入仓；`restore-manifest.json` 只含路径、大小、哈希及校验标志。终端 git 授权不再阻断本轮测试，不需要用户重新授权。

官方 Godot `4.7.2.stable.official.ed1daf0bf`，真实 glTF 人物/武器、字体、场景、生产脚本。所有运行日志和用户目录位于工程外。生产 `scripts/scenes/assets/data/fonts` 与父版本恢复文件逐字节一致；没有调整枪械/门/AI/伤害/速度或性能预算。原 verify UID 保留，新脚本 UID 由 Godot 导入生成。`final-source.json` 与 `remote-source-verified.json` 对照实际运行源码及远端 7 份变更源码。

## 为什么修改测试，不修改游戏

- 旧 harness 在重开后访问已释放的 main，且固定等帧数而不判断实际场景就绪。改为新实例、level_ready、RUNNING、实际 manager 与活玩家全部成立，原 300 帧上限不变。
- 超时原来仍运行 live/其他地图“验收”，未完成链条继续，容易输出不完整结果。新增幂等 fail-closed abort，仅做状态/输入/存档清理；完成 marker、非零退出和最低检查数联合守门，未满足前置不能拿后续绿项冒充通过。
- 队友正例原来复用经历伤害/倒地的原搭档；改为独立真实 Buddy 测试命令，完成后清理，保留原搭档伤亡账。额外验证 dead/downed 三种命令拒绝且不耗弹。门/投掷生产方法仍真实执行。
- 逮捕正例带入前序伤害硬直（本轮实际 0.187s），150 帧前置预算被消耗，失败后又卡在无效 cuff stage。只清理该夹具残余 stun，保留生产士气/投降/实际按键上铐链与原预算；前置失败立即关闭。
- 旧 FPS 断言读取隐藏旧模型（旧50° FOV、旧2D准星、旧换弹下压）。现在针对实际可见 native V4：75°独立FOV、真实镜片shader/眼点口径、可见武器枪口锚点、导演→状态机→实际枪/手换弹。旧视图两把枪仍保留旧曲线检查，不减少覆盖。
- 第一轮对齐后还剩两红：测试 `_process` 早于 Player/VM/Director 更新，读到上帧镜头（17.7mm）和口径裁切。harness `process_priority=400` 排在生产0/100/300之后，几何容差未放宽；生产优先级未改。

真实原生换弹不是直接设 `reload_t`：请求状态机，300×1/60s真实 tick，105个非静止采样；约30.6°枪体转动、0.27m左腕位移，枪口锚点误差0，弹量守恒与动作结束均验证。该 native AK 是抬枪换弹，不能强套旧25px下压断言。没有宣称其画面或手感人工通过。

## 本轮结果

| 套件 | 检查 | 失败 | 引擎错误 | 警告 | 秒 |
| --- | --- | --- | --- | --- | --- |
| final-full/compile | 78 | 0 | 0 | 0 | 4.23 |
| final-full/ui | 22 | 0 | 0 | 0 | 3.13 |
| final-full/harness_contract | 31 | 0 | 0 | 0 | 3.58 |
| final-full/verify | 820 | 0 | 0 | 0 | 157.24 |
| final-full/ops | 230 | 0 | 0 | 0 | 180.54 |
| final-full/buddy | 72 | 0 | 0 | 0 | 19.92 |
| final-repeat/verify | 820 | 0 | 0 | 0 | 135.5 |
| production/verify_live_replay | 255 | 0 | 0 | 0 | 17.74 |
| production/verify_training_flow | 27 | 0 | 0 | 0 | 20.43 |

原最低 verify 覆盖数 **802未降低**；当前820含新增前置/反例。`harness_contract`31包含显式最小生命周期 fixture，以及真实 Player/WeaponManager/Director/V4资产与动作，不是31个完整游戏场景。Python8个门禁反例和既有5个独立存档门禁通过。结果分组，不是仓库全部默认测试套件一次全绿。

本轮实际胸口27.0伤害、IR-40躯干0伤害、普通AR实弹、士气投降/持F上铐/释放后再按均真实走通，见原始 verify 日志。历史786/14/1或804/3不删除，以本轮新基准红→绿覆盖当前失效的综合 harness 债务；不能据此断言所有未知伤害缺陷不存在。

## 复现

```sh
GODOT=/path/to/Godot_v4.7.2-stable_linux.x86_64
"$GODOT" --headless --path "$PROJECT" --editor --import
python "$PROJECT/tests/run_regression.py" --godot "$GODOT" \
  --suites compile ui harness_contract verify ops buddy --no-import --output "$QA/final-full"
python "$PROJECT/tests/run_regression.py" --godot "$GODOT" \
  --suites verify --no-import --output "$QA/final-repeat"
python "$PROJECT/tests/run_villa_round2.py" --godot "$GODOT" \
  --suites verify_live_replay verify_training_flow --output "$QA/production"
python -m unittest discover -s "$PROJECT/tests" -p test_harness_gate.py
python -m unittest discover -s "$PROJECT/tests" -p test_regression_profiles.py
```

主 runner 综合测试真实 headless；生产 round2 固定60Hz离线推进，不能拿墙钟作实际游戏FPS。各套独立 XDG 用户目录；重复验证使用全新进程/用户目录。未存入任何用户档案或设置。

## 保留失败与边界

- `before-full/`：父版本真实综合738/15，global180s超时后仍跑无效后续，覆盖不足；无引擎错误。
- `after-full/`：生命周期/FPS对齐后820/2，保留镜片与镜头时序红项；玩法230/0、队友72/0。
- `compile-all/`、`compile-fixed/`、`focus-parse-red/`：探索中的类型推断Parse Error、修复及无完成标记的停止运行，全部不是有效通过；`focus/`为31/0有效对照。
- P15生产回放本轮255/0只证明功能回归：采集62样本均值23,867.8µs/峰64,697µs，包含prototype创建，共享CPU且与其他测试并行，不与旧样本作性能因果对比；远未达0.3ms。回放默认关闭不变。
- 仍未完成回放独立文件、全量动态附件/布娃娃拓扑、声音/特效及可接受生产性能；本轮没有真实图形验收、Windows游戏包、4060或朋友盲测。不能标前三阶段、A–H或可发布全部完成。
- 正常 revert源码提交恢复旧测试；生产玩法未变。证据提交可单独revert，不影响运行。继续先收口第二阶段实际性能/文件/画面，第三阶段全部战术/模式及发布另验。

`evidence-sha256.json` 记录证据字节数与SHA256；原始日志完整保留。源码与日志均可复核，不靠最终聊天数字验收。
