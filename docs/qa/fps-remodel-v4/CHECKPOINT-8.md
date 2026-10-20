# Checkpoint 8 — 独立第一人称 V4 基础重建、拇指避让与右移构图

分支 `feat/fps-hands-feel-20261020`，Draft PR #38。第一人称新模型已单独提交为 `4d66a5db457e8744d2fed890c27b9e2faa9b8c2e`；后续配置与证据在同分支。未合并 main。

## 范围与实现

本轮按用户要求重建整个第一人称手臂衣服和手套，不是再细分旧手套或只换贴图。

- 新目录 `assets/fps/ak/hands_v4`：双手各 4,000 三角形，双袖各 3,000 三角形。掌面、鱼际、腕套与十五段指节体积重新采样/重网格化，蒙皮权重重新计算，旧网格的顶点/索引/权重不复用。双手均为单一闭合连通网格。
- 保留现有 FPS 骨架、逆绑定矩阵和原动画 accessor 字节，未改变骨长或缩放。`test_v4_assets.py`检查节点、绑定和动画一致性。新 `fps_ak_v4_view.gd`继承原换弹行为，只替换 FPS 资产/握形/材质。只有隔离换弹实验场切换到 V4；旧 Stage02/旧 v3 和第三人称资产不修改。本工作区是最小 FPS 工程，**没有进行第三人称全场景运行回归**。
- 材质：原创程序化织物/皮革纹理、法线、粗糙度，袖口罗纹、缝线和折皱、手背分区。128px 可平铺细节图以文本嵌入，不是照片扫描或已完成写实美术。
- 袖口采用折回的三圈环形折边；最后55mm随前臂 rigid frame，不随腕关节扭成糖纸；手套腕套在袖口内侧由前臂向手腕渐变蒙皮。袖口之外并没有隐藏或删除手臂网格。

## 握形

旧掌骨补偿不适配新拓扑：移除 V4 的 grip_L 四掌骨补偿，保留近侧上沿左拇指。右拇指重新旋转式两段求解，在机匣近侧避让；不采用穿过机匣的反侧包握候选。另修正左食指末节、左无名指中节、右中指末节。旧 v3 握形不变。

拒收过两类候选：右拇指虽不与手指交叉但穿机匣20.6mm；以及避开枪体却穿掌的反侧候选。它们不在最终握形中。新 `support_grip.json`只继承腕部刚体目标，删除旧网格顶点区域及其拟合结论，旧 palm/thumb 顶点编号不能套用到 V4。

## 构图

以**靠玩家的上导轨尾端**为参考，1280宽画面从归一化 x=0.722736 移到 x=0.847737，即约160px = 屏宽1/8。同步偏航0.046586296rad，枪管方向远点为屏幕(0.482912,0.513048)，仍在中心略下。不是整把枪所有点等量平移；偏航后各点投影不同。FOV75、ADS端点、世界相机与武器尺寸不变。原默认平滑运动保留。

## 已验证

- Python工具测试29项通过，包括新网格闭合/连通、权重、骨架/绑定/动画保留及交叉三角形负例。
- 新 V4 功能换弹4172项、原纯运动曲线14646项通过，未放宽门槛。干净隔离工程导入/运行均零错误零警告，提前入匣负例按预期产生5项失败并被拒绝。隔离工具最初遗漏已有运动模块，已补齐`accept_fps_reload.py`的` scripts/fps/motion`复制依赖后，在新目录完整重跑通过。
- 腰射/中间/ADS三个实际蒙皮采样：拇指对其它手指及非相邻掌面均未检出非共面三角形交叉。
- 换弹14个固定采样点，同项检查均未检出交叉。**不是逐帧全部自碰撞证明**；该检查也不覆盖所有指间对、完整包含、共面擦碰或所有解剖限制。
- 原H1/H2/H3共12个门槛通过：右手最大穿入1.12mm、1个顶点超过1mm；左手最大2.92mm、10个顶点超过1mm。门槛仍为最大3mm、最多40顶点，**这不是零穿插**。左掌最小间隙2.26mm；左四指和右中/无名指满足原接触数门槛。
- 换弹袖口H3最小半径比0.99278，原门槛0.70。它说明径向未塌缩，不代表袖口接缝美术已完成。
- 实际Godot录制3.6秒、108帧、30fps：默认1.0x运动，0个IK/请求失败，库存总数73。MP4使用全部实际帧，无绘制替身、补帧或插值；录制fps不代表目标硬件性能。沿用同状态额外一帧绘制等待蒙皮同步的机制。

最终证据：`hand-surface.json`、`hand-gates.json`、`hold-self.json`、`reload-self.json`、`reload-cuff.json`、`reload-functional.json`、`framing.json`、`capture-summary.json`、`review.json`。图片/视频为会话附件，不提交二进制。

## 不应称为完成的部分

这是**独立新资产的基础重建与构图阶段版，不是完整写实美术定稿**。近景仍见掌面/指关节体积不自然、手套轮廓偏圆管、布料折皱偏规则，右腕外侧在部分角度仍有袖口/腕套衔接缺口。右拇指为近侧避让姿态，尚不是自然反侧包握；后续应重新做局部拓扑/权重或有约束的修形，不通过降低门槛、换掉近景或距离合格来掩盖。

本轮全枪表面H1/H2检查覆盖三个持枪采样；换弹14采样新增的是拇指自交与袖口检查，**不声称14采样整手对枪/弹匣表面已全通过**。持匣姿态仍沿用原作者层，应独立精修。无音效，未接生产Player/真实库存，无Windows、目标硬件、全量生产场景回归。保持Draft，不合并main。

## 复现

固定Godot 4.7.2.stable.official.ed1daf0bf；离线作者依赖见 `tools/fps/requirements-v4.txt`，不属于Godot运行依赖。

```sh
python -m unittest discover -s tests/tools -p 'test_*.py'
CQB_FPS_RELOAD_VIEW=res://scripts/fps/ak/fps_ak_v4_view.gd CQB_FPS_RELOAD_REPORT=/tmp/v4-functional.json Godot --headless --path . --script res://tests/verify_fps_reload.gd
CQB_SURFACE_OUT=/tmp/v4-hold CQB_SURFACE_VIEW=res://scripts/fps/ak/fps_ak_v4_view.gd CQB_SURFACE_MODE=ads Godot --headless --path . --script res://tools/fps/dump_hand_surface.gd
python tools/fps/audit_v4_self_contact.py /tmp/v4-hold /tmp/v4-self.json
python tools/fps/audit_hand_surface.py /tmp/v4-hold /tmp/v4-surface.json
python tools/fps/evaluate_stage3_hands.py docs/qa/fps-hands-reload/gates.json /tmp/v4-surface.json /tmp/v4-gates.json
CQB_SURFACE_OUT=/tmp/v4-reload CQB_SURFACE_VIEW=res://scripts/fps/ak/fps_ak_v4_view.gd CQB_SURFACE_MODE=reload Godot --headless --path . --script res://tools/fps/dump_hand_surface.gd
python tools/fps/audit_v4_self_contact.py /tmp/v4-reload /tmp/v4-reload-self.json
python tools/fps/audit_cuff_radius.py /tmp/v4-reload /tmp/v4-reload-cuff.json
```

如需重建网格，先用未修改的 `fps_ak_reload_view.gd`输出包含rest/ads的rig dump，再运行 `build_v4_arms.py --dump <dir>`。新目录中的`grip_shapes.json`为最终作者结果；两个离线求解器只生成候选，不应自动覆盖它。生成后重新导入，再运行上述独立检查和真实近景/换弹检查。
