# 商场重制 R6：地图收尾与 main 集成（WIP 平台验收）

## 交付边界

用户本轮明确要求“完整收尾，然后提交到main”。按 AGENTS.md 的 WIP 普通合并规则交付地图、任务闭环和可复核证据；不是整款游戏最终发行，不把未测硬件或旧全局失败写成绿灯。R0–R5 是历史记录；本页和 r6/final-manifest.json 是当前状态。

- B1/1F/2F/3F：99 房间、137 连接，两套疏散梯六段，78 扇生产门、64 个有效掩体。
- 十二个商业空间身份、货架/家具、吊顶灯、廊道绿植、入口/楼层/后勤/疏散导视、墙裙/踢脚完成；新增装饰不增加碰撞体。复用真实模型，坐标保持 procedural-city 导出，不另建结构坐标。
- 单人、AI 双人、每日种子和三档难度；3F 管理室记录 + B1 仓储账本，控制嫌犯后回南广场撤离。暂停、四层图、证物状态、胜败/重试、独立记录接通。
- 默认入口与存档格式未改；菜单选商场或“新商场·重制行动”进入。原生同目录启动器及一次性 `-- --mall` 路由保留；可切回别墅，不把用户永久锁在商场。旧商场以 `--legacy-mall` 回退。

## 最后一处原生崩溃已修复

真实 Linux release 包从楼层图按 F9，监督进程捕获 **-11**。同一 PCK 用诊断引擎加载，定位为 `_unhandled_input` 在 `change_scene_to_file` 立即摘除当前界面后调用空视口 `set_input_as_handled`。不是猜测显卡或弹壳，不以重新启动掩盖。

修复提交 `8b69631c1b4b4efa4107f1c872aa8525c5a49221` 仅把场景切换延后到输入回调结束，并合并重复切换请求。真实 Input.parse_input_event(F9) 新增五项回归；修复前虽然五个断言通过且进程退出0，但有 SCRIPT ERROR，因此判红；修复后无引擎错误判绿。日志见 `qa/mall-reset/r6/scene-transition/`。

## 本轮实际验证

| 范围 | 结果 | 边界 |
|---|---|---|
| 最终标准源码入口，十二套 | **718/0**，退出0，0引擎错误/0警告 | r6/final-source/；713项原覆盖 + F9输入5项 |
| 核心 compile / UI / ops / buddy | **72 / 24 / 230 / 72**，全通过 | ops、buddy在最后界面修复前；修复后重跑compile72、UI24和全部商场测试 |
| 实际 PCK | 导入、导出、空目录完整性、空目录运行全通过；**36/0**流程 | r6/postfix-pack/；不是源码替代包测试 |
| Linux / Windows release 导出 | 均退出0，0错误/0警告 | 最终SHA在final-manifest.json；未声称Windows运行通过 |
| Linux原生发布包实际键鼠 | 射击、M图、暂停图F9返回、菜单点击无误射、F6重试、再次F9、点击退出**0** | Xvfb/Mesa llvmpipe Compatibility，116.54秒；一条驱动不支持V-Sync警告，未屏蔽 |

源码路径测试使用真实生产 Player，连续走行约188.17m，不传送：入口→3F→B1→南广场，两处实际射线/F取证和真实出口结算。该夹具关闭敌人、按设计摆向预开门，只验证路线/交互，**不是人工交火通关**。PCK36项含程序设置角色状态/位置，不能冒充无传送完整路线。原生冒烟只实际查看1F示意图和上述输入，不冒充四层人工实走。

恢复环境曾缺20个开发/测试夹具，前两次compile产生缺文件错误；按远端blob恢复后72/0。失败尝试日志保留在r6/core、core-restored，成功在core-complete。构建来自按Git blob哈希恢复的运行时快照，不声称全仓库全新克隆构建。R5中“包日志丢失”的历史问题，本轮已重新执行并保留真实日志；不伪造旧日志。

## 未验证与后续发布验收（不属于本次 WIP 地图合并绿灯）

- Windows实际运行、RTX4060 Forward+ 帧时/显存/温度、耳机音频及人工完整交火/平衡未验。软件渲染不能替代。
- 旧全局 verify 枪械/士气失败、历史未完成状态未修复；R6未重跑全局verify，不宣称全仓全绿。其他人物工作已记录的失败边界保持不变。
- GitHub combined status为pending、0个上下文；check_runs读取403，**本地通过不是CI通过**。不绕过分支保护。

## 复现

官方 Godot 4.7.2.stable.official.ed1daf0bf：

```sh
python tools/run_mall_reset.py --godot /path/to/godot --validate --logs artifacts/mall-final
python tools/run_mall_pack_checks.py --godot /path/to/godot --logs artifacts/mall-pack
python tests/run_regression.py --godot /path/to/godot --suites compile ui ops buddy --output artifacts/core
/path/to/godot --path . --rendering-method gl_compatibility -- --mall
```

正式包安装官方4.7.2导出模板，以现有Linux/Windows presets导出，启动同目录商场启动器。不要把本次软件渲染数据当性能基准。

`*.gz.b64` 以 Base64 解码后 gzip 解压；final-log-index.json记录原始字节数及SHA256。原生视口截图以JPEG派生编码保存为native/*.jpg.b64，native-report.json分别记录原PNG与解码JPEG哈希。导出二进制不塞入源码仓库，也不交付源码ZIP。

## 合并与回退

普通PR合并，保留父提交；不得force push。合并前main基线 `e482cf62a4b650019571d5e2a146c75b42ee831c`，未观察到并行main新增。若main变化需重新检查，不能覆盖。必要时临时使用 `--legacy-mall`；整体撤回用 `git revert -m 1 <本PR实际merge SHA>`，不用reset重写main。
