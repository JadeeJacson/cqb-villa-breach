# 人物参考重制 · 未通过视觉验收的制作检查点

**状态：WIP／视觉未通过；不是成品角色，不替换主游戏。**

制作人要求：参考2026-10-21提供的战术角色与头部正侧图；保留头盔本体，仅省略复杂头盔设备及眼镜；兼容现有164骨骨架。参考图原件未擅自入库。

## 本检查点实际内容

- 复用本库MPFB CC0衍生的头颈、手套、上衣/裤装及现有权重，修改局部褶皱与材料；不是从零手工雕刻完成的头脸或整套重新打版。
- 新建头盔壳体/边缘/简化绑带、背心/织带/弹匣包、腰带与空枪套、贴合口袋、护膝、靴底/鞋带以及眼部/短发层。没有制作新枪械。
- 生成真实可编辑 `.generated.blend` 与蒙皮GLB；保留原生产资产和入口。
- `preserve_runtime_contract.py`从固定源恢复每个原始glTF骨节点及inverse-bind字节，避免Blender往返产生微小rest漂移；携带原V2九段clip，**不代表已验证正式运行时全部动作**。

## 已知不合格项（不能标记完成）

实际离线棚光全身和头部近景已经检查。当前脸型/五官、皮肤/毛发、衣领开口与绑带贴合仍明显不达参考质量；装备及服装质感偏工程样板。因此 `visual_acceptance=false`。不得拿结构检查数当成美术通过，也不要用面罩/眼镜遮盖头脸问题。

本地只有Blender Python 5.1.2；未运行项目要求的Godot4.7.2，未做持枪、站蹲、35°探头、跪地/上铐/起立/转身/捡枪的Godot变形/穿插/命中挂点验收。未测Windows/RTX4060、LOD、布料自碰撞。Blender程序bump未烘焙为运行时normal贴图。约11.1万三角形且大量独立物件，尚未按运行时draw-call/LOD预算整理。

## 重建（输出必须在工程外）

依赖：Python3.13、`bpy==5.1.2`、NumPy及Blender系统图形库。**5.1.2只用于本次隔离候选，不修改项目Godot4.7.2要求，也不替代原V2的Blender4.5.4制作链。**

```sh
python art_sources/characters/reference_operator/build_reference_character.py --project /path/to/cqb-villa-breach --output /outside/project/reference-character
python art_sources/characters/reference_operator/preserve_runtime_contract.py --project /path/to/cqb-villa-breach --output /outside/project/reference-character
python art_sources/characters/reference_operator/check_weights.py --project /path/to/cqb-villa-breach --output /outside/project/reference-character
```

输出：`output/reference_operator.generated.blend`、预览GLB、精确骨架候选`reference_operator_164_candidate.glb`；检查日志写入`qa/`。生成器仅处理固定指纹输入；上游变更必须先重新确认兼容，不能静默接受。

本地首轮未绑定2084顶点的失败保留：原因是Blender转换操作包含此前选中的硬件物件，烘焙/移除了armature modifier。已改为创建/转换前只选择目标对象、绑定后取消选择，并重新验证；这是结构修复，不是视觉通过。

人体来源及许可沿用[原V2声明](../v2/MPFB-LICENSE.md)与[CC0资产许可](../v2/LICENSE.ASSETS.md)。不分发MPFB插件代码；不把上游人体称作完全原创。

## 下一步门槛

先进行真正的头脸与服装/装备造型精修，修正可见开口和贴合，完成UV与烘焙PBR；逐张复核后再进入Godot全动作兼容、原命中回归与性能验收。不能因提交此检查点就宣布人物重制完成。
