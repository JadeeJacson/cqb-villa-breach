# 起居翼阶段验证记录

Godot 4.7.2.stable.official.ed1daf0bf。最终执行副本是从最终 staged 树用 checkout-index 新建的 `clean-release-checkout`；日志与存档在工程外。不是完整游戏或 Windows 试玩发行验收。

## 最终冻结与独立执行

- 388 个游戏/工具/测试/数据/场景/资产源文件：`8595e5776f88042aaa814e9e31f7ee7afa112235b5fccd0423b4bc8722dd8a9f`。`source-final-before.json` 与 `source-final-after.json` 完全相同。
- 15 个相关套件 + 导入通过。新切片另以独立进程复测 `villa_art=188`、`nav_ready=29`、`render_layers=11`、`art_entry=21`，均通过且无引擎错误。
- 每轮真实 Player 12 路线、生产 Buddy 移动模块 24 路线；旧技术样板另测 Player 6 / Buddy 12。不是瞬移或复印首轮结果，旧 verify/ops/UI/buddy 没有漏跑。
- Python 工具反证 92 项通过，两个资产门禁通过。工具测试末尾的 `FAIL /tmp/...` 是故意坏输入的 CLI 负向测试，不是未披露失败。
- 首次全导入 10.96 秒 / 0 引擎错误 / 0 警告。副本从无 .godot、无外置 JPEG 开始；导入后仍无 sidecar，冻结源字节完全一致。

| 最终套件 | 检查 | 失败 | 引擎错误 | 警告消息 |
| --- | ---: | ---: | ---: | ---: |
| import | — | 0 | 0 | 0 |
| compile | 61 | 0 | 0 | 0 |
| audit_contract | 28 | 0 | 0 | 0 |
| level_definition | 58 | 0 | 0 | 0 |
| door_space | 64 | 0 | 0 | 0 |
| level_sample | 94 | 0 | 0 | 0 |
| villa_art | 188 | 0 | 0 | 0 |
| nav_ready | 29 | 0 | 0 | 0 |
| render_layers | 11 | 0 | 0 | 0 |
| art_entry | 21 | 0 | 0 | 0 |
| spawn | 6 | 0 | 0 | 0 |
| foundation | 108 | 0 | 0 | 1 |
| verify | 802 | 0 | 0 | 0 |
| ops | 230 | 0 | 0 | 0 |
| ui | 21 | 0 | 0 | 0 |
| buddy | 72 | 0 | 0 | 0 |

本轮警告：foundation=1 条。历史 foundation/ops/buddy 的退出对象/音频清理警告未完成归因，不能用某轮未出现宣布关闭。新区域与入口/渲染层最终套件的实际警告见表，不写“项目所有历史警告为零”。文档不计入执行指纹；原始日志不通过改行尾消掉空白。

## 导航入口：保留失败，再做针对性修复

- `formal-aborted-ui` 曾出现真实 `timeout_map_sync`。本轮旧冻结源在干净副本的 `nav-failed-formal/art_entry.log` 再次出现：退出 1、1 条引擎错误、无完成标记，不能记为全回归通过。
- `nav-entry-before.log` / `nav-entry-detailed-before.log` 捕获 Mesh 已有 137 多边形但服务器区域 bounds 仍为空、iteration=1、owner=RID(0)；旧地图的 iteration>0 不能证明新区域可查询。
- 对照中，晚重绑资源、只关闭 map 异步、晚关闭 region 异步均失败。只有在创建时、赋 mesh/进入 map 前关闭本片小区域的异步 iteration 才通过 30 次对照。Recast 几何烘焙与 map iteration 仍异步，不全局改旧地图。
- 最终同源版本另做 30 次真实菜单→预览→菜单，30 次有本区域 owner/5cm 表面查询证明，0 引擎错误、0 观察器干预。指纹和状态在 `nav-entry-final-stress-summary.json`。是 Godot 4.7.2 本创建路径的应用侧规避，不是修改引擎或宣布全图导航问题关闭。
- 29 项独立 ready 契约包含缺键、错类型、空 mesh、禁用区域、未配置区域、空烘焙、停用 map、真实查询和场景移除取消。首轮新夹具虽 28/0，却因缺 metadata 的 get_meta 引擎错误而被门禁拒绝，见 `nav-fix-clean-quick`；改为显式缺键/类型检查后通过。独立最小夹具的 voxel 精度参数修正，不降低实际 Player/Buddy 净空或到达门槛。
- 可选预览失败时记录原始应用诊断并提供可点击主菜单恢复，不静默重试/启动未准备的 Player；捕获模式仍非零退出。21 项入口验收保留正常热键/菜单往返，并明确用受控 handler 注入测试失败 UI、Esc 鼠标、无效热键和返回按钮。注入不冒充自然导航故障。

## 资源自包含与不能消掉的开发记录

Godot 默认将内嵌 JPEG 解包出 15 张图片及 .import；`pre-sidecar-*` 与 `pre-sidecar-archived/` 保存旧运行，不作为最终拉取证明。5 个材质库最终版本化配置为 Embed as Basis Universal（实际枚举=2），原 UID 保留；门禁拒绝 sidecar、弃贴图和解包/未压缩模式。

`nav-fix-quick/import.log` 还保留云端旧私有 .godot 对已删除 sidecar UID 的 30 条导入错误；这是本轮未发布资产缓存迁移的失败现场，不删日志、也不算成功导入。最终完整树的新无缓存副本首次导入 0 错误。原有已发布游戏没有这些新增起居翼 sidecar 资源。

`first-art-tests` 保留 52 条移动诊断失败：夹具漏赋 Buddy._player，以及家具/净空错误锚点。修夹具与空间，不当作生产 AI 根因证明，不放宽容差。`art-tests-v2` observer 未完成、真实 UI y=1324 的 12/1 反例、灯罩自遮挡、玻璃 Alpha 遗漏、楼梯围护射线反证与开发编译/接口错误均原样归档。`attempts.json` 将历史、中止、失败和最终轮分开；历史 8 次入口通过不是根治证据。

旧归档原文件的路径映射在 `pre-sidecar-archived/path-map.json`。证据脚本存成 .gd.txt，字节不改，避免 docs 内重复 UID 被 Godot 当作活动脚本；需要复跑时复制到工程外并恢复 .gd 后缀。

## 真实图形与范围

7 个固定机位、正常 Player、3 张同姿势灯光对照与 1 张受控失败恢复 UI，共 12 张，逐张看图并记录。`visual-review.json` 保存 SHA-256/具体观察；`render-counters.json` 是真实引擎图形计数。PNG 在 Notion 阶段页提供，不作为 Git 文本源码或离线渲染冒充证据。

Forward+ / 1280×720 / X11 / Mesa llvmpipe 软件 Vulkan；不是 RTX 4060。正常 Player 未替换相机；控制重打光才冻结真实角色并调用既有开关，变换一致，室内灯/发光关闭、手电开启状态在 `player-observation.json`。恢复图明确为 handler 注入而非自然故障，实际返回主菜单的观察在 `recovery-observation.json`。

本片仅通过可读性、围护、材质、灯光与界面观察门槛。硬阴影、重复摆设、程序植物、旧枪模和环境叙事仍需精修；不是 AAA、人物识别、夜视、目标硬件 FPS、声音或键鼠手感验收。

未重跑旧四图全场 map_audit 或独立威慑概率仪器，不关闭旧商场屋顶导航错误/威慑平衡。人物、枪械动作、整栋别墅、任务/敌人、完整闭环、Windows/4060 笔记本、兼容渲染器、近墙手电、正式手工 Blender/LFS 版本管理未完成。

## 归档后的完整树复核

诊断脚本改为非活动 .gd.txt 并归档完成后，再从 staged 全树新建 `post-qa-clean-checkout`：首次导入 10.68 秒 / 0 引擎错误 / 0 警告，compile 61、nav_ready 29、art_entry 21 及资产校验通过；游戏执行指纹未变。原始记录在 `post-qa-clean-import/`。

## 复跑

```bash
python3 -m unittest discover -s tests/tools -p 'test_*.py'
python3 tools/validate_level_assets.py
python3 tools/validate_villa_art.py
python3 tests/run_regression.py --godot /path/to/godot --suites \
  compile audit_contract level_definition door_space level_sample villa_art \
  nav_ready render_layers art_entry spawn foundation verify ops ui buddy \
  --output /outside/repo/qa-art
```

归档 SHA-256 见 `evidence-sha256.json`；[阶段说明](../../VILLA-ART-SLICE-2026-10-14.md) 记录美术、来源、Blender 重建和后续门槛。
