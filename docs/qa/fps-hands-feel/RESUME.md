# FPS hands / reload-feel · 最新恢复索引

工作分支 `feat/fps-hands-feel-20261020`，Draft PR https://github.com/JadeeJacson/cqb-villa-breach/pull/38 。**从CHECKPOINT-4.md开始，不要从早期恢复点重复执行或误认全部完成。**

- 393ec83：冻结拇指接触子门槛、失败基线与7个审计反例测试。
- 294762c：可复用动作曲线与AK专属profile。
- d9de837：Stage-03袖口衍生权重资产、动作/分段节奏接入，原H1/H2/H3通过；动作12395检查和换弹4172检查0失败。
- 最新证据提交：CHECKPOINT-4.md，330帧真实Godot录像轨迹、最终节奏下袖口28样本通过、明确拒收的拇指候选及恢复工具，Python测试现9项通过。

## 尚未做完

1. F1：必须先补虎口/自相交/解剖限位及左手持匣夹具。右候选卷曲且8.22mm超标，左接触子门槛通过但完整F1未验收。rejected文件不是可用动作，运行时仍使用hands_v2握形。
2. F2：收缩修正已接隔离lab，原低模开口/接缝仍需精修，不能只看半径指标。
3. F3：节奏/受力初版已接，实际录像检查12个关键帧，未声称330帧人工全审/最终主观手感通过；无音效。下一轮可逐阶段对比速度/停顿和卡锁发力，再接生产。
4. 未接生产Player/真实库存；Stage-02原资产/view未改。未做Stage-02全量、Windows和生产关卡回归。不合并main。

## 恢复环境

用MCP授权逐文件拉取恢复最小资产；不是全量clone，签名下载URL不得落repo。Godot实际版本4.7.2.stable.official.ed1daf0bf，官方发行包digest已校验。当前运行环境Linux/Compatibility/Mesa llvmpipe/Xvfb，不能代表目标硬件。引擎、隔离project.godot、.godot缓存不提交。

先核对分支最新HEAD及CHECKPOINT-4，不覆盖远端新改动，不force-push。每个可恢复阶段及时提交，不能把仅本地生成/运行当作已推送。
