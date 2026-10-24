# PR80 主线整合收口（2026-10-24，WIP／非最终美术验收）

## 授权与输入

用户本轮明确要求接手 PR80、收尾并提交 main，随后再次授权自行解决访问并继续执行。此授权取代 PR 初始正文的“不合并”限制；按 AGENTS 的当场授权例外合并，不把授权冒称测试通过。

PR76 已合并；接手 PR80 输入 5255a2b10daea76b6a2ab17ec0976ba351276a4e。修复检查点 f9375f35de2b7387b6317f7d2a10ace318326600；追加日志冲突准备 63e0196527591672055312a6222e30f866ca4cda；GitHub 正常 merge main 生成 dbfb90e43c55c329c0c78cbb546a6b7a8cdee295，含并行人物 #85 的 main 1e107095f0deba758487c6511c2e630b0669b7c4。没有推本地合成历史、强推或重做并行人物/地图。

## 实际修复

1. 接手时 shotgun 专用文件仍在，但 5255a2b 的主线整合丢失 Player / WeaponManager / Weapon 的生产接线。以真实 main、PR76 基线及原 PR80 22fa7d6 三方恢复，不用整份旧文件覆盖 main。保留 knife 先行分支、pistol 接入、地图远裁剪/翻越守闸；恢复 M870 director 选择、死亡/切枪/交互通知、marker 近战回调、逐发弹药提交、待泵动/待抛壳权威。
2. M870 动作机同步 marker 监听可取消、死亡或替换当前动作。旧 tick 在回调返回后继续读 DUR[idle] 引擎报错，或推进新动作的旧 tick。保存 serial/phase，在有多个 marker 的间隙及阶段收尾前核对世代，立即终止过期 tick。
3. 新增实际动作机 60 项契约与标准回归注册；新增最小资产无关运行器，只复制真实动作机/真实测试进临时工程，无假 Player/Weapon/美术替代物。新增10项 Python 门禁反证，错误却 exit0、漏收尾、重复收尾、少样本、超时均拒绝。
4. 文档冲突保留最新 main 全文；原 PR80 追加段先独立保存，再恢复于 REFACTOR 末尾。README / FEATURE-MAP 标记 opt-in、WIP、未验证及回退。

## 本轮验证（不能用旧数字替代）

官方 Godot 4.7.2 stable，版本 4.7.2.stable.official.ed1daf0bf，Linux。官方 ZIP 的 SHA512 与官方发布摘要匹配。

| 实际执行 | 结果与范围 |
| --- | --- |
| 动作机修前反证 | 60项／数值0失败，但6条 SCRIPT ERROR，加资源退出错误/警告，严格判失败；日志完整保留 |
| 动作机修后 | 60/0、exit0、0引擎错误/0警告；两次新增隔离运行各60/0，不相加冒充独立功能数 |
| Python 回归入口反证 | 10 tests 全部通过 |
| 恢复的部分工程 compile 尝试 | **失败，不是通过**。缺全局类缓存及尚未恢复的资源/模块，记录3710条错误匹配；即使Godot exit0、部分 PROBE OK，统一评估仍拒绝。不能据此判断完整远端工程能编译，也不能声称已证明无新增整合回归 |
| 完整工程 compile / UI / M870 arms / FPS director / reload / verify / ops / buddy | 本轮没有完成有效的完整工程执行，均未验证；旧1732/0、85/0等是 round2 历史，不代表本轮整合构建 |

生产三文件合并后远端 Git blob 与修复输入一致，源码指纹见 manifest.json。只证明内容保留，不是运行时测试。main #85 有独立人物/旧 FPS 测试收口，不借用其成绩，也不把旧804/5重复当作当前实测。

## 试用与可重复验证

完整仓库使用官方 Godot4.7.2。普通游戏启动前设置 CQB_M870_FPS=1；默认开关关闭、默认入口/装备/存档格式不变。独立入口 start-m870-fps-arms-lab.bat。

```bash
# 不依赖模型或完整工程导入，只验真实动作机
python tests/run_m870_action_isolated.py --godot /path/to/Godot
python -m unittest discover -s tests -p test_m870_action_gate.py -v
# 完整资源工程仍须补验，以下不是本轮通过记录
python tests/run_regression.py --godot /path/to/Godot --suites compile m870_action_machine m870_fps_arms fps_director fps_reload fps_reload_v4 ui --output /outside/project/m870-qa
```

LMB开火、RMB瞄准、R逐发装填、J检视、V近战、F通用交互、G/B投掷、1/2/3切枪。总装载6发，非6+1模拟。

## 开放边界与回退

本次是接线/动作机错误/可恢复发布收口，不是最终美术完成。round2 记录的肘部暗褶、检视指尖、持雷近灯偏白和皮肤精确接触未在本轮精修；F仍是通用手势。Windows RTX4060、导出包、真实音频/键鼠手感、完整任务和第三人称/AI/掉落枪未验收。没有制作本轮新画面，也不借用历史视频冒充本轮实机。

禁用 CQB_M870_FPS 可退回旧显示/旧动作时钟；如整合需要撤销，正常 git revert -m 1 PR80 的最终 merge commit，勿reset/force push，保留并行main。最终 merge SHA 以 PR80 的 GitHub merged 记录为准。

原始失败、修后、重复验证、部分工程编译失败及严格 verdicts 同目录。历史动作/画面入口：../round2/README.md。合并不等于全部验收。
