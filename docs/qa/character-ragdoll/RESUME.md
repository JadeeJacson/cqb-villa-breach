> 当前协作状态核对：2026-10-19T16:43Z，main@93aa2da，PR26已于10:43Z由制作人合并，范围截至阶段12。阶段13/14在Draft PR29继续：https://github.com/JadeeJacson/cqb-villa-breach/pull/29 。历史下文“PR26仍Draft”为当时记录，不是当前状态。后续不要把新提交误当成已合入main，也不要再次尝试转换已合并PR为Draft。

# 最新续接：阶段14统一死亡桥接 / 正式接入准备

先读OPTIMIZATION-14.md。death_presenter集中惯性→掉枪→收尾，仅本地信号，不判HP/投降、不发EventBus；去重死亡请求，lab/external血泊单一所有权。legacy head/torso/limb映射；必须在Enemy清零velocity前保存context。单位27/0，七场景bridge集成49/0，aftermath197/0。新bridge实验室和第三例完整8.6秒GIF实际运行新接口，保留阶段13腿部修复。尚未替换正式方块人/Hitboxes/Effects，需先做HumanoidRig兼容角色适配；正式接线前重读main。后续Draft PR29（PR26已合并至阶段12），数据/data，源码/失败日志/媒体阶段推送。

---

# 最新续接：阶段13左右腿互穿修复

先读OPTIMIZATION-13.md。仅新增左右腿9组自碰撞（含原16组arm共25），同侧关节/跨尸体排除不变，阻尼/质量/限位/profile不变。七例腿代理21/4fail→21/0；第三例最终9.03cm→1.04cm。过滤585/0、收尾35/0、live15/0、掉枪54/0。三份完整8.6秒实际录像，仍有台阶抬腿和轻微穿入。继续统一死亡桥接，正式Enemy等暂不改，后续Draft PR29（PR26已合并至阶段12），数据/data。

---

# 最新续接：阶段12完整死亡收尾 / 观感评审版

制作人要求按大阶段推进，不再让毫米穿插阻塞进度。先读OPTIMIZATION-12.md。新增独立aftermath实验室，保留原physics/profile与原lab；画面静稳0.65秒且有地面支撑可presentation_settled，不冒充natural，4秒timeout安全网不变。最终骨盆位置生成贴地血泊并2秒渐长。新单位197/0、七例集成35/0；回归live15/0、weapon54/0、filters571/0。三份8.6秒真实完整动图：右移2.65秒视觉定格，背向楼梯3.38秒视觉定格，面向下楼4.02秒仍超时。仍有台阶卡腿/抬腿、局部穿插；历史主/arm失败没重跑不声称修复。尚未接生产Effects/Enemy/回放；snapshot仅元数据。代码、日志和媒体推PR26，重要文件/data。阶段收尾展示整体观感后再向正式角色适配推进。

---

# 最新续接：阶段11最小胸部包络贴合 / 最坏单帧（WIP）

先读OPTIMIZATION-11.md和stage11-sources.json。默认仅胸部radius .13→.16，沿用阶段10选择性自碰撞；不改其他部位尺寸/关节/阻尼/重力/COM/生产后端。7案例最终自穿入≤0.65cm，但4例仍有单帧3–4.41cm，手臂专项28/4失败；过滤571/0、主389/10失败（蹲姿约2.10cm过旧2cm门槛，另5自然静止失败），运动58/0、惯性40/0、初始32/0、live15/0、掉枪54/0、方向13/0。capture可选RAGDOLL_CAPTURE_ARM_WORST=1保存真实最坏帧PNG/JSON，不能用15fps漏帧掩盖峰值。全包络方案最坏7.59cm因此未采用；独立Jolt实验28/3但参数不兼容警告，未切后端。PR26仍Draft，不接生产/别墅/全局设置。数据/data，源码/日志/动图分阶段推送。

---

# 最新续接：阶段10手臂穿身 / 选择性自碰撞（WIP）

先读OPTIMIZATION-10.md和stage10-sources.json。前臂/手穿胸腹因原先全身体排除自碰撞；现在仅16组非相邻手臂/躯干允许接触，相邻关节/不同尸体仍排除。私有第20层仅独立实验室，不是生产层分配；配置layer0，活动用私有位，冻结0。新手臂专项28项从11失败降至5失败，仍exit1；过滤隔离571/0，原主389/9，运动58/0、惯性40/0、初始接触32/0、live15/0、脱枪54/0、屈曲13/0。右移最坏自穿入13.94cm→0.20cm，但背向楼梯环境挤压恶化至约4.39cm，不能全面通过。胶囊不等于衣服外廓，后续需局部拟合且保留起点/稳定性。新GIF与前后对照分阶段提交，PR26仍Draft，不接生产/别墅，不改全局设置。重要数据/data。

---

# 最新续接：阶段09惯性交接与七种方向场景（WIP）

先读OPTIMIZATION-09.md和stage09-sources.json。新motion_lab独立入口，原lab/原5案例不改。begin_death可选第5参完整world逐骨速度表；death_motion差分采样并质量加权去除重复root动量。新API40/0、推导51/0、场景安全方向58/0；旧主套件389/9仍失败，不能全绿。制作人允许轻微穿模，优先惯性与方向，但没有给数值放行线；历史2cm诊断和timeout_forced标识保留。无生产/别墅/全局修改，PR26仍Draft。数据/data，源码/失败日志/实机GIF分阶段推送。

---

# 最新续接：阶段08有效靠墙夹具 / 后期微动诊断（WIP）

先读OPTIMIZATION-08.md和stage08-sources.json。core仍阶段07 aa21f6a，首次脚接触32/0；新主套件389/9失败（4穿入、5自然停稳）。新增5例初始无重叠前置+1实际撞墙断言。靠墙位置/冲量改为后侧+Z，不能与旧wall直接比较物理改善。候选原生/混合关节、脚盒、活动范围、滚动阻力都未整体通过，未采用；12秒诊断也不自然停稳。PR26仍Draft，不接生产/别墅，不改全局设置/gates。阶段07已推aa21f6a；沙箱图形依赖重置后已恢复，重要文件均/data和仓库。

---

# 最新续接：阶段07首次接触过滤同步（WIP）

先读OPTIMIZATION-07.md和stage07-sources.json。configure结束预同步PhysicsServer mask，保持STATIC/layer0/simulator inactive；新增首次接触32项从12失败到0。完整主套件383/9失败（4穿入、5自然静止），仍不接生产。阶段06源码指纹是历史版本，不再对应最新core；以stage07为准。分支PR26仍Draft；先核对远端HEAD，小片推送。

---

# 最新续接：阶段06相对关节阻尼 / 屈曲方向（WIP）

先读OPTIMIZATION-06.md和stage06-sources.json。默认胶囊保留；脚盒仅实验参数。实验室D切阻尼A/B；新阻尼607/0、屈曲方向13/0、live15/0、脱枪54/0，**主验收383/10失败**（5穿入、5自然停稳），比阶段05多1项物理失败，不能宣布完成。分支/PR26仍Draft，不自动合并，不改生产人物/别墅/全局设置。接手前核对远端HEAD。重要文件在/data且阶段推送到仓库。

---

# 最新续接：阶段04死亡脱枪（WIP）

先读WEAPON-DROP.md和weapon-checkpoint.json。独立实验室已接死亡脱枪，新增death_weapon.gd及两套weapon测试；54项脱枪检查通过、3姿态图形蒙皮对照通过，但原布娃娃仍371项9失败。新GIF已归档到gifs索引，restore.py可恢复。1c9caf7是首个脱枪检查点，后续以远端HEAD为准。系统依赖可能重置，重要源码/日志/GIF已在/data和仓库，不将软件缓存/临时URL入仓。

---

# 恢复检查点03 · WIP

先读本目录RESULTS.md及checkpoint03-sources.json，不能凭历史阶段日志宣布完成。分支feat/character-ragdoll-lab-20261019，Draft PR26，禁止自动合并。仅独立V2死亡布娃娃实验室；生产方块人、别墅、人物原资产与全局设置未改。

最终本轮：Godot4.7.2，371检查9失败，退出1；五例锚分离均<5cm，但碰撞穿入均超2cm，四例4秒内未自然静止。当前受限6DOF候选不是原ConeTwist/Hinge原型。已保留失败、后端诊断和5张逐张检查的历史/当前原始PNG。截图恢复命令：python docs/qa/character-ragdoll/evidence/restore.py。

## 沙箱重置后的恢复

1. 检查远端该分支最新HEAD，避免覆盖后续协作；获取main原人物依赖及该分支新增文件。input-manifest.json给出14份人物输入的精确blob/sha；本阶段只做依赖恢复，不是完整git clone。所有重要数据放/data，工具缓存/凭据/临时签名URL不入仓。
2. 安装实际Godot4.7.2并核对版本。独立验证目录例如/data/cqb-ragdoll-validation，复制人物依赖、新增scripts/data/scenes/tests及docs/qa/character-ragdoll/gates.json，不能覆盖仓库根project.godot。
3. 只在该独立目录创建最小project.godot（config_version=5；[application] config/name="CQB isolated ragdoll acceptance"；[rendering] renderer/rendering_method="gl_compatibility"）。不设置physics/3d/physics_engine，不加载生产autoload。这是测试夹具，不是交付的生产项目设置。
4. 在独立目录运行：Godot4.7.2 --headless --editor --path <验证目录> --import；然后Godot4.7.2 --headless --path <验证目录> --fixed-fps 60 res://tests/ragdoll/verify_ragdoll.tscn。必须保存退出码/全日志，遇到脚本错误不能只统计FAIL。
5. 图形交互入口：scenes/labs/character_ragdoll_lab.tscn（Windows可用start-character-ragdoll-lab.bat指定Godot）。1–5切姿态/墙/楼梯，Space施加冲击，R重置。RAGDOLL_CAPTURE_DIR绝对路径可输出0/61/249帧；需真实图形环境，不可拿headless空画面验收。

下一步先修碰撞体贴合/接触与自然静止，并补configure后动画继续变化的切入反例；详见RESULTS边界。不要切生产后端、放宽gate、改别墅或在PR24/25草稿实现。继续小片提交并推送，不能只在沙箱保留成果。父阶段02 commit fcf6a86d5f2d5640d7d866be19975fc825f115a4；更早门槛1d45c795d73c9431c0ac4ae442b0014934cba9ba。
