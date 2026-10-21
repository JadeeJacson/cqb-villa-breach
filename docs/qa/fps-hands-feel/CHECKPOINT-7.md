# 恢复点 7 · 拇指搭上沿、上导轨后端入下沿

用户新边界：拇指只到护木上沿，不再追求完全包绕；腰射画面下边缘能看到上导轨靠玩家端，枪指向屏幕中心略下方。此次只收敛这两项，不重做掌骨/其它四指或原换弹曲线。

## 已实施

- 相对7f545c7，仅改grip_L的finger1-1.L、finger1-2.L、finger1-3.L三个局部旋转。四掌骨、腕部support_grip.json、其余手指、grip_R、mag_L、standoff和所有glTF/rest/骨长/缩放均保留。边界hash见thumb-edge-boundary.json，测试会拒绝越界改动。
- 离线两链段解析到达：从明确的干净reference和较克制的旧作者拇指开始；指端沿护木前向，不跨到另一侧。最终目标枪坐标(-.031,.094,-.273)m，pole(-.04,.095,-.235)m。
- 混合蒙皮会让拇指骨影响部分dominant=wrist顶点，因此“只查拇指不穿”仍会漏掉掌部穿入。近侧pole的早期候选拇指净空，但掌部3.53mm穿入被原3mm门槛拒绝；没有改门槛。使用根节绕自身长轴30°的离线补偿、下一节反向补偿，保持下游姿态/关节位置，不移动掌根、不改权重，最终仍单独复验整手/掌根和拇指。
- 旋转delta一律由干净reference和绝对目标重建，不从已叠加握形的结果继续叠加。thumb-edge-authoring.json是最终权威作者输入/输出；工具pose_thumb_to_edge.py只在作者阶段运行，游戏每帧没有这类求解或网格查询。

## 构图（Stage03腰射专用）

fps_ak_presentation.gd：腰射原点(.045,-.15072,-.12)m、绕X俯仰-.02rad。ADS仍精确回到Stage02原端点；世界/武器相机FOV仍75°，无模型缩放、无世界视角偏转，无射击/弹道修改。

真实Camera3D在1280×720投影，归一化原点为左上：

- 上导轨spine靠玩家端：(0.7227,0.9196)，可在下沿看到后端，非把枪托当导轨后端。
- 最后齿块：(0.7030,0.8475)。
- 前端参考瞄点：(0.5267,0.5745)。
- 枪管方向的远处投影：(0.5000,0.5130)，略低于屏幕中心。方向投影不是近处枪口位置或实际射击命中点；枪口位置另列在framing.json。

投影不能替代可见性检查；已看真实无HUD截图。互动实验场将底部说明移到顶部，避免黑底遮住导轨尾端。静态截图工具只隐藏HUD，不改相机、裁图或姿态。

## 最终数值结果

- Python22项；支持握形/构图1755检查；换弹4172；时钟83；动作曲线14646，均0失败。
- 原H1/H2/H3共12项全通过；hip/mid/ADS左手最大穿入约2.64mm，>1mm顶点10个；右手维持约1mm。
- 固定掌根3点中位数约3.32mm、掌心9点中位数约5.41mm；三个状态的heel/centre/palm-pen门槛均通过。不是整掌皮肤零间隙。
- 实际ADS指端质心约(-.03091,.09385,-.27282)m；指端最靠内的X仍为-.01708m，没有跨过枪中线去完全包绕。拇指最大穿入约0.60mm、>1mm顶点0；指端与真实木护木最近约0.025mm。该最近点值只证明局部触及，不证明整片指腹贴合；整手、掌根检查另做。
- 新上沿检查只补充此次“不跨侧”边界，不覆盖/放宽原手部和掌根门槛。负例包含跨侧和指端悬空。

## 真实渲染与当前验收边界

交付：真实静态腰射图、手部近景、3.6秒/108帧固定步长30fps完整战术换弹短片；实际材质/皮肤引擎画面，不是示意图。短片保留默认1.0x平滑运动，0个IK/请求失败，库存总数73保持；片段末回到新持枪姿势。录制帧率不表示目标硬件性能。二次绘制同一状态等待蒙皮同步的原机制不改。

本轮构图与拇指朝向作为**待用户确认预览**，不是完整F1美术验收。近景仍见低模手套/掌部折面、原有其它手指的解剖/自相交问题和袖口锯齿开口；未用“骨骼多了就解决”或距离通过掩盖这些问题。未新增骨骼、权重或corrective形变。若继续精修，应保留本轮构图/搭沿边界，单独处理局部蒙皮和关节限位，不重新追求跨侧包绕。

短片只覆盖战术换弹，取消/ADS不变量由功能测试覆盖，不冒充新完整实机战斗录像。无音效、未接生产Player/真实库存、无Windows/目标硬件/全量场景回归。Draft PR #38不合并main。

## 复现

在工程根目录运行，Godot4.7.2.stable.official.ed1daf0bf：

```sh
python -m unittest discover -s tests/tools -p 'test_*.py'
godot --headless --audio-driver Dummy --path . --script res://tests/verify_fps_support_profile.gd
godot --headless --audio-driver Dummy --path . --script res://tests/verify_fps_reload.gd
godot --headless --audio-driver Dummy --path . --script res://tests/verify_fps_motion_clock.gd
godot --headless --audio-driver Dummy --path . --script res://tests/verify_fps_action_motion.gd
CQB_SUPPORT_REVIEW_OUT=/absolute/static godot --audio-driver Dummy --path . --script res://tools/fps/render_support_review.gd
CQB_SURFACE_OUT=/absolute/dump CQB_SURFACE_VIEW=res://scripts/fps/ak/fps_ak_reload_view.gd CQB_SURFACE_MODE=ads godot --headless --audio-driver Dummy --path . --script res://tools/fps/dump_hand_surface.gd
python tools/fps/audit_hand_surface.py /absolute/dump /absolute/surface.json hip,mid,ads
python tools/fps/evaluate_stage3_hands.py docs/qa/fps-hands-reload/gates.json /absolute/surface.json /absolute/hand-gates.json
python tools/fps/audit_support_palm.py /absolute/dump /absolute/palm.json
python tools/fps/audit_thumb_edge.py /absolute/dump /absolute/thumb-edge.json
CQB_RELOAD_CAPTURE_DIR=/absolute/video-frames CQB_RELOAD_CAPTURE_SCRIPT=reload CQB_RELOAD_CAPTURE_FPS=30 godot --audio-driver Dummy --path . res://scenes/labs/fps_ak_reload_lab.tscn
```

作者工具默认世界ADS原点只适用于该隔离实验场，若换工程/坐标系必须显式传--weapon-origin，不能从已变形手部推断。普通运行不需要重新求解；已有最终grip_shapes.json和作者fixture可直接恢复。报告均为thumb-edge-前缀；heel-、preview-报告仅是历史，不混作当前证据。图/视频仅随会话交付，仓库报告记录hash，不声称图像二进制已入库。
