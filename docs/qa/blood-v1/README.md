# 血迹 V1 初版验收记录

> 本页及同目录release日志、frames/source-manifest均冻结于初版候选07633d7c；不冒充放大后的最新证据。制作人随后要求墙血/血泊线性×2并明确授权正常合main，最新尺寸、逐帧检查及回归见 [size-2x](size-2x/README.md)。原失败和未关闭项保留，合并不等于根因已修复。

基线 main `8f70a38ce6b0af07b50ea52abe759e0d689210e1`。Godot `4.7.2.stable.official.ed1daf0bf`，Linux，headless物理/断言；画面用Xvfb91、Vulkan Forward+ llvmpipe，Dummy音频。只下载相关真实源/测试/字体，不是完整资源/LFS克隆。主入口与并行资产未改。

## 最新冻结源回归（原始日志随附）

| 套件 | 断言 | 失败 | 引擎错误 | 警告 | 结果 |
|---|---:|---:|---:|---:|---|
| import | — | — | 0 | 0 | PASS |
| blood | 62 | 0 | 0 | 1 | PASS |
| blood_baseline | 4 | 0 | 0 | 0 | PASS |
| compile | 66 | 0 | 0 | 0 | PASS |
| foundation | 108 | 0 | 0 | 1 | PASS |
| ui | 21 | 0 | 0 | 0 | PASS |
| buddy | 72 | 0 | 0 | 0 | PASS |
| render_layers | 11 | 0 | 0 | 0 | PASS |
| verify | 802 | 0 | 0 | 1 | PASS |
| ops | 230 | 0 | 0 | 1 | PASS |

`release-summary.json`含每条日志SHA256。计数不是测试覆盖率。blood=62包括真实Player/Buddy命中、霰弹逐弹丸扣血但一次视觉、低致命无血、关闭不改伤害、死亡位置/悬空/楼层/门背/门边/台阶/斜坡/硬预算/清理/无效向量、RNG及真实暂停按钮/配置。blood_baseline=4检查旧死亡缺陷和重复死亡不重复生成。compile=66只代表所列脚本可加载。

### 必须保留的失败与边界

1. `baseline-old-blood.log`原始3断言2失败：旧血泊在脚下与无支撑悬空。新版本后加一条重复死亡检查变4项，不能把原始基线说成4项。
2. 最初测试含非法类型断言导致Parse错误（failure-parse）；修正仪器。56项第一次有1项全局RNG失败：真实GPUParticles3D构造消耗RNG，独立复现见rng-diagnosis，改为自有网格。
3. 一轮56/0仍有5条引擎失效对象转型错误（failure-freed-cast），按失败处理；先验证实例再转型修正，不因绿断言忽略引擎错误。
4. 首次显示依赖失败；后运行发现缺原图标和贴花背面剔除，画面墙/地无血（failure-invisible-stamps）。恢复真实图标（不纳入修改），网格面改顺时针。最新10帧渲染无引擎错误，不沿用旧失败帧冒称完成。
5. 较早全量verify=802/1，门前想走却不动2.80秒，既有门槛2.5秒；完整日志failure-navigation-verify保留。随后基线隔离802/0、候选隔离802/0，最新回归见上表。不能证明偶发失败的根因，不以重跑通过关闭；不把并发软件渲染负载说成已证实原因，不改AI或放宽门槛。该疑点与目标机试玩仍为合并前跟进项。
6. 退出ObjectDB音频警告如实保留。专项新增真实UI按钮后偶有2个WAV/playback实例退出泄漏；verbose诊断见blood-audio-leak-diagnostic。AudioManager.stop_all并不能保证本机所有情况下无警告。没有改音频系统掩盖问题，不能称zero-warning。

## 实画检查

[自包含实际帧预览](visual-evidence.html)，原始PNG哈希与逐帧观察见frames.json。10帧逐张检查，其中06与前轮字节一致，其余重新看最终帧。01/02血泊位于尸体下大部分被遮挡，10隐藏尸体只为证实中心正确；不把它当正常游戏效果。08喷血仅少数极小暗红点，标明45ms冻结诊断，未验收连续动态视觉。墙近景无白底、门正面可见/开门随动/背面不透印、楼梯不跨面、UI无遮挡。纹理导出再导入字节完全相同。

最终图形过程render-release.log无错误，所有保存返回0。没有实时60FPS、Windows4060、真实音频、完整资源关卡长局、曲面/任意饰面、V2/布娃娃或全游戏完成承诺。构建工具函数5个负例（缺完成标记/少一项/引擎错误/失败断言/非零退出）均拒绝，完整正例接受；没有替换现有门槛。

## 复现

实现/入口和范围见 ../../BLOOD-V1-2026-10-15.md。使用干净Godot4.7.2导入后执行所列run_regression命令；输出目录在项目之外，runner为每轮独立存档，不提交用户配置。自动截图增加 `-- --blood-capture=ABSOLUTE_DIRECTORY`。截图不是录像，AI/时间相关测试具有非确定风险，保留每轮全部日志后再分析。
