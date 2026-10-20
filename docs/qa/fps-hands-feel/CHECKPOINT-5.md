# 恢复点 5 · 左手护木包握 + 增强平滑动作预览

按本轮用户反馈：左掌包握更自然贴合；持枪与插拔弹匣有平滑配合运动，幅度先做大以便评审。这是当前Draft PR #38的隔离lab预览，不是生产集成或COD实现复刻。

## 左手

新增hands_v3/grip_shapes.json，保留原hands_v2。只改grip_L的拇指/小指6个局部旋转，其它手指、右手、持匣shape、standoff、骨架rest/骨长/缩放均未改。掌心原有接触位置保持，不把整只手硬平移进枪里。拇指收拢贴向护木；小指在输入姿态每个局部轴±12°内作坐标下降搜索，以命名WoodLowerHandguard/WoodUpperHandguard为目标，再用完整武器几何拒收超过3mm穿入的候选。

上一恢复点的“左右候选整体拒收”仍是有效历史。这里仅采用原左侧解为预览起点并独立复验，绝不采用右侧卷曲候选或宣称完整F1通过。虎口拓扑、手部自相交和全面解剖限位尚未得到完整证明，仍是美术/后续验收项。

## 平滑运动算法 / 低耦合

- 通用Motion增加有限时窗解析阻尼振荡：平滑起振 × 指数衰减 × 正弦 × 平滑收尾，首尾值与斜率为零，避免逐帧随机数/欧拉积分抖动。
- AK独立配置：原事件反作用增益3倍，在解锁/拔出/挂钩/卡锁后叠加短暂衰减回摆。
- 持枪为绝对真实秒数驱动的多频连续低频运动，0.5s平滑起动；不是随reload_t清零的假待机抖动。开镜强度12%，换弹时待机分量降至40%。角色相机不被此层摇晃。
- 枪身组合变换先算，手部IK后求解，不单独摇手。motion_clock在marker跨越时采样精确子时刻，低帧率不把整帧末尾时刻错误用于中途事件；取消时动作倒放而持枪时钟仍向前，暂停冻结、reset清零。
- motion_strength=1.0为本轮偏明显预览，0关、0.55克制版；lab可按 [ / ] 调节0..2，0关闭、9恢复1.0。最大2倍是调参范围，不代表每个强度都已完成视觉验收。
- 旧通用曲线单测的3mm/1°是原作者幅度护栏，并非冻结碰撞门槛。本轮按用户要求改成预先声明的预览护栏12mm/3°；实际反作用采样峰值约7.056mm/1.431°，持枪约3.462mm/1.172°。原H1/H2/H3与换弹几何门槛不变。

## 本轮验证 / 证据入口

- Python10项：包括只改左手6旋转的资产边界保护。
- 通用动作/持枪曲线14646检查；新增view时钟83检查（实际1/4/10/20/30/60/144Hz分步、精确marker真实时刻、暂停、负dt、取消恢复）；原换弹回归4172检查，均0失败。
- 最终hip/mid/ADS原H1/H2/H3完整表面审计，见preview-hand-gates.json及完整报告。右手拇指旧问题继续保留，专用thumb报告整体仍失败，不篡改为全通过；左侧单独3静态+8动态持枪样本接触子门槛通过。
- 命名护木独立检查与小指试算见preview-named-contact.json / preview-pinky-refinement.json。小指尖最小间隙从7.183mm缩至约2.577mm；不是整块指腹零间隙证明。
- 最终左手近景实际渲染20张，人工查看ADS内侧/ADS上视/hip上视3图。袖口原低模开口与接缝未在本轮精修。
- 最终15秒/450帧/30Hz实际引擎录像：先持枪3秒 → 完整换弹 → ADS → 消耗1发 → 再换弹并中途取消。视频为会话附件，无音轨；轨迹/源码与视频hash/关键帧检查列表见preview-capture-summary.json / preview-capture.json。
- 环境Godot4.7.2.stable.official.ed1daf0bf、Compatibility/Mesa llvmpipe；VSync驱动warning单列。不是Windows、生产关卡、目标硬件帧率或完整主观手感验收。未合并main。

## 运行 / 复现

```sh
godot --path . res://scenes/labs/fps_ak_reload_lab.tscn
# R换弹，RMB开镜，[ / ]调强度，0关，9预览默认，X取消。
godot --headless --audio-driver Dummy --path . --script res://tests/verify_fps_action_motion.gd
godot --headless --audio-driver Dummy --path . --script res://tests/verify_fps_motion_clock.gd
godot --headless --audio-driver Dummy --path . --script res://tests/verify_fps_reload.gd
python -m unittest discover -s tests/tools -p 'test_*.py'
CQB_RELOAD_CAPTURE_DIR=/absolute/frames CQB_RELOAD_CAPTURE_FPS=30 CQB_RELOAD_CAPTURE_SCRIPT=feel godot --audio-driver Dummy --path . res://scenes/labs/fps_ak_reload_lab.tscn
ffmpeg -framerate 30 -i /absolute/frames/frame-%04d.png -c:v libx264 -crf 20 -pix_fmt yuv420p -movflags +faststart /absolute/AK-left-grip-smooth-motion-preview.mp4
```

离线小指可复现：先compose_thumb_shapes.py从原hands_v2及rejected-solve-L-collision.json生成仅左拇指中间shape；用thumb_candidate_view.gd + CQB_THUMB_SHAPES导出该输入的ADS dump，再运行refine_support_pinky.py DUMP INPUT_SHAPES OUTPUT_SHAPES REPORT。不可用已经包含小指修正的dump重复叠加。
