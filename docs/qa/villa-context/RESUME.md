# 别墅外街与高楼背景 · WIP 检查点 1

基准 main: e482cf62a4b650019571d5e2a146c75b42ee831c。独立分支 feat/villa-street-context-20261023；不改室内、任务、人物、存档和其他地图。

已制作：procedural-city 离线适配生成器（61个建筑分件，独立种子20261023）；写实窗格着色；前街/人行道/标线、邻居楼群与15栋远景塔楼；asset-library 原始glTF防撞柱和花槽；入口平台三段可见护栏和匹配世界碰撞，不增加可走街道。

实测：官方 Godot 4.7.2.stable.official.ed1daf0bf 的隔离项目导入、专项179检查0失败，实际网格6310三角形。此结果仅覆盖新模块（包括真实导入、胶囊移动、射线、无新增导航/环境改写、全局RNG不消费、重复构建）。不是完整工程compile或正式任务验收。

当前尚未接入 villa_site_context.gd。下一步：实际引擎构图/法线目检，确认城市与既有地形/树木不穿插，再接入现有外围钩子，测试实际别墅入口和相关任务。

环境：/data/cqb-villa-breach 是按远端逐文件恢复的工作目录，不是完整clone，没有Git远端凭据；通过GitHub MCP提交真实增量，不推本地合成历史。引擎位于/data/tools；官方版本已核对。完整工程资源仍在恢复。截图及原日志待归档，不假称Windows/RTX4060性能或人工试玩通过。

恢复：运行 tools/villa_context/generate_context.py --city-repo <procedural-city> --output data/levels/villa_city_context.json；numpy+shapely依赖。城市生成器保持在其原仓库；游戏只读取数据。不在游戏内拉取外部仓库。资产原始来源和指纹见asset-provenance.json。

回退：此检查点仅新增文件，可删除新增目录及data/levels/villa_city_context.json；没有替换默认入口。
