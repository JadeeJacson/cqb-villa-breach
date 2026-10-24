# BR01 / CS01 主线入库记录（WIP）

用户在本次对话明确要求自主处理、下载工具并最终合并main。按仓库AGENTS.md当场授权的WIP合并条款，小步普通merge；不强推、不改默认入口或存档，也不把合并当成成品验收。

## 交付边界
- #60 BR01：美术模块、共享附件契约、作者脚本与测试；没有新增正式FPS玩法。
- #66 CS01：独立美术模块、专用加载器与测试；动作依赖另见#70。
- #70：从最新main建立干净整合分支，移植CS01专有文件及手工核对的共享接线；原PR保留追溯，通过后以新整合PR替代。不会用旧整份导演覆盖主线多槽/手枪/匕首/M870。

## 已执行与未执行
见README、FEATURE-MAP及`qa/weapon-integration-2026-10-24/`中的原始日志。所有通过数字只属于相应隔离契约。完整仓库compile/UI/正式任务未跑通，不宣称通过；Windows/GPU/第三人称/完整声画仍未验收。GitHub连接不允许写workflow，因此没有CI通过结论。

## 回退
- CS01立即停用：不设置`CQB_CS01_FPS=1`；默认枪表与存档始终未修改。
- 各独立片段撤回：对实际合并SHA执行普通`git revert -m 1 <merge_sha>`，先撤回动作整合，再撤#66模型；#60可独立撤回。不得reset/force-push公共main。
- 不删除原始PR分支；准确merge SHA和替代PR将记录在本文件后续更新。

## 已确认的模型合并
- #60 普通merge：`f7432d06b83fa4319aaa70ff076ca43685073faa`。
- #66 普通merge：`7f76a023315014a27e550d7f9c5cdbbac8b5fc41`。

## CS01 动作干净移植
整合分支从上述最新main直接创建，不改写旧分支历史。仅移植#70的CS01专有文件/后瞄具移除与契约，外加与最新main手工核对的5处共享接线、测试、证据。原#70的旧共享代码不整份覆盖主线。旧日志内“未合并”是检查点时态，最终状态以本记录与整合PR为准。最终仍是opt-in WIP，不宣称完整任务/compile/UI/第三人称或GPU验收。

## 替代PR
CS01动作通过PR #86（`integrate/cs01-current-main-20261024`）替代原#70的冲突合并路径。新PR从最新main建立，旧PR保留来源和历史后以superseded关闭，不能误标为原PR直接merged。最终main merge SHA以#86为准。最终移植检查与未验收边界见`qa/weapon-integration-2026-10-24/cs01-fps/FINAL-PORT.md`。
