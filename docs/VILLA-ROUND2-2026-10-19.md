# 别墅第二轮：正式任务与行为整合

## 当前状态

第一轮已按制作人2026-10-19最新决定收口。恢复起点为PR23分支 `feat/villa-round1-closeout-20261016`，本轮修改前远端SHA `103f52fc6ffc591b9081e3a7ef60bf6892275af6`。本轮不改原420图的技术复核记录、不伪造矩阵通过。

第二轮尚未完成，不能将本文当作已实现列表。遵循 `DEVELOPMENT-PLAN-2026-10-14.md` 的地图/入口/任务行为优先方向；复用已有Player/Enemy/Buddy/门/任务机制，不新增枪械、地图、装修或执法规则。

## 已读取实现，确认的接入差异

- `scripts/world/missions.gd`：villa任务仍指向 `scripts/world/level_builder.gd`。
- `scripts/main.gd`：通过该builder构建、烘焙、生成任务对象，再接入GameManager、ObjectiveDirector和菜单流程。
- `scripts/world/villa_exterior_builder.gd`：最新整栋精装链已经汇合上层、西翼、B1、外部及第1轮修正；接口为create/bake，尚不是正式任务builder的build/spawn接口。
- `scripts/dev/villa_exterior_m1.gd`：独立Player预览，不是完整战斗任务。
- `scripts/world/villa_basement_encounter.gd`：已有复用生产Enemy/Evidence/GameManager的B1独立任务样板。优先参考其真实契约，但不能原样宣称覆盖整栋或覆盖正式结算。

## 执行顺序及完成门槛

1. **可恢复工程与任务接入契约**：恢复当前分支运行依赖；所有文件核对远端blob/来源，不能旧快照覆盖新源码。以同一份LevelDefinition提供房间/楼层/门/任务锚点，显式入口和固定种子。失败构建不回落旧地图后仍宣称成功。
2. **整栋任务整合小片**：复用当前整栋资产及生产角色、目标规则和交互。先独立、可回退入口验证，再考虑切换正式villa任务；不得把预览中能走当作AI/战斗通过。旧四图和其他任务保持兼容。
3. **动态门与真实AI行为**：验证实际开关门、导航同步、玩家/搭档通过与敌人移动/转身/交战；覆盖跨层、狭窄门口、堵塞/失败反馈。不得瞬移、缩碰撞或自动全图清敌交差。
4. **完整任务流程**：真实目标/物证/撤离和失败恢复；暂停、重试、回菜单后重进；至少三次完整任务循环，检查对象/事件订阅/导航/音频生命周期，不借用旧数字。原音频退出修复不是当前待修；只有新改动实测产生的新回归才重新列账。
5. **验证及发布检查点**：只验证新增及影响面；Godot4.7.2导入、相关契约/场景测试、verify/ops/UI/Buddy按改动运行，完整收尾与错误检查；真实画面/声音/操作单独验。Windows RTX4060实机和真实听感未测即保持未测，不从云端推断通过。

后续人物/动作、枪械精品、战术表现、完整游戏与Windows试玩沿原总计划推进，不能把当前第二轮完成等同整个游戏完成。

## 恢复与限制

本轮已从官方release下载Godot4.7.2并校验发布digest，实际版本 `4.7.2.stable.official.ed1daf0bf`。安装包SHA256 `cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4`。软件和本地源码不等于已执行游戏回归。

终端未配置私有仓库Git认证，ls-remote失败；无凭据archive请求404。GitHub MCP读写可用，正使用其返回的逐文件下载链接恢复当前固定SHA，并核对Git blob。当前不是完整clone。历史Notion快照页在本workspace无法访问，不依赖该快照，不要求用户重复提交旧ZIP。

重要文件位于/data，每个可恢复阶段经MCP普通增量提交远端并核对真实SHA；不force-push，不造历史，不擅合并Draft/WIP依赖链。临时签名链接、引擎/缓存和凭据不得入库。
