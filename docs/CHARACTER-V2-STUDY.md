# 人物 V2：独立蒙皮、持枪与原生 IK 样板

## 结果与观察入口

这是可运行、可重建编辑源的研究支线，不是最终美术或生产角色替换。生产Enemy/Buddy/Hitboxes、地图、枪械、主入口与`project.godot`不变；并行起居翼工作保留。

运行`start-character-v2-lab.bat`或`godot --path . res://scenes/labs/character_v2_lab.tscn`。拖动旋转、滚轮缩放、Space暂停、B骨骼、1–9状态。无武器状态隐藏训练枪，手铐仅在cuffed出现。制作与原生G/R控制说明见[编辑源README](../art_sources/characters/v2/README.md)。

## 本片具体改动

- **真实蒙皮与状态**：164变形骨、9烘焙clip、55,192源三角形；11标准glTF模块导入后归并为一个Skeleton3D，不用旧程序节点人回退。
- **持枪**：训练枪前移5cm，右掌按中指MCP接触反算、枪托收窄、上身世界yaw与头颈反扭分离；双手沿同一武器参考变换。低准备12°下俯并微前移，不再后拉穿入电台/肩带。训练食指伸直在护圈外。
- **变形**：领口使用附近颈/胸实际权重；鞋身与7环柔性靴筒分离，避免跪姿高靴筒倒翻成大环口。
- **真正编辑Rig**：4条原生两骨IK、8目标/pole、24不导出机制骨，`Limb_IK`切换；不是只有命名句柄。保存后另开进程验证真实手套和靴子蒙皮跟随。

九段clip：ready_idle、aim_idle、walk_ready、crouch_ready、crouch_walk、kneel_hands_up、cuffed_idle、look_scan、finger_articulation。独立clip不等于完整交互/转换库。

## 实际验收

最终源448个整数/半帧持枪样本零失败，原生约束33/0，另开Blender真实蒙皮跟随14/0，Godot4.7.2干净独立项目59/0、三类负例正确拒绝。源与运行时逐图观察、原始日志、指纹、重建与失败分类见[QA记录](qa/character-v2-study/README.md)。基线失败和首次空目录打包缺少parts目录的问题保留，不以旧绿灯替代最终源。

## 边界与下一步

- 衣服、皮肤、装备与训练枪仍为简化工程美术；肩颈接缝精修、精确贴肩与眼睛—瞄具对齐未定版，不称精品/AAA完成。
- 原生IK目标仅初始化ready第一帧；其他动作先关IK，其他姿态编辑需重对齐。没有自动FK/IK匹配或完整面部Rig。
- 跨clip过渡、root motion/脚滑、事件/换弹/门交互、命中区、布娃娃、LOD、夜视/身份识别与生产整合未验收。
- 本轮主游戏verify、ops、UI、Buddy全量回归**未运行**；不挪用旧阶段计数。图形为Linux llvmpipe Compatibility，V-Sync驱动警告保留，不能推断Windows/RTX4060表现。
- 二进制手工源Git LFS提交/拉取未完成；生成器只写`.generated.blend`，手改另存。附件原生源可直接编辑，但不等于本库二进制版本链已完成。

下一步先通过实际贴肩/瞄具，再制作ready↔aim、站↔蹲、举手↔跪下转换和脚部接触/游戏事件测试，之后才考虑替换生产角色。地图/整栋别墅与任务行为优先级不变。

人体基础是MPFB2 v2.0.18 CC0数据，不称完全原创；项目服装加工/装备/纹理/动作与上游归属分开。[第三方声明](../THIRD_PARTY_NOTICES.md)。发布为main普通增量提交，不推本地合成历史、不强推；主入口不引用本支线，普通revert即可回退新增成果。
