# AR 收尾总卷（2026-10-24）

> 2026-11-15 物理归并，**内容零丢失**：各文档原文逐字保留，按主题分章。六份 md 归并；log 与 SHA256 原件留本目录。
> 原文件名以章节标题标注，旧引用对应本卷同名章节锚点。

## 目录

- [README](#readme)
- [ATTEMPTS](#attempts)
- [PROGRESS](#progress)
- [REMOTE-AUDIT](#remote-audit)
- [VISUAL-REVIEW](#visual-review)
- [DIFF-CHECK](#diff-check)

---

<a id="readme"></a>

## README（原 docs\qa\ar-closeout-20261024\README.md）

# AR #57 收尾与验收

本轮将离线长导轨 AR 候选补成可运行、可切换瞄具、可复现回归的第一人称切片。按用户当前明确授权准备普通 merge 到 main；仍标 WIP，因完整工程和目标平台验收未完成。不是最终成品或默认武器替换。

## 交付

- 原创长四导轨、黑色伸缩枪托、钢弹匣：184网格/28,494三角面；Blender 4.5.4重建。校正枪机/拉机柄/选择杆真实节点轴心，保留静止几何。AK作者函数与共享打包器未改。机械瞄具仍为部署外观，不含折叠演出。
- AR专属V3/V4视图与2.15s战术/2.60s空仓换弹profile，左手直线拆装弹匣、后拉机柄；唯一动作时钟来自正式StateMachine快照，无私有倒计时结算弹药。手臂仅骨骼旋转，不缩放/平移骨骼。
- 真实SQ01/SQ02 lens shader、无瞄具ADS、运行时原子切换、完整导轨/机械瞄具保留，失败换装不销毁旧瞄具。
- 正式Director按 `ar_longrail` 身份选择视图/时序；各武器独立保存charge latch，切槽/取消/死亡后不复制弹药、不冒充完成上膛。CS01保留原身份，旧AK/手枪/匕首分支不替换。M870接线不改。
- 只通过 `CQB_AR_FPS=1` 替换本次运行的主武器呈现；默认枪表、解锁、存档格式、默认场景不变。不是生产武器库默认发布。

## 使用

- 主游戏候选入口：`start-ar-fps.bat`；或启动游戏前设置 `CQB_AR_FPS=1`。
- 瞄具：`CQB_AR_OPTIC=none|sq01_frameless|sq02_thinframe`，默认SQ01；关闭AR环境变量恢复旧主武器。
- 独立动作审阅：`start-ar-fps-lab.bat` / `scenes/labs/ar_fps_actions_lab.tscn`。左键开火、右键ADS、R换弹、E空仓、Shift冲刺、O轮换瞄具、1回AR、2收枪、F9手感层。库存/玩家是明确标注的测试替身，不是正式任务弹道。`GODOT`可指定4.7.2可执行文件。

## 本轮真实验收

官方Godot **4.7.2.stable.official.ed1daf0bf**；Blender **4.5.4 LTS**。完整冷复制依赖清单后重跑，不沿用旧轮数字：

| 套件 | 检查/失败 |
| --- | --- |
| AR资产装配/锚点/两种瞄具/负例 | 364 / 0 |
| AR V3/V4动作、开火、ADS、换弹、中断/死亡、30/60/144/240Hz marker一致性 | 97 / 0 |
| AR枪托三角面近裁剪/动作范围 | 72 / 0 |
| AR光学、可见层、两套手臂、实际视图分发、失败保留 | 1332 / 0 |
| AR与假手枪多槽隔离 | 15 / 0 |
| AR数据与默认装备/存档隔离 | 6 / 0 |
| 正式共享导演 | 104 / 0 |
| 正式状态机 | 218 / 0 |
| 正式姿态管线 | 62 / 0 |
| 手部动作与真实AK依赖 | 849 / 0 |
| CS01 FPS与多槽回归 | 97 / 0；15 / 0 |

正式脚本/导入资产+测试替身的**隔离依赖工程**，不是完整主游戏。光学检查大量逐网格计数不等于独立玩法案例。全部12套有完成标记，无引擎错误；冷导入也无引擎错误。原始日志、输入SHA256、精确命令见本目录。失败尝试完整说明见 ATTEMPTS.md。

实际Godot软件渲染27张图（三种光学状态×九动作姿态），两共享瞄具ADS均检出18个红色像素，none为0；IK失败为空。视觉观察及限制见 VISUAL-REVIEW.md；二进制图片未通过文本API推送，重拍脚本及SHA256见本目录。

## 可复现

完整checkout中运行：
```sh
python tools/verify_ar_isolated.py --godot /path/to/Godot_v4.7.2 --output /fresh/output
```
工具逐文件原样复制 `dependency-manifest.txt`，不修改正式实现；生成最小Compatibility项目与显式测试替身，无游戏autoload。拒绝错误引擎版本、缺文件、超时、未完成标记和任意SCRIPT ERROR/ERROR。`inputs.json`记录本轮实际输入指纹，不是Git历史替代。

画面复现：对工具创建的隔离project运行Godot4.7.2 Compatibility / 1280x800 / `--audio-driver Dummy --script res://tests/ar/render_ar_poses.gd -- /output/frames`；Linux无显示时外层使用Xvfb。

## 未验证／范围边界

完整工程compile、UI、全量verify/ops/buddy、真实关卡射击/物理/生命周期、真实P17/匕首/M870视觉回归、AR第三人称持握/掉落、宽屏矩阵、Windows RTX4060性能、真实声音/键鼠手感、精确手指穿模及最终美术验收未完成。主游戏AR环境入口已写入生产接线，但本轮执行的是同脚本隔离夹具，并未冒称整局试玩通过。原始参考图未重获，未声称逐项参考图比对或法律清查。generated.blend可由源码重建，未通过文本push伪造二进制原始美术归档。

## 回退与保留

即时回退：关闭 `CQB_AR_FPS`，默认游戏入口/旧武器不变。代码回退：按GitHub实际合并提交执行普通revert（merge需选mainline 1）；不要force-push。保留AK/CS01/P17/匕首/M870、全部地图、教学/回放、角色并行改动。原10-22离线报告与旧哈希是历史记录，当前指纹以本目录为准。


---

<a id="attempts"></a>

## ATTEMPTS（原 docs\qa\ar-closeout-20261024\ATTEMPTS.md）

# Attempts and failure accounting

1. Original asset test: inferred Variant type parse error; explicitly typed Node3D. A subsequent atomic-swap failure exposed stale fixture loader blob 764ba173, not current main. Resynced unchanged main blob 64c100cb; asset 364/0.
2. First AR FPS 97/0 and stock 72/0 with initial timing; introduced own 2.15s tac / 2.60s empty profile, reran 97/0 and 72/0.
3. Multislot fixture erroneously used id `ar`; current production dispatch correctly did not recognize it. Changed fixture identity to actual `ar_longrail`; same assertions 15/0. No production fallback or assertion removal.
4. FPS hand suite initially failed 849/3 with missing AK interface in partial snapshot. Downloaded unchanged main AK dependency and cold-imported; same suite 849/0.
5. Optics test: explicitly typed dynamic Node3D; later detected uncompleted DRAW pose in test fixture. Complete draw then set view root identity for local-aperture unit test (whole pipeline ADS is separately tested by FPS suite). Retained same aperture/ray checks; optics 1332/0. Per-mesh layer checks account for many of these checks, not 1332 independent gameplay scenarios.
6. Initial native graphics capture had unavailable audio device. Repeated with Dummy audio. Harness-swapped optics needed view layer reapplication; introduced and tested AR select_optic API. Clean final render: 27 frames, no engine errors or IK failures; V-Sync warning remains.
7. First clean dependency repro failed import because manifest accidentally included generated intermediate whole.gltf without its .bin. Excluded non-checked-in intermediate, not a shipped module; fresh repro2 imported and completed all 12 suites with unchanged error scanner.
8. Complete repository compile/UI/verify/ops/buddy and Windows/GPU gates NOT run. None of the failures above counts as a complete-game baseline result.

Final raw logs and exact commands: result.json / *.log. Every suite requires exit 0, completion marker and no SCRIPT ERROR/ERROR; a timed-out or uncompleted run cannot pass.


---

<a id="progress"></a>

## PROGRESS（原 docs\qa\ar-closeout-20261024\PROGRESS.md）

# AR #57 recovery checkpoint

- Base main 3edf45df0b616841f4de46bac3bd348ce56fda8f merged normally into original PR branch.
- Blender 4.5.4 regenerated original 184 meshes / 28,494 tris with correctly rebased bolt, charging-handle and selector pivots; rest geometry unchanged. AK authoring function and package_modules.py remain byte-identical to main.
- Godot 4.7.2 native import and independent AR asset tests executed in a dependency-closure project, NOT the complete game.
- Remaining work: finish isolated AR FPS calibration, action/optic suites, rendered inspection and integration disclosures. Do not call the entire game validated.

Validation attempts: asset test initially had an inferred-type parse error, corrected explicitly. A later atomic-swap failure revealed the FPS fixture had a stale loader (764ba173); resynchronized to current main loader blob 64c100cb, then all 364 checks passed. No production-loader change or weakened assertion.


---

<a id="remote-audit"></a>

## REMOTE-AUDIT（原 docs\qa\ar-closeout-20261024\REMOTE-AUDIT.md）

# Remote pre-merge audit

- Work commit: 910ebd0a903403d9f1f7b2dc03721f86f4bbb3ca on original PR #57 branch.
- Native input vs GitHub blob SHA: AR view/profile, production director, weapon data and manager match exactly.
- PR get_files: 78 changed files; 56 added-file patches match the submitted payload exactly. No unrelated weapon/map source changes in diff.
- GitHub combined status: pending, total_count 0, statuses empty. This does NOT establish CI success.
- GitHub check-runs read returned 403 Resource not accessible by personal access token. No workaround or security change; CI checks cannot be certified from this session.
- User explicitly authorized ordinary main merge; no branch protection bypass or force-push requested/performed. Required server merge policy remains authoritative.

Main publication is subject to the actual merge response. The tool commit projection does not expose raw parents, so no fabricated parent-hash verification is claimed.


---

<a id="visual-review"></a>

## VISUAL-REVIEW（原 docs\qa\ar-closeout-20261024\VISUAL-REVIEW.md）

# Native image review (not Windows art sign-off)

Godot 4.7.2 / Compatibility / Mesa llvmpipe / 1280×800 / review lights, Dummy audio. Real imported AR glTF, V4 hands, shared optic shader and production pose pipeline; gameplay is a fixture. No claim about mission lighting or player ballistics.

## SQ01 review

Nine delivered poses reviewed in a labelled contact sheet: hip, ADS, reach, mag_out, draw, seat, charge, sprint, inspect. Long rail and stock are retained; left hand moves from foreend to detachable magazine and then rear charging handle; no missing stock/rail or gross arm stretch was apparent. ADS has a visible lens dot; a native pixel check records 18 red pixels in the full-resolution ADS frame. Full-stock camera presentation deliberately uses 0.40m eye relief; the optic is relatively small on screen and the stock occupies much of the lower frame. This is a calibration choice, not a Windows/consumer visual approval. Triangle-based near-plane and rotation-only IK tests provide separate structural evidence; contact-sheet inspection is not finger/mesh collision proof.

## SQ02 review

The same nine poses reviewed after SQ01. Thin-frame shared optic remains attached across the action poses; ADS full-resolution view was inspected separately and has 18 actual red pixels. Stock and iron assemblies are not hidden as a workaround. No gross new composition or missing-module problem was visible versus SQ01. The hands and magazine keep the same body-space poses; this does not establish exact finger collision/contact or hardware performance.

## No optic review

Nine corresponding iron-sight poses reviewed last. The embedded cosmetic optic is actually absent, while front/rear sights and receiver/handguard rail remain visible. ADS uses the iron-sight datum rather than the optic aperture; stock is retained. No obvious missing part or gross stretch was visible. Zero red pixels is expected for this mode. None of these screenshots proves third-person carry/drop behavior or precise hand/glove penetration avoidance.

## Render attempts

First offscreen render used the system audio driver and emitted an audio-device open error; not accepted as a clean render. A temporary render harness swapped attachments after initial layer setup, making the newly created optics invisible to the view camera. Fixed by the production AR view's transactional `select_optic` method (layer reapplication), covered by a negative/success suite. Final render used Dummy audio and that method: 27 frames, no engine errors and no IK failures. V-Sync unsupported warning from llvmpipe remains. No shader or exposure change was used to hide a missing dot. PNG hashes are recorded; scripts reproduce images, binary PNGs are not pushed through a text-file API.


---

<a id="diff-check"></a>

## DIFF-CHECK（原 docs\qa\ar-closeout-20261024\DIFF-CHECK.md）

Per-file git diff --no-index --check over 60 payload files: no whitespace errors after removing launcher trailing space. Earlier checking patch text as an added file produced context-line false positives; corrected to actual source-file comparisons. AK authoring function and package_modules.py unchanged; non-core AR module hashes match original #57. No cache, credentials, workflows or saves in payload.

