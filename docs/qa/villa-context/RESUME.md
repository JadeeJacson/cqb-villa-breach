# 别墅门前街区与天际线 · 接手状态

检查点2：已接入正式别墅构建链，不是仅预览。源基线 e482cf62a4b650019571d5e2a146c75b42ee831c；工作分支 feat/villa-street-context-20261023。

城市仓库 e0e5b588f82730b696636ecded61b9e8675bf446 的 ctx_tower/PrimSink 与 realistic palette 离线复用；素材库 e61c82914f739c2e0833f6f9e248d89e26468c10 的防撞柱/花槽原 glTF 直接复用。详见 asset-provenance.json 和数据源哈希。运行游戏不依赖另两个仓库或 Python。

10 栋街沿住宅 / 15 组远塔（共61个建筑分件）；道路/人行道/标线/6根灯杆，2盏无阴影灯。新增6214三角面、27材质表面批次；原有地形树木+新增合计13036三角面、21棵保留树。街道不加碰撞/导航；原入口三面可透视高护栏有3个碰撞体。

实际发现并修正：Player 远裁剪90m看不到城市，main增加可选地图配置钩子，仅别墅设900m；原1.05m栏杆可翻越，高栏也可能借旧栏杆翻上，新增 blocks_mantle 可选属性，只有新增护栏启用，不改普通道具跳跃/翻越数值。

组件100/0、原地形接入97/0、离线生成141/0已通过；正式任务初始化/565多边形导航/全部既有任务锚点胶囊贴网检查/真实Player三方向四种移动20/0，但当时恢复不完整的FPS资源引发加载错误，不能算干净门禁通过。现补恢复既有资源，严格run_checks.py（引擎错误即失败）继续运行；另加普通道具可翻越正对照，预计formal为21项，以最终日志为准。

正式别墅 Compatibility/llvmpipe 已取得门口站立/蹲姿图；护栏首图过粗已收细，最终图继续捕获。软件渲染很慢，不能当Windows/RTX4060帧率。完整任务清关、活跃AI通关、目标硬件、最终美术均未验收。原灯光/天空/曝光与存档不改。

重建：python tools/villa_context/generate_context.py --city-repo /path/to/procedural-city --output data/levels/villa_city_context.json

验证：python tools/villa_context/verify_export.py --city-repo /path/to/procedural-city；python tools/villa_context/run_checks.py --godot /path/to/godot

观察：scenes/dev/villa_city_context_preview.tscn，1–6固定机位。VILLA_CONTEXT_FORMAL=1为正式别墅原灯光（不生AI、不跑任务）；VILLA_CONTEXT_SITE=1仅真实地形+街区；默认仅街区/入口支撑夹具（不是正式别墅）。VILLA_CONTEXT_CAPTURE指定截图目录，VILLA_CONTEXT_VIEWS=0,2,4可筛选机位，VILLA_CONTEXT_SETTLE=1缩短软件渲染等待。

回退新增外景：还原 villa_site_context.gd / villa_exterior_builder.gd；相机接线在 main.gd 与 villa_mission_builder.gd，翻越守闸在 player.gd，均为小段可单独回退的增量。原任务、数据、旧家具和其他地图未删除。
