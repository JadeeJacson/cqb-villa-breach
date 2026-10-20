# FPS hands / reload-feel · 最新恢复索引

工作分支 `feat/fps-hands-feel-20261020`，Draft PR https://github.com/JadeeJacson/cqb-villa-breach/pull/38 。**从CHECKPOINT-5.md开始；CHECKPOINT-4是上轮拒收候选的历史，不是本轮预览最新状态。**

## 当前状态

- 用户追加要求左手护木更自然贴合、持枪/插拔有平滑配合运动，幅度先加大以便看效果。
- 本轮lab采用独立hands_v3握形：仅左手拇指/小指6旋转，掌心接触位置/右手/持匣shape/骨架rest/缩放不变。旧左右候选中只取左侧解作预览起点，再有限小指搜索与独立QA；旧右侧卷曲候选仍未采用。
- 通用解析阻尼振荡 + AK专属3倍事件反作用 + 多频低频持枪运动；真实秒数与reload_t分开，marker子步采样。默认motion_strength=1为偏明显预览，[ / ]调强度、0关、9恢复预览。开镜待机分量降至12%。
- Python10项、动作14646检查、view时钟83检查、原换弹4172检查均通过；原H1/H2/H3门槛12项全过。右手拇指旧问题未处理，所以专用thumb完整报告仍保留右侧失败，左侧3静态与8持枪样本接触子门槛通过。
- 最终15秒450帧真实引擎预览，含持枪、完整换弹、ADS、消耗/再换弹/取消，查阅preview-capture*.json及本轮视频附件。已看12关键帧与3左手近景，不冒充全部逐帧人工审。

## 未完成边界

完整F1（右手、虎口、自相交/解剖限位）未验收完成；本轮左手为可调预览而非全美术定稿。袖口收缩已修，但原低模开口/接缝尚未精修。无音效，未接生产Player/真实库存，未做Stage-02全量、Windows、生产关卡/目标硬件回归，不合并main。

## 历史恢复点

- 393ec83：拇指专用门槛/失败基线；294762c：通用受力与AK配置。
- d9de837：袖口衍生资产和第一版节奏接入；bf1c5a5：上轮实际录像、拒收候选/恢复工具。
- 本轮提交：见CHECKPOINT-5，覆盖当前左手包握与增强平滑运动预览，勿从旧恢复点覆盖新改动。

环境：逐文件恢复的最小第一人称工程，不是全量clone。Godot4.7.2.stable.official.ed1daf0bf，Linux Compatibility/Mesa llvmpipe/Xvfb。官方引擎digest已校验；隔离project.godot、引擎、缓存不提交，签名下载URL不入库。先核对远端HEAD，只做范围内修改，不force-push；阶段及时远端保存。
