# 血迹线性2×：本批验收与主线整合

制作人查看初版实际图后要求“扩大一倍左右，另外然后可以推到main”。本批只把墙血/死亡血泊直径乘2：墙0.52–0.96m、池1.4–2.1m；面积约4倍，少量档仍70%，瞬时血滴/数量/伤害不变。放大后支撑格数8/12维持原世界采样间距，而不是降低边缘精度。更大的透明面积与约4倍单次支撑检测成本需目标Windows4060另测，不把本轮通过当性能验收。

## 本批实际回归

Godot4.7.2.stable.official.ed1daf0bf，Linux，真实相关源/测试快照。最终源先完成修正专项与图形检查，再串行跑完整相关回归，避免最终完整回归与软件渲染争用。真实执行的原始日志和SHA见summary.json。

| 套件 | 断言 | 失败 | 引擎错误 | 警告 |
|---|---:|---:|---:|---:|
| import | — | — | 0 | 0 |
| blood | 67 | 0 | 0 | 0 |
| blood_baseline | 4 | 0 | 0 | 0 |
| compile | 66 | 0 | 0 | 0 |
| foundation | 108 | 0 | 0 | 1 |
| ui | 21 | 0 | 0 | 0 |
| buddy | 72 | 0 | 0 | 1 |
| render_layers | 11 | 0 | 0 | 0 |
| verify | 802 | 0 | 0 | 1 |
| ops | 230 | 0 | 0 | 1 |

专项由62增至67：4条新增真实mesh AABB尺寸/少量比例断言，1条窄台阶边界羽化与内部可见性断言；原门边/背面/台阶引用顶点界限、距离/法线/共面容差、预算/RNG/伤害测试保留。原台阶三角形总量比较按新12×12网格实际总量更新，未扩大夹具或误差。羽化67/1中间失败原始日志保留为failure-all-boundary-feather.log：窄支撑全是边界顶点时需要把已经验证的接受三角形按中心细分，不能整片变透明；修后保持边界透明和内部可见，新断言未放宽。runner五个反例（少一项/引擎错误/断言失败/非零退出/缺完成标记）均拒绝，完整67项正例接受。源码新增空白检查及README原CRLF保留通过。

## 本批实画

[实际帧预览](visual-evidence.html)，原始逐帧PNG SHA见frames.json；Godot Forward+ llvmpipe Vulkan，Xvfb，Dummy音频。10个保存返回0、完成标记存在、无引擎错误，全部10帧逐张目检。墙血比同镜位初版大，原图白底不出现；正常地面血泊已能在尸体两侧看见；门正面→开门随动→背面无透印；放大楼梯池被裁在当前支撑顶面；暂停菜单无重叠。08喷血仍是45ms冻结诊断，10隐藏尸体只展示池中心，两者非正常实时画面。不是60FPS证明或全关卡长局验收。

## 已知项与合并边界

初版一次verify802/1的门口2.80秒超时，以及退出音频WAV/playback警告，在上级目录原始失败日志保留。本批尺寸改动没有修复它们；本批回归通过不能关闭根因疑点。

尺寸第一次全套通过（专项66/0），但实画07发现三角形裁剪锯齿，按画面失败保留，不直接放行。补窄带透明羽化，只改保留网格边缘alpha，未加跨面三角形/放宽支撑容差；最终重新全套67/0及实画检查。初次尺寸摘要与07原图SHA/嵌入PNG见failure-stair-edge.html、first-size-summary.json。图形/专项当前通过，不把无警告的单轮升级为全项目无泄漏承诺。Windows4060性能、全资源/LFS、正常主关卡长局/真实音频/连续动态喷血仍未验收。

PR13基于真实main8f70a38，只正常增量提交和merge。用户已明确授权带已知项整合，不再以初版Draft作为待批准状态；不绕过分支保护或强推。GitHub Checks读取403，combined status无结果pending，不称平台CI通过；最终合并状态以PR13为准。上级source-manifest固定为初版07633d7c，本目录source-manifest只记录本批改动内容，不改写历史证据。

## 复现

```sh
python tests/run_regression.py --godot /path/to/godot --suites blood blood_baseline compile foundation ui buddy render_layers verify ops --output ../blood-2x-qa
godot --path . res://scenes/labs/blood_lab.tscn -- --blood-capture=ABSOLUTE_DIRECTORY
```

正常试玩仍是Godot4.7.2打开scenes/labs/blood_lab.tscn按F6；不改F5入口。B换血量、R重置、F开门。生产命中链/设置跟随main代码，不需要从测试场景拷贝。
