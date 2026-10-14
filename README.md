# VILLA BREACH

Godot **4.7.2** / GDScript 的 Windows 单机近距离战术游戏。目标是完成可分享给朋友的游戏闭环：背景与教学、靶场、行动准备、观察与交战、任务、撤离复盘；枪械取 COD16 的爽快反馈，战术取 Ready or Not 的节奏，玩家主导、搭档辅助。

> 项目处于重构与制作中，不是已完成产品。旧 AI 生成的注释、断言、判断与历史设计都需要验证；“测试通过”不等于地图、手感或产品方向正确。

## 接下来的制作顺序

**先做透一张地图（暂以别墅为样板）→ 人物识别与骨架动作 → 枪械手感、换弹/检视/模块化配件 → 夜视、投掷物与搭档深化 → 完整流程收口 → Windows 实机试玩。**

地图先验证尺度、碰撞、门洞/楼梯、导航与行为锚点，再完成整图精细化；基础灯光与完整流程骨架并行。现有执法保持正确，不继续堆规则。完整小队、多人联网、搜刮经济不在首版范围。

当前已开始 M0 第一片（技术样板），不代表整图或完整游戏完成；具体门槛、Blender 管线、质量与复用要求见 [完整游戏制作计划](docs/DEVELOPMENT-PLAN-2026-10-14.md)。

## 当前范围

- 四张地图：**夜袭别墅 → 北仓 → 夜栖旅舍 → 商场**。地图身份使用 `villa/depot/motel/mall`，不把菜单位置当永久 ID。
- 商场为 **B1 / 1F / 2F / 3F** 四层；旧版三层/屋顶布局不是现行关卡规格。
- 清剿、解救、守点、突袭按行动配置开放，不是每张图都有全部模式。
- 单人、可选一名 AI 搭档；已有门交互、射击/投掷、听视感知、据守、威慑/投降、逮捕、人质、物证与结算实现。
- 参数与平衡仍需玩法验证。当前实现只能证明“现在怎样”，不能单独证明“应该怎样”。

配置入口：[地图](scripts/world/missions.gd) · [行动](scripts/world/scenarios.gd) · [全局/难度](scripts/core/game_state.gd)。

## 运行

使用 Godot **4.7.2 stable** 打开本目录的 `project.godot`，按 F5；或：

```bash
godot --version
godot --editor --path .
# 直接启动游戏（需要图形环境）
godot --path .
```

Windows 可用 `start-game.bat`，但脚本依赖相邻引擎目录；未采用该目录结构时直接使用 Godot 编辑器。Headless 只用于自动化，不是第一人称体验验收。

## M0 地图技术样板

目标硬件已确认为 **RTX 4060 笔记本**，不是桌面卡。1080p/60 FPS 仍是待 Windows 实机验证的目标。

- 在编辑器打开 `scenes/dev/level_sample_lab.tscn` 后按 **F6**，不会替换 F5 的现有游戏入口。
- **WASD / 鼠标**移动观察，**F** 操作门，**T** 手电，**Esc** 释放/捕获鼠标；使用现有真实 Player，不是自由飞行摄像机。
- 样板包含真实 Blender 导出的房间、门洞、走廊、地板接缝与楼梯；是尺度和管线试验件，**不是成品美术或重制别墅**。
- `data/levels/villa_blueprint.json` 是新别墅动线/房间/关键点草案，尚未接管旧关卡的出生、导航或 AI 决策。

```bash
# 直接运行技术样板（有图形环境）
godot --path . res://scenes/dev/level_sample_lab.tscn
# 校验资产结构、源文件指纹和导出清单（不代替实际导入/物理测试）
python3 tools/validate_level_assets.py
# 房间语义、门的坐标变换、真实角色双向通行
python3 tests/run_regression.py --godot /path/to/godot \
  --suites compile level_definition door_space level_sample --output /path/outside/project/qa-m0
```

重建 Blender 源、实测证据、到达距离与平台净空的教训、未完成项见 [M0 地图与资产管线记录](docs/M0-MAP-PIPELINE-2026-10-14.md)。

## 验证

日志和隔离存档放在工程目录外，先导入再测试。入口同时检查退出码、完成标记、检查数量与引擎错误；警告单列。不能只看 Godot 退出 0 或某行“全绿”。

```bash
# 不需要引擎的验收入口反证
python3 -m unittest discover -s tests/tools -p 'test_*.py'

# 快速契约门禁
python3 tests/run_regression.py --godot /path/to/godot \
  --suites compile audit_contract spawn foundation --output /path/outside/project/qa-fast

# 标准回归；默认含独立威慑仪器，耗时较长
python3 tests/run_regression.py --godot /path/to/godot \
  --output /path/outside/project/qa-full

# 四图探索性审计；它不是整图验收证书
python3 tests/run_regression.py --godot /path/to/godot \
  --suites map_audit --output /path/outside/project/qa-map

# 缩小复现范围；必要时增加 --trace-audit-paths 记录每次查询端点
python3 tests/run_regression.py --godot /path/to/godot \
  --suites map_audit --audit-maps 3 --audit-only islands anchors \
  --output /path/outside/project/qa-mall
```

### 如何读结果

- 标准套件通过，只证明该套件执行的契约；不证明整张地图无缺陷。
- `audit_contract` 用独立地面、低天花、断开导航区等夹具检验诊断器本身。
- `map_audit` 的 `passed` 只代表仪器无错误地完成指定地图/检查；`map_acceptance` **始终是 `not_assessed`**。含引擎错误、漏图、漏检查或超时即失败。
- `map-audit-findings.json` 保存候选、查询状态和覆盖；AABB 相交、单条射线与导航顶点采样不等于确认缺陷数。输出截断也不等于没有其他候选。
- 威慑仪器自检不等于概率平衡达标；headless 不验画面、动画、输入手感、帧率或目标硬件性能。

## 当前未关闭的风险

- 商场屋顶端点的导航查询仍有原生错误，需定位网格/查询原因；没有通过跳过屋顶样本将其消红。
- 部分短测仍出现音频对象退出清理警告。
- 门洞、站位、边缘与碰撞宽相交仍有待复核候选；没有宣称全场几何验收通过。
- 精细资产、完整人物动画管线、换弹/检视/每枪配件、夜视与完整教学/行动准备流程仍需制作；AI/搭档与地图语义按当前切片改造，不能把路线图当已实现列表。

## 维护入口

- [开发方向与分阶段计划](docs/DEVELOPMENT-PLAN-2026-10-14.md)
- [工程与验收规范](docs/ENGINEERING-STANDARDS.md)
- [本批审计器重构与实际验证](docs/AUDIT-REFACTOR-2026-10-14.md)
- [首批修复记录（历史快照）](docs/TAKEOVER-REPORT-2026-10-14.md)
- [追加式重构账](docs/REFACTOR-2026-10.md)

制作人已授权阶段成果直接提交 GitHub **`main`**，不再交付压缩包；使用可回退的普通增量提交，禁止 force-push、覆盖并行修改或推送合成基线。方向和架构可以根据独立证据重构或重写，不为维持旧断言继续堆补丁。

旧 README 混合了过时地图、人数、断言数与历次“已修复”结论，已退出当前规格入口；其内容保留在 [Git 历史](https://github.com/JadeeJacson/cqb-villa-breach/blob/11d95cbbd34381ff3a762b874d0b6024a3bc7204/README.md)，需要时逐条核实，而非默认继承。
