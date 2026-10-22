# 恢复点 6 · 掌根承托与参考构图（静态评审）

用户明确拒收CHECKPOINT-5的左手效果，并提供COD持枪截图。上一版只调整拇指/小指；原“全掌最近点”通过不能证明掌根贴合，不能继续沿用其视觉验收结论。本轮先关闭运动做静态评审，不把数值通过等同于主观效果通过。

## 根因和修改

- 骨架已有wrist.L及metacarpal1..4.L，实际蒙皮也受这些掌骨影响。未发现必须增加掌骨才能承托护木的证据；本轮不增骨、不改rest、骨长、顶点、动画或全身资产。
- 旧grip_L有约32mm的wrist-local整体外垫，且掌面方向没有随之重校准。本轮使用AK独立support_grip.json，直接定义枪坐标系中的左腕刚体目标，替代左手在枪上时的旧外垫。掌根、掌心用固定顶点区域校准，不再以整掌单点代替。
- 另发现手工ADS采样与自定义握形叠加后，护木接触形状随状态不一致；核对glTF后，指骨旋转原始轨道首尾基本相同，不能把原因简单归咎于动画本身。闭合握形改用独立缓存的作者基准，禁止从上次已修改姿态继续叠加，腰射到开镜时保持闭合握形；离枪抓弹匣时才按on_gun权重平滑释放。
- grip_L增加四根现有掌骨的局部旋转，形成有限掌面弧度，并重新拟合五指包握。grip_R、mag_L和旧standoff数据保持；离枪抓弹匣时仍走原持匣姿态。枪身动画先算、手部IK随后跟随。
- 求解是离线作者工具，不在每帧进行昂贵优化：掌面固定区域+腕部小范围刚体校准+掌骨旋转；手指使用真实护木三角形作接触目标、邻近闭合分件的凸包作近似穿透约束，最后另用真实三角形/三射线符号审计。不是完整生物力学/自碰撞证明。
- 拒收过掌面向前过伸、手指与金属部件穿透的候选；未把它们混入最终配置。所有物理门槛保持不变。

## 构图

新增Stage-03专属fps_ak_presentation.gd，腰射原点(0.09,-0.20,-0.14)m、俯仰+0.10rad，无几何缩放、无世界相机俯仰/FOV变化。枪口向画面中央靠拢、机匣由右下进入、前臂由左下托起。ADS端点仍为原Stage-02的精确变换，旧Stage-02脚本和资源不改。参考截图有黑边且枪上没有当前方框瞄具，本轮参考构图，不宣称FOV/配件或像素级一比一复刻；现有方框瞄具保留。

## 新的掌面检查

工具audit_support_palm.py固定原始手套网格SHA256及顶点编号，分别检查掌根3点和掌心9点。新增检查只补足旧H2盲区，不覆盖/放宽原H1/H2/H3。

- 掌根：最小间隙≤3mm、距离绝对值中位数≤6mm、最大≤12mm。
- 掌心：最小间隙≤3mm、中位数≤6mm、P90≤10mm。
- 整掌穿入≤3mm；全手原H1和换弹原门槛另审。
- 负例包含“只有一个点碰到、其它掌根仍悬空”、掌心悬空、深穿入，均必须拒收。距离为工程筛查，不表示整块皮肤零间隙。

## 证据与运行

本轮报告使用heel-前缀；新掌面门槛必须同时报告heel_pass/centre_pass，不能用掌根进步掩盖掌心残留间隙。旧preview-报告只代表上轮，不作为本轮证据。实际静态截图作为会话附件交付。可复现：

```sh
godot --headless --audio-driver Dummy --path . --script res://tests/verify_fps_support_profile.gd
godot --headless --audio-driver Dummy --path . --script res://tests/verify_fps_reload.gd
godot --headless --audio-driver Dummy --path . --script res://tests/verify_fps_motion_clock.gd
godot --headless --audio-driver Dummy --path . --script res://tests/verify_fps_action_motion.gd
python -m unittest discover -s tests/tools -p 'test_*.py'
CQB_SUPPORT_REVIEW_OUT=/absolute/review godot --audio-driver Dummy --path . --script res://tools/fps/render_support_review.gd
CQB_SURFACE_OUT=/absolute/dump CQB_SURFACE_VIEW=res://scripts/fps/ak/fps_ak_reload_view.gd CQB_SURFACE_MODE=ads godot --headless --audio-driver Dummy --path . --script res://tools/fps/dump_hand_surface.gd
python tools/fps/audit_support_palm.py /absolute/dump /absolute/palm.json
```

离线求解需要numpy/scipy；给solve_support_palm.py的dump必须来自同一输入profile与shape，不能把已修正后的dump再次作为未修正基线叠加。手指工具refine_support_wrap.py同理。保守凸包仅为求解约束，不能替代独立真实几何审计和人工视觉检查。

## 未完成范围

本轮为用户待确认的静态候选，不宣称COD质量或完整F1验收。手部自相交/全面解剖限位、原低模袖口开口/接缝、右手旧拇指问题仍需单独处理。上一轮平滑运动保留，本轮未重新拍完整动态录像；新姿态在完整换弹中的视觉节奏需在静态方向确认后复看。未接生产Player/库存/敌我角色；未做Windows/目标硬件/全量Stage-02场景回归，Draft PR #38不合并main。

## 最终本轮结果（必须区分数值与视觉）

- Python17项、支持握形1751检查、原换弹4172检查、时钟83检查、纯运动曲线14646检查均0失败。旧Stage-02脚本/原手套资产及已提交袖口衍生文件未改，hash见heel-review.json。
- 固定掌根距离中位数从旧版约58.64mm降到约3.32mm，掌心约5.77mm；hip/mid/ADS三状态的掌根/掌心/整掌穿透分区检查均通过。不是整片皮肤零间隙；部分掌心顶点仍有更大间隙。
- 原H1/H2/H3的12项均通过；左手全手最大穿入约2.21mm，右手原约1mm。未经新的完整自碰撞/解剖学验收，不把数值通过写成“自然握形完成”。
- **人工近景拒收：手指局部相交、明显折面/蒙皮形变仍存在。F1未完成，本候选不得合并main或作为定稿。** 本轮视角调整与稳定作者基准可保留；握形需要有解剖约束的作者姿态、局部权重/必要的corrective形变，而不是继续单独优化武器表面距离。
- 重要修正：不能从已经叠加过握形的ADS样本倒推“干净骨姿态”，再重复叠加旧delta。最终用明确的干净reference与绝对目标旋转重建delta。可复现输入见heel-authored-target.json，工具rebase_support_grip.py；独立实际引擎复验见heel-报告。
- 实际交付仅静态图，旧15秒录像不是本轮视觉证据。没有新增骨骼、骨长/缩放或顶点改动；右手旧拇指、低模袖口开口/接缝、动态完整主观验收仍未完成。
