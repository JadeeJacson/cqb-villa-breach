# 北仓美术主线收尾（PR #83）

## 授权与范围

制作人当场确认“目前效果还可以，完整收尾后提交到main”。本次关闭制作分支的收尾事项，以WIP方式正常合并；不将该确认扩大成Windows、RTX4060、声音、整图人工通关或整款发布验收。

原始素材库15种glTF与贴图按固定e61c829版本保留并记录哈希；仅修改本项目北仓适配、场景材质/灯光、批处理与抓图工具。没有修改共享角色/武器/AI、默认主入口、地图数据或存档格式。保留商场、M870、人物/楼梯等所有并行代码，不提交本地恢复工程覆盖它们。

## 已完成

- 货架、托盘、纸箱、手推车、办公/消防及灯具真实模型接入；层板高度、原遮挡外形和原物理一致。
- 叉车、管线、承重结构、雨棚、分区标识与墙地面磨痕；修正吊灯顶面黑块与反光环重叠。
- 八张官方Godot实机图已逐图评审并交付；制作人确认当前效果。源资产清单及原始/失败证据不删除。
- 最终代码的官方4.7.2八阶段import/smoke/contract/flow/player/buddy/combat/space全部通过；详情在qa/depot-art-20261024/report.json。
- 收尾本轮重新执行art_contract57/0、Python工具测试24/0；586个原碰撞shape签名完全一致，15种模型实际实例化，退出0。

## 合并检查与未验证项

合并前PR head为e125b6f6c62481b826a5428879382e90cf986f88，main为543d890e98d05d990b89b7c9043fae7a64b7630f，GitHub报告mergeable_state=clean；评审、评论与评审线程均空。此后收尾提交仅含文档和测试日志，无运行时代码变更。最终merge SHA以GitHub实际结果为准。

combined status为pending但total_count=0，无已上报status；check-runs读取403 Resource not accessible by personal access token。不能将其解释为CI通过；仍由GitHub正常执行分支保护，不绕过。

八阶段工程使用恢复R38共享依赖加本轮精修，准确输入哈希保留；没有把隔离工程推入main，未重跑最新main全仓compile/ui/verify/ops/buddy，也未关闭其既有红门槛。本次按制作人明确授权及AGENTS当场授权条款合并。软件OpenGL/材质批数不是目标GPU性能。Windows、人工战斗/平衡、耳机和整款发布验收仍开放。

## 运行、复验与回退

沿用 `python tools/depot_reset/launch_mission.py --godot /path/to/Godot`，官方4.7.2，独立隔离生涯目录。美术检查：`Godot --headless --audio-driver Dummy --path LAB --script res://scripts/world/depot_reset/art_contract.gd`。工具检查：`python -m unittest discover -s tools/depot_reset -p 'test_*.py'`。真实任务需要图形环境，不把headless当人工体验。

优先停用独立封存行动即可避开此功能。源码回退对#83实际merge commit创建普通revert PR（main第一父），恢复此前北仓外观；不reset、不force-push、不回退并行成果。源素材库未改，无跨库回退。PR和此记录作为恢复入口；历史文档中的“保持Draft/未合main”是当时状态，不覆盖历史记录，当前状态以PR为准。
