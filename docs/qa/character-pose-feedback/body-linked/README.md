# 全身支撑联动探头 · 制作人反馈修正

## 修正原因与范围
起点 PR36 / fe05274964d19f25b033ca5b958f38a306de9d5e。上一版胯支点上身位移被制作人否决：腰部显著拉长。实际骨链是 pelvis→spine05→04→03→02→01，spine01 是上胸，不是腰。旧实现改动 spine01 局部位置，分离胸腹；此前“orbit hip”断言验证了错误设计，现明确废止，不沿用旧22/0为观感通过。

本片取消上胸位置偏移：骨盆7°，五节脊柱5/6/6/6/5°，总侧倾35°。只转关节，不改脊柱局部位移、缩放、骨长或rest。骨盆轻微反向平衡25mm、下沉25mm、后坐12mm；髋膝踝双骨求解保留双脚原位置与朝向，胸肩、头、双手和枪随上身整体。实际 Enemy/Buddy 与作者clip共用入口；端口、Hitboxes和枪口仍在最终姿态后同步。输入改为临界阻尼响应，连续进入、回收和换侧，不再用恒速硬起停。保留原收腿/低右肘参数，不改AI、地图、伤害、碰撞胶囊或世界速度。

## 本轮实测
- Godot4.7.2.stable.official.ed1daf0bf。新姿态68项先在旧实现失败16项(exit16)，新实现68/0(exit0)；站/蹲、双向/零输入覆盖无关节位移、无缩放、五节分摊、骨盆参与、足底位置/朝向、头部有效探出和上身总转角。
- 新实际适配器连续测试50/0(exit0)。Buddy/Enemy × 站/蹲各216帧：左探→直接右探→回正，共864个60Hz实际更新样本；脊柱局部位置误差0，最大双脚漂移约1.398mm，保留3cm双手握持门槛；30/60/120Hz响应一致。另有回收速度归零、游戏Body不移动等检查，不把50项说成50个完整任务。
- 连续测试初轮50/2：站姿足朝向与固定时刻比较时含原idle动画约0.00526rad自然变化。改为同clip时间/姿态的无探头真实角色对照；原0.002rad门槛未放宽，修正后50/0。初轮日志保留，不抹失败。
- 原角色专项本轮124/0(exit0)。导入退出0，无引擎错误。
- 历史主回归必须使用 --legacy-villa：verify803/1（唯一门口阻塞2.85s，未关闭）；ops230/0（退出有1条ObjectDB清理warning）、UI21/0、Buddy72/0；全套结果仍FAIL，禁止合main。正确夹具这四套无引擎错误。
- 首轮误用默认新地图跑历史回归：verify616/39且有1处旧夹具PLAYER_ENTRY脚本错误；ops2/2、UI21/0、Buddy72/3。不是完整有效历史地图覆盖，不当作本片新增39个角色缺陷，也不隐去这次失败。原始日志在 regression-wrong-fixture/，正确重跑在 regression-legacy/。

## 真实画面与边界
录制实际 Enemy/Buddy，受控输入，260帧/12fps/21.67秒，退出0，软件渲染耗时约95秒。正面与斜侧面各包含站姿左/右、蹲姿左/右的中立→进入/保持→回收。八个保持姿态及中立/三组回收帧逐张查看，腰线连续、无上一版明显胸腹拉开，髋膝有支撑配合；放大GIF正面/斜侧面也检查了人物与文字没有裁切/重叠。逐图结论及SHA见 visual-review.json，不冒称人类逐帧看完260帧或实时键鼠验收。

初轮两次捕获因显示依赖缺失失败；补装Xvfb/libXcursor等后录制成功，失败日志保留。图形是Linux llvmpipe/Compatibility/Dummy音频；VSync warning保留。不是Windows/RTX4060性能或自主AI任务验收。仍是现有样板人物，脸、衣服、装备接缝、完整武器/近墙动作没有因此变成最终美术通过；此轮只修探头联动，供制作人看效果。

## 恢复与复现
- 源码检查点350cc16a966ac7e865988e0bdca9edefb0471315；连续测试检查点a2f125f2597f6efd9e7351727858020b5a4a8c61；录像检查点e5f3fdb2c759b17f6ccb8ea570e92342fb237dff。源码目录远端git-blob与本地逐字一致；source-fingerprints.json记录本轮源文件指纹。仅普通增量推送，未强推或并main。
- `godot --headless --path . res://tests/character_gameplay/pose_feedback.tscn`
- `godot --headless --path . res://tests/character_gameplay/lean_linkage.tscn`
- `godot --headless --path . res://tests/character_gameplay/verify.tscn`
- `python tests/run_regression.py --godot /path/to/Godot4.7.2 --suites verify ops ui buddy --legacy-villa --output /outside/project/qa`
- `godot --path . res://tests/character_gameplay/lean_preview.tscn` 显示实际预览；离线录像加 `--rendering-method gl_compatibility --audio-driver Dummy --fixed-fps 12 --write-movie /outside/project/lean.avi`。
- recording.json 的 mp4_base64 解码成 body-linked.mp4，核对mp4_sha256；这是完整未裁的实录。GIF是同源画面的放大裁切，不重新生成动作；captions.ass保存交付字幕。录像二进制不依赖沙箱长期存活。
- 远端文件只读内容与真实SHA可核验；未获得匿名Git API父链读取权限（HTTP404），不声称独立读取过父链。PR仍Draft，旧门阻塞需要单独定位，不能用此次动画修正宣布解决。
