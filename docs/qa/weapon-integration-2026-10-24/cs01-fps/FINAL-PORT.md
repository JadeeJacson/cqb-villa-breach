# 干净主线移植最终复验（2026-10-24）

#60已普通合并`f7432d06b83fa4319aaa70ff076ca43685073faa`；#66已普通合并`7f76a023315014a27e550d7f9c5cdbbac8b5fc41`。#86从该main创建，保留原#70作为来源，不强推、不用旧导演覆盖最新多武器代码。

## 本次新增实测
- CS01 WeaponData：6/0，exit0。
- 最终glTF与interface配对复验：首次在FPS快照复制GLB后未执行资源导入，得到54项/1失败（必需GLB未导入），没有跳过该门槛；原始日志保留。
- 在真实资产验证工程导入最终core/interface与重建GLB，实际Godot4.7.2导入exit0，无引擎错误；再执行68项资产断言，0失败、exit0。
- 远端#86的Git blob指纹已逐字与本地比对：core `ae730cb12c90afab6323c930c5ccfe020195e4d2`；interface `99945804ade3f6bf299e4aa9f3dd01866b97ea0e`；Director `c0a252ac1938c29cedb4af2fbd69bad72a7e0af9`。

其余本轮动作97、枪托72、导演104、状态218、姿态62、切槽15项0失败的原始记录未改变源码；没有把本次资产导入冒称完整工程compile/UI或正式关卡通过。此前CHECKPOINT中的“未合并”是当时状态，不是最终状态。

## 仍然是WIP
BR01是美术候选而不是新制作的正式FPS枪械；CS01仍通过CQB_CS01_FPS=1启用，默认枪表/存档/入口不变。完整任务、真实P17/匕首/M870组合视图、第三人称掉落、全屏幕比例、Windows/GPU及人工声画验收未完成。用户授权的是本次入库合并，不把WIP改名成成品。

最终是否已合并、准确merge SHA以PR #86为准。立即停用CS01：不设置CQB_CS01_FPS=1；代码撤回：git revert -m 1 <实际merge SHA>，不得force-push。
