# P20 · 正式工程集成恢复与训练验收

日期：2026-10-24。基线 PR56 `dc9c8f50c0b80a625cb5268b86ac8a7810a026e0`。
官方引擎 `4.7.2.stable.official.ed1daf0bf`；同一分支普通追加，不另开 PR、不强推、不改 main。

## 实际修复
1. P19 的七个全局 fixture 类（Player/Enemy/Hostage/Evidence/Door/HUD/Effects）被真实工程扫描，覆盖正式类注册，造成完整导入的编译级故障。P19 隔离绿灯没有发现此问题。`tests/training/.gdignore` 隔离整个替身测试目录；专用临时工程 runner 按显式文件白名单复制脚本，不复制该忽略文件，仍然可运行。保留实际失败导入日志，不改写历史。
2. 回归入口增加 class_name 重名预检，尊重目录 `.gdignore`，在启动引擎前拒绝污染。七个 Python 回归覆盖重名反例、忽略子树、相邻目录不误忽略、注释、非脚本、生成缓存和实际仓库边界。移除隔离边界时实际检出七组重名，加回后零组；详见原始 JSON。
3. 真实 FPS 导演测试一处动态 Dictionary 链上的 `:=` 无法推断类型，使导演/FX/受伤三个套件错误或超时。改为显式 Node，不改变断言；加入编译探针，避免下一次只跑 78 项探针而漏检。
4. 原生音频结构测试直接 quit 遗留 12 个 WAV/Playback 对象。复用现有生产 AudioManager.request_quit/drain，200 项不删，最终零泄漏警告。生产音频代码不改。
5. 新增正式训练端到端：真实 Player、真实输入事件、实际姿态插值/夜视/SpotLight；长按和切换设置各跑七步，暂停/继续/跳过/清理/不计生涯。共 33 项，不是替身 actor、不直接赋完成状态。接入 round2 统一守门入口。

## 本轮实测（分组，不宣称一次全默认套件全绿）
- 最终 import：exit0，无引擎错误；正式 compile 80/0、UI22/0、harness31/0、foundation110/0、mission_launch57/0、fps_feel200/0，均零错误/警告。
- legacy 指定几何综合 verify820/0、ops230/0、buddy72/0：均零错误/警告。明确 legacy 夹具，不充当正式整栋别墅通关。
- 正式整栋四模式构建/任务81/0、失败重试/菜单正式流程12/0、真实死亡回放255/0、原正式六步训练27/0、新真实战术训练33/0，均零错误/警告。战术33在新用户目录再次独立通过；原隔离 progress78/adapter23亦通过。
- 武器分组覆盖状态218、pose62、手动作849、refiner30、reload4172、V4 reload4172、action_motion14646、motion_clock83、feel200、GDQuest47、blood67/baseline4；最终导演104、FX76、受伤54均0失败/0引擎错误。导演保留一条明确注入 `boom` 的视图装配失败警告，是故障回退反例，不隐去，也不声称这组零警告。
- Python 根目录单测25通过。raw/保留首次红样本、缺资源中间失败、测试驾驶错误、最终/独立复验、源码指纹和门禁摘要；旧失败不是生产最终结果。
- 下载恢复依赖按远端 Git blob 核验，运行依赖闭包不是完整 Git checkout。期间缺 hold/wardrobe、AK/optic、既有 reload gates、别墅 batch1 等资源的失败均保留；补回仓库原件而非删断言、放宽门槛或加伪造资源。

## 仍未关闭，不能标所有阶段完成
- 当前 main 已更新到 `6c296ae13b35400ec4cbefc36452c12fbab6bb71`（合入旅舍线等并行成果）。本轮未合并当前 main、未取得合并态回归；不能覆盖商场/北仓/旅舍/人物/武器并行成果。
- 真实骨架回放采集 62 样本均值11616.5μs、峰29068μs（含原型创建/共享CPU）；未达到0.3ms。仍默认关闭，不对不同运行环境作优化因果结论。独立生产文件/整局写盘/全拓扑/声画未结。
- 全战术/全模式教学、参考人物目标造型及真实画面连续路线、真实听感/手感、Windows4060、陌生玩家盲测仍需完成。
- 官方 Windows 模板归档 SHA512 已按官方清单验证，仅解出 x86_64 release/debug；**无本轮发布包**。发布脚本按原规则拒绝“文本恢复目录不是真实完整干净 Git checkout”，原始 manifest 保留。未造本地历史、未降低发布前置门槛。
- 原生图形尝试及最终状态见 raw/native-render；软件渲染不等于目标 Windows 硬件验收。没有拿截图缺失/超时称为画面通过。

## 重现
- `python -m unittest discover -s tests -p 'test_*.py'`
- `python tests/run_regression.py --godot <4.7.2> --suites compile ui harness_contract foundation mission_launch fps_feel --output <源码外新目录>`
- `python tests/run_regression.py --godot <4.7.2> --suites verify ops buddy --output <源码外新目录>`
- `python tests/run_villa_round2.py --godot <4.7.2> --output <源码外新目录> --suites verify_full_mission verify_formal_flow verify_live_replay verify_training_flow verify_training_tactics_live`
- `python tests/training/run_tactics_isolated.py --godot <4.7.2> --output <源码外新目录>`

普通 revert 本片即可回退；不影响 P19 生产训练实现或默认关闭的回放开关。但去掉 `.gdignore` 会重新引入已确认的全局类污染，不建议独立撤掉这一边界。
