# FPS hands / reload-feel · 最新恢复索引

工作分支 `feat/fps-hands-feel-20261020`，Draft PR https://github.com/JadeeJacson/cqb-villa-breach/pull/38 。**从CHECKPOINT-6.md开始；CHECKPOINT-5为用户明确拒收的历史预览，不能当成当前视觉验收。**

## 当前状态

- 用户要求掌根真正贴护木，并按提供的COD截图调整视角。本轮先静态评审，关闭运动看接触，不把旧“整掌最近点”判定当成掌根通过。
- 现有4根掌骨可用于塑造掌面；新增AK独立support_grip.json和Stage-03 presentation，重校准左腕位置/方向、四掌骨和五指。右手/持匣shape、旧资产/Stage-02、rest/骨长/缩放不改；ADS端点保持。
- 新增固定掌根3点/掌心9点与原始手套网格hash校验、负例测试。heel-前缀报告属于本轮；preview-报告仅属于上轮。实际静态图在会话附件。
- 数值检查已通过，但最终近景人工拒收：手指相交与明显折面，F1未完成，不得把该候选当自然握形定稿；见heel-review.json和CHECKPOINT-6。下一步优先作者握形/蒙皮/自碰撞约束，勿继续只追最小距离。
- 旧平滑动作代码保留。本轮不冒充新的完整动态视觉验收；静态方向待用户确认。

## 未完成边界

完整F1（右手、虎口、自相交/解剖限位）未验收完成；本轮左手为待确认静态候选而非全美术定稿。袖口收缩已修，但原低模开口/接缝尚未精修。无音效，未接生产Player/真实库存，未做Stage-02全量、Windows、生产关卡/目标硬件回归，不合并main。

## 历史恢复点

- 393ec83：拇指专用门槛/失败基线；294762c：通用受力与AK配置。
- d9de837：袖口衍生资产和第一版节奏接入；bf1c5a5：上轮实际录像、拒收候选/恢复工具。
- 本轮提交：见CHECKPOINT-6，覆盖当前左手包握与增强平滑运动预览，勿从旧恢复点覆盖新改动。

环境：逐文件恢复的最小第一人称工程，不是全量clone。Godot4.7.2.stable.official.ed1daf0bf，Linux Compatibility/Mesa llvmpipe/Xvfb。官方引擎digest已校验；隔离project.godot、引擎、缓存不提交，签名下载URL不入库。先核对远端HEAD，只做范围内修改，不force-push；阶段及时远端保存。
