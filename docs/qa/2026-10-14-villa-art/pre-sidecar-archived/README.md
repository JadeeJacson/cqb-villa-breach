# 起居翼阶段验证记录

Godot 4.7.2.stable.official.ed1daf0bf。完整相关回归和独立复测分别为 `formal-final`、`repeat-final`；日志/存档在工程外运行后，只将可追溯证据归档。不是完整游戏或 Windows 试玩发行验收。

## 最终冻结版本

- 415 个游戏/工具/测试/数据/场景/资产源文件：`f3873c010083dc7ec080b30db520fe97a88671a36c00793902eb090c8536fd41`。
- `source-final-before.json` 与 `source-final-after.json` 完全相同。文档不计入该执行指纹；日志不通过改行尾来消掉空白问题。
- 14 个相关套件 + 导入均通过；新切片独立进程再测 `villa_art=188`、`render_layers=11`、`art_entry=12`，均通过且无引擎错误。
- 新区域每轮实际 Player 12 路线、Buddy 移动 24 路线；复测不是重复打印首轮数据。旧技术样板另测 Player 6 / Buddy 12，相关旧 verify/ops/UI/buddy 没有漏跑。
- Python 工具反证 81 项通过；日志末尾 `FAIL /tmp/...` 来自故意传入坏输入的 CLI 负向测试，不是隐藏的测试失败。两个资产校验器均通过。

| 最终套件 | 检查 | 失败 | 引擎错误 | 警告消息 |
| --- | ---: | ---: | ---: | ---: |
| import | — | 0 | 0 | 0 |
| compile | 60 | 0 | 0 | 0 |
| audit_contract | 28 | 0 | 0 | 0 |
| level_definition | 58 | 0 | 0 | 0 |
| door_space | 64 | 0 | 0 | 0 |
| level_sample | 94 | 0 | 0 | 0 |
| villa_art | 188 | 0 | 0 | 0 |
| render_layers | 11 | 0 | 0 | 0 |
| art_entry | 12 | 0 | 0 | 0 |
| spawn | 6 | 0 | 0 | 0 |
| foundation | 108 | 0 | 0 | 1 |
| verify | 802 | 0 | 0 | 0 |
| ops | 230 | 0 | 0 | 1 |
| ui | 21 | 0 | 0 | 0 |
| buddy | 72 | 0 | 0 | 1 |

警告不能写成“全零”：foundation 退出时报告 12 个 ObjectDB 实例，ops 2 个，buddy 4 个，各 1 条消息；尚未归因关闭。新切片与菜单/渲染层最终套件为 0 条警告。

## 不可抹掉的开发期失败

- `first-art-tests` 的移动诊断失败：Buddy 夹具未赋 `_player`，以及家具内/净空不足的锚点。52 条失败不算生产 AI 根因证明；修夹具/地图，不放宽容差，不把瞬移补救当通行。
- `art-tests-v2/art_entry.log` 的 observer 未完成/超时保留，后续修了测试观察者跨场景生命周期；不能只看退出码。
- `formal-aborted-ui/art_entry.log` **真实导航 `timeout_map_sync` / 1 条引擎错误**。这轮后来因 UI 问题中止，不能计成完整回归成功。最终全回归、独立复测和额外 8 次独立菜单往返未再出现，但根因未定位，**未认定根治**；预览失败恢复仍需改进。
- 实际 UI rect 在 720px 高画面得到 y=1324；`ui-counterexample` 明确 12 项 / 1 失败，修 offsets 后 `ui-fixed` 12 / 0。最终套件仍检查屏幕包含关系和中文宽度，不只检查 visible=true。
- 材质玻璃漏 Alpha、灯罩自遮挡与重合盖、二层未闭合边界由实际渲染发现；楼梯黑条在剔除开/关对照均存在，真实围护射线反例在 `shell-gap-before.log`。不能把 Blender 导出成功当视觉通过。
- `instrument-compile-failure.log`、早期运行接口/导入日志及全部相关诊断原样保留；它们属于开发/量具修正，不伪装成最终版本零错误的历史。

`attempts.json` 分开标记开发期、中止、最终和 8 次额外入口复测。最终通过不等于过去没有失败。

## 真实图形检查

七个固定机位 + 正常 Player + 三张固定姿势灯光对照，共 11 张；逐张观看并记录后再看下一张。`visual-review.json` 保存每张 SHA-256 和具体观察；`render-counters.json` 为真实引擎图形计数。PNG 通过本轮 Notion 阶段记录提供，未伪装成 Git 文本源码或离线渲染。

Forward+ / 1280×720 / X11 / Mesa llvmpipe 软件 Vulkan。正常 Player 未替换相机；受控重打光才冻结真实角色姿势并调用既有开关。`player-observation.json` 保存一致的变换、灯光状态和相机身份。室内灯开/关与手电开采用同镜头，不修改曝光/贴黑图；静态图、受控测试与实际手动试玩分开。

图像只达到本片可读/围护/材质/灯光正确性的观察门槛。硬阴影、重复摆设、程序植物、旧枪模和更丰富环境叙事仍需打磨；不是 AAA、夜视、敌我识别、目标硬件 FPS 或键鼠手感的验收证明。Windows/4060 笔记本、兼容渲染器与近墙手电未在本片实机验收。

## 范围与复跑

未重新执行旧四图全场 `map_audit` 或独立威慑概率仪器，因此不宣布旧商场屋顶错误/威慑平衡已关闭。人物、枪械动作、整栋别墅、任务/敌人布点、完整流程、手工 Blender/LFS 正式版本管理均未完成。

```bash
python3 -m unittest discover -s tests/tools -p 'test_*.py'
python3 tools/validate_level_assets.py
python3 tools/validate_villa_art.py
python3 tests/run_regression.py --godot /path/to/godot --suites \
  compile audit_contract level_definition door_space level_sample villa_art \
  render_layers art_entry spawn foundation verify ops ui buddy \
  --output /outside/repo/qa-art
```

归档文件 SHA-256 见 `evidence-sha256.json`。细节/来源/Blender 重建见 [阶段说明](../../VILLA-ART-SLICE-2026-10-14.md)。
