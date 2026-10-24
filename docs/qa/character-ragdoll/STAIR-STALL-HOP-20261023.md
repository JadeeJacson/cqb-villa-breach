# Stair-stall forward hop — WIP

## 最终楼梯脱困切片（PR #81，限定通过；整个模块仍 WIP）

实际 Enemy/Buddy 移动入口与自动正式任务操作员都已接入：持续卡住且前方真实上升踏面、左右支撑和完整胶囊净空满足时，尝试向前小跳；1.4 秒冷却，同一 1 米锚点最多两次。失败仍走既有侧移／开门／换路。不是穿墙、越门或瞬移；默认主入口、生产 Player motor、地图、存档和任务计数未改。另修复搭档跳起后倒地会在空中停止重力的问题，保留真实垂直动量并正常落地，救援／死亡取消旧脱困意图。

### 冻结输入与实测结果

生产输入为 main79 `e56caa1170485c77b11878c7f43495b1aff7ae97` 加本分支运行代码 `1e8b25ec142a508f811ba894ab6eef2ca60eec95`；之后只改门测试退出清理和本证据文档，生产代码未变。24 项最终源码／测试指纹见 `stair-hop-evidence/release-final-fingerprints.json`。

- 冻结 v3：27 套／2003 checks／0 failures，均唯一完成标记、exact count、exit0、无引擎错误或警告；其中实际正式三轮任务27/0，每轮 won=true 且各3份证据，最大单帧水平位移约0.049米。该数字包含重复覆盖，不是2003种独立功能。
- 编译72/0；ops230/0、ui24/0、buddy72/0、blood67/0，导入无错误／警告。
- **全项目旧综合 verify 仍为804/5、exit5；整个综合 runner 为红。** 未改 main79 对照804/6；候选首轮738/9（低于预期数量）和中间 v2 主动中止记录保留。五项遗留分别为第一人称 FOV、后处理层、ADS准星、枪口几何、旧换弹驱动；不能据本轮声称士气／时序波动永久解决。
- 最终专项入口8套／165 checks／0 failures、exit0，源指纹前后不变；独立判定器10项负向单元测试通过。专项8套与上方27套有重叠，不叠加为额外独立覆盖。
- 专项第一次复验虽57/0，但 all_bots_doors 退出出现3个 ObjectDB 引用泄漏警告，严格判红；随后的未改 verbose 复现没有警告，因此不能断言这3个对象的具体类型。只将该夹具直接quit改用已有 AudioManager.request_quit标准清理，未改生产音频／门／AI规则、未屏蔽警告。修正后专项整体165/0；额外三次 verbose 门夹具结果另存，不把首红擦掉。

### 已验证反例及边界

真实三阶12/2→12/0；扩展负向及状态门禁31/0；连续六阶（每级高0.18米／深0.25米）14/4→14/0。操作员真实跳键10/3→10/0，其夹具只预热 helper 的停滞计时，明确不冒称正常可走 Player 路线自然卡住。实际起跳→死亡22/0；实际起跳→倒地→落地→救援→死亡11/4→11/0。原导航准备失败、一次错误绝对位移判据、音频退出警告及中间源切换主动中止均保留。

本切片没有制作专门起跳／腾空／落地动画；是 motor/input 功能恢复，不是完整动作美术验收。严格布娃娃389/10是历史已知红，本次未重跑、不冒用23套7985/0覆盖；同帧死亡剩余CPU尖峰、完整楼梯／近墙／门槛声画、旧FPS合同、Windows4060／真实键鼠／耳机验收仍开放。当前环境无Xvfb，未生成新的小跳渲染录像。下阶段按R1约束／接触能量联合诊断→R2c剩余激活成本→R3/R4全环境声画（含小跳动画）→R5旧FPS合同→R6目标设备推进，不能宣布整个人物模块完成。

日志与逐套结果见本目录 `stair-hop-evidence/final-v3-summary.json`、`final-v3-regression-summary.json`、`scoped-final-drain-summary.json`、`legacy-comparison.json`。完整原始大日志另存恢复归档；以下检查点保留历史原文。


Scope: real Enemy/Buddy navigation motors and the automated main-game Player operator. Player production movement is unchanged. This is not a general wall vault or a completed character-module certification.

Shared query-only guard requires sustained grounded forward blockage, two ascending static treads, full capsule overhead/forward clearance and both sides of tread support. Doors and blocks_mantle contacts are rejected. The motor owns actual velocity/gravity/move_and_slide; the operator sends the existing jump action for one physics frame. No teleport, collision bypass, door-state rewrite, navigation-target rewrite, or mission counter rewrite.

Cooldown 1.4 seconds; at most two launches per one-metre anchor. Stopped/protected/downed/dead contexts do not launch. Existing side-yield, door handling and repath/give-up remain fallbacks. AI launch 5m/s with gravity18; bounded forward speed2.8..3.5m/s during flight, ending on actual landing or after0.8seconds. This is a small gameplay hop, not a new authored airborne animation.

## Baseline / evidence in progress

Initial fixture attempts were invalid (map queried before synchronization, then path-point tolerance too short for authored sloping navigation); preserved, not counted as valid bug evidence. Corrected fixture checks synchronized navigation ownership and primes actual NavigationAgent path. Identical valid fixture on unchanged main79: 12 checks / 2 failures; Enemy and Buddy physically reach the first riser then stall. Candidate: 12 / 0, both jump and land; max horizontal steps below0.048m. Normal production Player walks up without needing a hop (max horizontal step0.060m).

More negative tests and full regressions pending. This checkpoint must not be treated as acceptance. Previous strict ragdoll389/10, real GPU/Windows and simultaneous-death CPU spikes remain separate open limitations.

## Checkpoint 2 — guard and actual operator input

Guard fixture31/0: walls, single crate, ceiling, door metadata, narrow tread, flat floor, descending stair geometry, occupied receiving area; stopped/protected contexts, short stall, cooldown retained across pauses, and two-attempt cap. Final broad matrix will rerun the enhanced descending geometry. Actual Enemy/Buddy physically hop and land within the two-launch limit.

Operator input fixture explicitly pre-ages only the helper stall clock while holding real grounded stair contact; it is not evidence that the naturally traversable Player route gets stuck. It exposed a genuine candidate bug: `_wants_crouch` is a method, not a bool field.10/3 failed twice; corrected invocation `_wants_crouch()` gives10/0, one real jump Input pulse, Player motor velocity5.5m/s, grounded landing, maximum horizontal step0.060m and released input. Combat cancels old recovery intent. No actor position/velocity is changed by the operator recovery code.

Full compile72/0; current broad legacy verify failed738/9 (also below the runner802 minimum), without engine errors. Existing FPS/morale/surrender timing issues must be compared and retained; NOT accepted as green or yet called unchanged. Remaining tests running; draftPR81 only, not merged.

## Checkpoint 3 — airborne downed/revive boundary

Actual jump→death test22/0 for Enemy/Buddy, forward/upward root velocity preserved through P5, idempotent release/retirement and no dead motor restart. An initial navigation-readiness timeout22/1 is retained. Setup now waits bounded real wall time (10seconds/6000physicsframes), not just90 unthrottled simulation frames; movement/natural-stability deadlines are not extended.

Actual jump→Buddy downed→landing→revive→death exposed a real new integration risk11/4: the old downed early-return stopped gravity in air and retained stale hop intent. Recovery is cancelled on downing/revive/death. Living downed capsules retain vertical momentum and normal gravity/collision without navigation or forward drive. The real presenter remains the sole owner after death.

Intermediate11/1 was a fixture misclassification: a capsule slides BACK5.1cm off the riser under gravity, with final velocity zero. The corrected directional assertion still rejects forward motion over3cm and nonzero horizontal drive; it does not demand artificial static contact. Original failed log and actual displacement retained. Final11/0.

Door-turn fixture11/0 initially leaked4 native audio references (WAV/playbacks); original main baseline had no warning in the sampled run. Only its premature get_tree().quit was switched to the already-established AudioManager.request_quit drain. Final11/0 with no warning; no Door/ai_common/audio production logic changed.

These are checkpoint results. Final same-source full regressions, baseline legacy comparison, and merged-input fingerprint verification still pending. DraftPR81 remains WIP.

## Checkpoint 4 — continuous uphill profile

Six real0.18m risers at0.25m tread depth (not only a short three-step isolated obstacle): candidate14/4, both AI unable to launch. Full-capsule apex sweep at1.15m incorrectly includes higher subsequent risers beyond the receiving tread. Corrected receiving sweep0.85m, still full capsule and two-sided support, all actual flight governed by collision. Same six-riser fixture14/0, both AI physically reach1.08m platform; horizontal per-frame maxima below0.048m. Normal Player again walks, no forced jump. The retry cap remains per one-metre anchor, not a global two-hop limit for an entire staircase.

Mixed-source v2 validation was intentionally terminated after this new source correction; its partial804/5 legacy result is retained, not a completed final combination. Final frozen v3 restarted from import/compile and will own the release result. Original main79 legacy control804/6 is independently recorded. No claim that the old aggregate is green.

A scoped executable runner tests exact counts/one completion marker, nonzero exits, timeouts, engine errors/warnings and source immutability;10 pure verdict negative tests pass. Reproduce with:

```sh
python3 tests/run_stair_stall_hop.py --godot /path/to/Godot_v4.7.2-stable --output /outside/project/stair-hop-qa
python3 tests/test_stair_recovery_runner.py
```

Visual boundary: this slice implements motor/input recovery, not an authored takeoff/airborne/landing animation. Existing character appearance/locomotion is retained. Full production-renderer multi-angle stair visuals, hardware/manual input/audio and strict natural ragdoll stability remain unaccepted.
